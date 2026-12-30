import Foundation
import CoreBluetooth
import Flutter

/// Native 10ms LC3 Audio TX pacer for Halo (off the Flutter UI isolate).
///
/// Owns a second `CBCentralManager` in the same process: connecting to the
/// already-system-connected Halo is instant and shares the physical link, and
/// the retrieved `CBPeripheral` is a distinct proxy instance, so setting its
/// delegate never touches flutter_blue_plus's peripheral delegate.
///
/// Start watermark + underrun grace prevent mid-utterance stop/restart gaps when
/// Flutter encode/IPC stalls briefly under VAD/WW load. Busy write buffer skips
/// a tick without cancelling the timer (avoids stall/burst resume). Late ticks
/// catch up with multi-frame N×40 writes; underrun grace replays a cached comfort
/// LC3 frame.
final class HaloAudioTxPacer: NSObject, CBCentralManagerDelegate {
  static let methodChannelName = "xyz.brilliant.noa/halo_audio_tx"
  static let eventChannelName = "xyz.brilliant.noa/halo_audio_tx_events"

  private static let serviceUUID = CBUUID(string: "7A230001-5475-A6A4-654C-8431F6AD49C4")
  private static let audioTxUUID = CBUUID(string: "7A230005-5475-A6A4-654C-8431F6AD49C4")
  private static let intervalNs: UInt64 = 10_000_000
  /// ~5s of LC3 @ 10ms/frame. Encode often outruns realtime; prefer headroom
  /// + drop-oldest over wiping the whole queue (which eats spoken words).
  private static let maxFrames = 500
  private static let bindTimeoutSec: TimeInterval = 5
  private static let busyLogEvery = 200
  private static let underrunLogEvery = 50
  private static let dropLogEvery = 100
  private static let startWatermarkFrames = 50 // ~500ms
  private static let startForceMs: UInt64 = 700
  private static let underrunGraceTicks = 80 // ~800ms comfort
  private static let healthyDepthFrames = 35
  private static let maxConsecutiveBusyTicks = 60 // ~600ms → link_lost
  private static let maxCatchUpFrames = 4
  private static let lc3FrameBytes = 40
  private static let maxFramesPerGattWrite = 12 // ≤480B N×40

  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?

  // .userInteractive QoS keeps 10ms ticks on schedule under heavy CPU load
  // (VAD/WW inference), matching realtime-audio scheduling expectations.
  private let workQueue = DispatchQueue(
    label: "xyz.brilliant.noa.halo_audio_tx",
    qos: .userInteractive
  )
  private var timer: DispatchSourceTimer?
  private var frames = [Data]()
  private var remoteId: String?
  private var peripheral: CBPeripheral?
  private var audioTx: CBCharacteristic?
  private var central: CBCentralManager?
  /// Managers replaced by a fresh bind; see [bind(remoteId:fresh:completion:)].
  private var retiredCentrals = [CBCentralManager]()
  private static let maxRetiredCentrals = 4
  private var reportEmpty = false
  private var dropLogCounter = 0
  private var busyLogCounter = 0
  private var underrunLogCounter = 0
  private var underrunGraceRemaining = 0
  private var streamStarted = false
  /// No more audio is coming: play out the queue, then stop without grace.
  private var finishing = false
  private var firstEnqueueMs: UInt64 = 0
  private var highWater = 0
  private var underrunSkips = 0
  private var busyRetries = 0
  private var consecutiveBusyTicks = 0
  private var drops = 0
  private var catchUpWrites = 0
  private var comfortWrites = 0
  /// Stream starts and the wait before the last one — a reply whose first
  /// frames sit here is a candidate for the clipped-first-word reports.
  private var streamStarts = 0
  private var lastStartWaitedMs = 0
  private var lastStartDepth = 0
  /// Send trace (logs only): when frames actually go out to Halo, so a
  /// clipped reply shows "N frames sent → pause → restart" from the app side.
  private var lastWriteMs: UInt64 = 0
  private var traceSpeechSent = 0
  private var traceComfortSent = 0
  private var traceStreamStartMs: UInt64 = 0
  private var comfortFrame: Data?
  private var nextDeadline: DispatchTime?
  private var bindContinuation: ((Bool) -> Void)?
  private var bindTimeoutWork: DispatchWorkItem?

  func register(with messenger: FlutterBinaryMessenger) {
    // Audio TX must never queue behind main-thread work. Dart enqueues LC3
    // every ~10ms and polls `bufferedFrames` inside the back-pressure loop;
    // on the default (platform thread) queue both wait out any synchronous
    // SDK call on the main thread, and the pacer underruns into comfort
    // padding. Every branch of `handle` already hops to `workQueue`.
    // Optional on the protocol — nil falls back to the platform thread.
    let taskQueue = messenger.makeBackgroundTaskQueue?()
    methodChannel = FlutterMethodChannel(
      name: Self.methodChannelName,
      binaryMessenger: messenger,
      codec: FlutterStandardMethodCodec.sharedInstance(),
      taskQueue: taskQueue
    )
    methodChannel?.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    eventChannel = FlutterEventChannel(
      name: Self.eventChannelName,
      binaryMessenger: messenger
    )
    eventChannel?.setStreamHandler(self)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "bind":
      let args = call.arguments as? [String: Any]
      let id = args?["remoteId"] as? String
      let fresh = args?["fresh"] as? Bool ?? false
      guard let id, !id.isEmpty else {
        result(false)
        return
      }
      workQueue.async {
        self.bind(remoteId: id, fresh: fresh) { ok in
          DispatchQueue.main.async { result(ok) }
        }
      }
    case "enqueue":
      if let data = call.arguments as? FlutterStandardTypedData {
        workQueue.async { self.enqueue(data.data) }
      }
      result(nil)
    case "enqueueBatch":
      // ACK immediately — Dart fire-and-forgets; work runs on pacer queue.
      if let list = call.arguments as? [FlutterStandardTypedData] {
        workQueue.async {
          for item in list {
            self.enqueue(item.data)
          }
        }
      } else if let list = call.arguments as? [Any] {
        workQueue.async {
          for item in list {
            if let typed = item as? FlutterStandardTypedData {
              self.enqueue(typed.data)
            }
          }
        }
      }
      result(nil)
    case "clear":
      workQueue.async {
        // Report what was discarded so Dart can log it (clip trace).
        let n = self.frames.count
        let started = self.streamStarted
        let sent = self.traceSpeechSent
        let sinceWrite = self.lastWriteMs == 0 ? -1 : Int(Self.nowMs() &- self.lastWriteMs)
        // Stop the timer too: with an empty queue and no started stream, tick()
        // returns at the start watermark and never cancels it, so
        // isTransmitting stays true and display/photo traffic keeps yielding.
        self.timer?.cancel()
        self.timer = nil
        self.clearFrames()
        DispatchQueue.main.async {
          result([
            "frames": n, "started": started, "sentSpeech": sent, "sinceWriteMs": sinceWrite,
          ])
        }
      }
    case "finish":
      workQueue.async {
        let n = self.frames.count
        // The next tick stops the stream once the queue is empty.
        self.finishing = self.timer != nil
        DispatchQueue.main.async { result(n) }
      }
    case "stop":
      workQueue.async { self.stop() }
      result(nil)
    case "armEmpty":
      workQueue.async { self.reportEmpty = true }
      result(nil)
    case "bufferedFrames":
      workQueue.async {
        let n = self.frames.count
        let transmitting = self.isTransmitting(depth: n)
        DispatchQueue.main.async {
          // Map so Dart can keep soft-yield during underrun grace.
          result([
            "depth": n,
            "transmitting": transmitting,
          ])
        }
      }
    case "txStats":
      workQueue.async {
        let depth = self.frames.count
        let map: [String: Any] = [
          "depth": depth,
          "transmitting": self.isTransmitting(depth: depth),
          "highWater": self.highWater,
          "underrunSkips": self.underrunSkips,
          "busyRetries": self.busyRetries,
          "drops": self.drops,
          "catchUpWrites": self.catchUpWrites,
          "comfortWrites": self.comfortWrites,
          "streamStarts": self.streamStarts,
          "lastStartWaitedMs": self.lastStartWaitedMs,
          "lastStartDepth": self.lastStartDepth,
          "healthy": depth >= Self.healthyDepthFrames,
        ]
        DispatchQueue.main.async { result(map) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Bind (connect shared link → discover → resolve Audio TX)

  /// [fresh] swaps in a new `CBCentralManager`. iOS can leave this manager's
  /// write-without-response flow control stuck (one frame out, then never
  /// ready again) while flutter_blue_plus's link stays healthy; rebinding on
  /// the same manager reproduces it every time.
  private func bind(remoteId: String, fresh: Bool, completion: @escaping (Bool) -> Void) {
    // Cancel any in-flight bind so its timeout cannot clobber this one.
    finishBind(false)
    if fresh, let old = central {
      NoaLog.debug("[HaloAudioTxPacer] bind: fresh central manager")
      old.delegate = nil
      // Kept alive, not released: releasing a manager drops its connection
      // claim, which could disturb the shared link FBP owns (see stop()).
      retiredCentrals.append(old)
      if retiredCentrals.count > Self.maxRetiredCentrals {
        retiredCentrals.removeFirst()
      }
      central = nil
      peripheral = nil
      audioTx = nil
    }
    self.remoteId = remoteId
    bindContinuation = completion
    armBindTimeout()
    if central == nil {
      central = CBCentralManager(delegate: self, queue: workQueue, options: nil)
    } else if central?.state == .poweredOn {
      tryBindPeripheral()
    }
  }

  private func armBindTimeout() {
    bindTimeoutWork?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.bindContinuation != nil else { return }
      NoaLog.debug("[HaloAudioTxPacer] bind timeout — Dart pacer fallback")
      self.finishBind(false)
    }
    bindTimeoutWork = work
    workQueue.asyncAfter(deadline: .now() + Self.bindTimeoutSec, execute: work)
  }

  private func tryBindPeripheral() {
    guard let central, central.state == .poweredOn, let remoteId else {
      finishBind(false)
      return
    }
    let connected = central.retrieveConnectedPeripherals(withServices: [Self.serviceUUID])
    let target =
      connected.first {
        $0.identifier.uuidString.caseInsensitiveCompare(remoteId) == .orderedSame
      }
      ?? connected.first

    guard let peripheral = target else {
      NoaLog.debug("[HaloAudioTxPacer] bind: no connected peripheral for \(remoteId)")
      finishBind(false)
      return
    }
    self.peripheral = peripheral
    peripheral.delegate = self
    // Second in-process connection to an already-connected device resolves
    // immediately against the shared system link (no new physical connect).
    central.connect(peripheral, options: nil)
  }

  private func finishBind(_ ok: Bool) {
    bindTimeoutWork?.cancel()
    bindTimeoutWork = nil
    let c = bindContinuation
    bindContinuation = nil
    if !ok, c != nil {
      audioTx = nil
    }
    c?(ok)
  }

  // MARK: - Queue + pacing

  private func isTransmitting(depth: Int) -> Bool {
    depth > 0 || underrunGraceRemaining > 0 || timer != nil
  }

  private func enqueue(_ data: Data) {
    guard audioTx != nil, peripheral != nil else { return }
    if frames.count >= Self.maxFrames {
      // Drop oldest only — clearing the entire queue deleted seconds of
      // already-encoded speech and sounded like TTS "eating" words.
      let removeCount = frames.count - Self.maxFrames + 1
      if removeCount > 0 {
        frames.removeFirst(min(removeCount, frames.count))
      }
      drops += 1
      dropLogCounter += 1
      if dropLogCounter % Self.dropLogEvery == 0 {
        NoaLog.debug(
          "[HALO_BACKPRESSURE] Buffer full — dropped \(removeCount) oldest (max=\(Self.maxFrames) depth=\(frames.count))"
        )
      }
    }
    // Cache first 40B frame as underrun comfort pad.
    if comfortFrame == nil, data.count == 40 {
      comfortFrame = data
    }
    if frames.isEmpty && !streamStarted {
      firstEnqueueMs = DispatchTime.now().uptimeNanoseconds / 1_000_000
    }
    frames.append(data)
    if frames.count > highWater {
      highWater = frames.count
    }
    underrunGraceRemaining = 0
    finishing = false
    startTimerIfNeeded()
  }

  private func clearFrames() {
    frames.removeAll(keepingCapacity: true)
    reportEmpty = false
    underrunGraceRemaining = 0
    finishing = false
    streamStarted = false
    firstEnqueueMs = 0
    nextDeadline = nil
  }

  private func stop() {
    timer?.cancel()
    timer = nil
    clearFrames()
    busyLogCounter = 0
    underrunLogCounter = 0
    consecutiveBusyTicks = 0
    catchUpWrites = 0
    comfortWrites = 0
    comfortFrame = nil
    nextDeadline = nil
    // Do NOT cancelPeripheralConnection — FBP owns the shared BLE link.
    // Dropping our refs is enough; cancelling can disrupt the main connection.
    peripheral = nil
    audioTx = nil
    remoteId = nil
    finishBind(false)
  }

  private func startTimerIfNeeded() {
    if timer != nil { return }
    let t = DispatchSource.makeTimerSource(queue: workQueue)
    // Zero leeway — timer coalescing under lock stretched speaker cadence.
    t.schedule(
      deadline: .now(),
      repeating: .nanoseconds(Int(Self.intervalNs)),
      leeway: .nanoseconds(0)
    )
    t.setEventHandler { [weak self] in
      self?.tick()
    }
    timer = t
    t.resume()
  }

  private func framesBehindSchedule(now: DispatchTime) -> Int {
    guard let deadline = nextDeadline else { return 1 }
    if now.uptimeNanoseconds <= deadline.uptimeNanoseconds {
      return 1
    }
    let lateNs = now.uptimeNanoseconds &- deadline.uptimeNanoseconds
    let extra = Int(lateNs / Self.intervalNs)
    return min(Self.maxCatchUpFrames, 1 + extra)
  }

  private func advanceDeadline(wrote: Int, now: DispatchTime) {
    guard wrote > 0 else { return }
    let step = DispatchTimeInterval.nanoseconds(Int(Self.intervalNs) * wrote)
    if let deadline = nextDeadline {
      nextDeadline = deadline + step
      // Snap if still badly behind (avoid unbounded catch-up after long stalls).
      if let d = nextDeadline, d.uptimeNanoseconds + 50_000_000 < now.uptimeNanoseconds {
        nextDeadline = now + .nanoseconds(Int(Self.intervalNs))
      }
    } else {
      nextDeadline = now + step
    }
  }

  private func canWriteOrTrackBusy(peripheral: CBPeripheral) -> Bool {
    guard peripheral.canSendWriteWithoutResponse else {
      busyRetries += 1
      consecutiveBusyTicks += 1
      busyLogCounter += 1
      if busyLogCounter % Self.busyLogEvery == 0 {
        NoaLog.debug(
          "[HALO_TX][GATT_BUSY] skipped=\(busyLogCounter) consecutive=\(consecutiveBusyTicks) (timer kept)"
        )
      }
      if consecutiveBusyTicks >= Self.maxConsecutiveBusyTicks {
        NoaLog.debug("[HALO_TX] GATT busy for ~600ms — emitting link_lost")
        timer?.cancel()
        timer = nil
        clearFrames()
        consecutiveBusyTicks = 0
        self.peripheral = nil
        self.audioTx = nil
        emitLinkLost(reason: "gatt_busy_timeout")
        remoteId = nil
      }
      return false
    }
    consecutiveBusyTicks = 0
    return true
  }

  private func writeComfortFrame(
    peripheral: CBPeripheral,
    audioTx: CBCharacteristic
  ) -> Bool {
    guard canWriteOrTrackBusy(peripheral: peripheral) else { return false }
    guard let pad = comfortFrame else { return false }
    peripheral.writeValue(pad, for: audioTx, type: .withoutResponse)
    comfortWrites += 1
    noteWrite(speech: 0, comfort: 1)
    return true
  }

  /// Writes up to [count] queued frames as one N×40 payload. Returns 0 if busy.
  private func writeQueueBatch(
    peripheral: CBPeripheral,
    audioTx: CBCharacteristic,
    count: Int
  ) -> Int {
    guard count > 0, !frames.isEmpty else { return 0 }
    guard canWriteOrTrackBusy(peripheral: peripheral) else { return 0 }
    let n = min(count, frames.count, Self.maxFramesPerGattWrite)
    var payload = Data(capacity: n * Self.lc3FrameBytes)
    for _ in 0..<n {
      let f = frames.removeFirst()
      payload.append(f)
    }
    peripheral.writeValue(payload, for: audioTx, type: .withoutResponse)
    noteWrite(speech: n, comfort: 0)
    if frames.isEmpty {
      underrunGraceRemaining = Self.underrunGraceTicks
    }
    return n
  }

  private func tick() {
    guard let peripheral, let audioTx else {
      timer?.cancel()
      timer = nil
      nextDeadline = nil
      // Only notify when we previously had a remote — avoid noise after Dart stop().
      if remoteId != nil {
        let reason = "gatt_null"
        remoteId = nil
        emitLinkLost(reason: reason)
      }
      return
    }

    let depth = frames.count

    // Start watermark: hold until depth or force-start timeout.
    if !streamStarted {
      let nowMs = DispatchTime.now().uptimeNanoseconds / 1_000_000
      let waited = firstEnqueueMs == 0 ? UInt64(0) : nowMs &- firstEnqueueMs
      if !finishing && depth < Self.startWatermarkFrames && waited < Self.startForceMs {
        return
      }
      streamStarted = true
      nextDeadline = DispatchTime.now()
      streamStarts += 1
      lastStartWaitedMs = Int(waited)
      lastStartDepth = depth
      NoaLog.debug(
        "[HALO_TX] stream start depth=\(depth) waitedMs=\(waited)"
      )
      let pause = lastWriteMs == 0 ? -1 : Int(nowMs &- lastWriteMs)
      emitTrace([
        "kind": "start", "depth": depth, "waitedMs": Int(waited),
        "pauseMs": pause, "prevSpeech": traceSpeechSent, "prevComfort": traceComfortSent,
      ])
      traceSpeechSent = 0
      traceComfortSent = 0
      traceStreamStartMs = nowMs
      lastWriteMs = nowMs
    }

    let now = DispatchTime.now()
    var toWrite = framesBehindSchedule(now: now)
    var wrote = 0

    while wrote < toWrite {
      if frames.isEmpty {
        underrunGraceRemaining -= 1
        if underrunGraceRemaining >= 0 && !finishing {
          underrunSkips += 1
          underrunLogCounter += 1
          if underrunLogCounter % Self.underrunLogEvery == 0 {
            NoaLog.debug(
              "[HALO_TX][UNDERRUN] grace comfort remaining=\(underrunGraceRemaining) hasPad=\(comfortFrame != nil ? 1 : 0)"
            )
          }
          if comfortFrame != nil {
            if !writeComfortFrame(peripheral: peripheral, audioTx: audioTx) {
              break
            }
            wrote += 1
            continue
          }
          wrote += 1
          continue
        }
        timer?.cancel()
        timer = nil
        finishing = false
        streamStarted = false
        firstEnqueueMs = 0
        nextDeadline = nil
        emitTrace([
          "kind": "end", "speech": traceSpeechSent, "comfort": traceComfortSent,
          "durMs": Int(Self.nowMs() &- traceStreamStartMs),
        ])
        emitEmpty()
        return
      }

      let batch = min(toWrite - wrote, Self.maxFramesPerGattWrite, frames.count)
      let n = writeQueueBatch(peripheral: peripheral, audioTx: audioTx, count: batch)
      if n == 0 {
        break
      }
      if n > 1 || wrote > 0 {
        catchUpWrites += 1
      }
      wrote += n
    }

    advanceDeadline(wrote: max(wrote, 1), now: now)
  }

  private static func nowMs() -> UInt64 {
    DispatchTime.now().uptimeNanoseconds / 1_000_000
  }

  /// Logs a mid-stream pause of 100 ms or more between writes to Halo.
  private func noteWrite(speech: Int, comfort: Int) {
    let now = Self.nowMs()
    if streamStarted, lastWriteMs != 0, now &- lastWriteMs >= 100 {
      emitTrace([
        "kind": "gap", "pauseMs": Int(now &- lastWriteMs),
        "speechBefore": traceSpeechSent, "depth": frames.count,
      ])
    }
    lastWriteMs = now
    traceSpeechSent += speech
    traceComfortSent += comfort
  }

  private func emitTrace(_ fields: [String: Any]) {
    var map = fields
    map["event"] = "tx_trace"
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(map)
    }
  }

  private func emitEmpty() {
    reportEmpty = false
    underrunGraceRemaining = 0
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?("empty")
    }
  }

  // MARK: - CBCentralManagerDelegate

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    if central.state == .poweredOn, bindContinuation != nil {
      tryBindPeripheral()
    } else if central.state != .poweredOn {
      if bindContinuation != nil {
        finishBind(false)
      }
      workQueue.async { self.stopPacingOnLinkLoss(reason: "BT state changed") }
    }
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard peripheral === self.peripheral else { return }
    peripheral.discoverServices([Self.serviceUUID])
  }

  func centralManager(
    _ central: CBCentralManager,
    didFailToConnect peripheral: CBPeripheral,
    error: Error?
  ) {
    guard peripheral === self.peripheral else { return }
    NoaLog.debug("[HaloAudioTxPacer] connect failed: \(error?.localizedDescription ?? "?")")
    finishBind(false)
  }

  func centralManager(
    _ central: CBCentralManager,
    didDisconnectPeripheral peripheral: CBPeripheral,
    error: Error?
  ) {
    guard peripheral === self.peripheral else { return }
    stopPacingOnLinkLoss(reason: "disconnected")
  }

  private func stopPacingOnLinkLoss(reason: String) {
    guard peripheral != nil || audioTx != nil else { return }
    NoaLog.debug("[HaloAudioTxPacer] link lost (\(reason)) — stopping pacer")
    timer?.cancel()
    timer = nil
    clearFrames()
    peripheral = nil
    audioTx = nil
    emitLinkLost(reason: reason)
  }

  private func emitLinkLost(reason: String) {
    guard let sink = eventSink else { return }
    // Frames written in the stream that died: a stuck manager writes one
    // frame and then stays busy, a congested link gets far more out first.
    let sentSpeech = traceSpeechSent
    let sentComfort = traceComfortSent
    DispatchQueue.main.async {
      sink([
        "event": "link_lost", "reason": reason,
        "sentSpeech": sentSpeech, "sentComfort": sentComfort,
      ])
    }
  }
}

// MARK: - CBPeripheralDelegate

extension HaloAudioTxPacer: CBPeripheralDelegate {
  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    guard peripheral === self.peripheral else { return }
    guard error == nil,
      let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID })
    else {
      finishBind(false)
      return
    }
    peripheral.discoverCharacteristics([Self.audioTxUUID], for: service)
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: Error?
  ) {
    guard peripheral === self.peripheral else { return }
    guard error == nil,
      let tx = service.characteristics?.first(where: { $0.uuid == Self.audioTxUUID })
    else {
      finishBind(false)
      return
    }
    audioTx = tx
    NoaLog.debug("[HaloAudioTxPacer] bind ok \(remoteId ?? "")")
    finishBind(true)
  }

  /// Safety net if the timer was cancelled; normal busy path keeps the timer.
  func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
    guard peripheral === self.peripheral else { return }
    workQueue.async {
      guard !self.frames.isEmpty || self.underrunGraceRemaining > 0 else { return }
      self.startTimerIfNeeded()
    }
  }
}

extension HaloAudioTxPacer: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }
}
