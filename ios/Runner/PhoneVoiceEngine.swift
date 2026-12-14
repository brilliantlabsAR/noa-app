import AVFoundation
import Flutter

/// Phone (glassless) mode: ONE AVAudioEngine with Apple voice processing on
/// both input and output. The mic tap and the NeuTTS player share it, so TTS
/// is the VPIO far-end and is cancelled from the mic. With the `record`
/// plugin, voice processing lived in the plugin's own engine and our TTS
/// engine was only "other audio" — echo reached the mic at about half the
/// user's level (SDK voice_assistant uses this same one-engine layout).
///
/// The engine instance is kept for the app lifetime: re-creating a VP engine
/// on iOS can bring the next input side up silent.
final class PhoneVoiceEngine: NSObject, FlutterStreamHandler {
  static let shared = PhoneVoiceEngine()

  static let methodChannelName = "xyz.brilliant.noa/phone_voice_engine"
  static let micEventChannelName = "xyz.brilliant.noa/phone_voice_engine/mic"

  private var engine: AVAudioEngine?
  private var vpEnabled = false
  private(set) var micActive = false
  private var tapInstalled = false
  private let micOutFormat = AVAudioFormat(
    commonFormat: .pcmFormatInt16,
    sampleRate: 16000,
    channels: 1,
    interleaved: true
  )!
  private var eventSink: FlutterEventSink?
  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private var observersInstalled = false

  /// Engine is stopping — the TTS player attached to it must be dropped.
  var onWillStop: (() -> Void)?
  /// True while a TTS utterance is playing on this engine. A mic stop then
  /// only removes the tap; the engine keeps running until the reply ends
  /// ([ttsUtteranceEnded]) so Dart mic restarts never cut agent speech.
  var isTtsUtteranceActive: (() -> Bool)?
  /// Engine restarted after an interruption / config change — resume TTS.
  var onRestarted: (() -> Void)?

  /// Mic tap format as last installed (diagnostic).
  private(set) var inputFormatDescription = "none"

  /// The shared engine while the phone mic is live, else nil. TTS plays here
  /// only in that case.
  var runningEngine: AVAudioEngine? {
    guard micActive, let engine = engine, engine.isRunning else {
      return nil
    }
    return engine
  }

  func register(with messenger: FlutterBinaryMessenger) {
    guard methodChannel == nil else {
      return
    }
    let ch = FlutterMethodChannel(name: Self.methodChannelName, binaryMessenger: messenger)
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "startMic":
        let args = call.arguments as? [String: Any]
        let autoGain = (args?["autoGain"] as? Bool) ?? true
        result(self.startMic(autoGain: autoGain))
      case "stopMic":
        self.stopMic()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    methodChannel = ch
    let ev = FlutterEventChannel(name: Self.micEventChannelName, binaryMessenger: messenger)
    ev.setStreamHandler(self)
    eventChannel = ev
  }

  // MARK: - FlutterStreamHandler

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  // MARK: - Mic

  /// Returns nil on success, else an error message for Dart to log.
  private func startMic(autoGain: Bool) -> String? {
    if micActive, let engine = engine, engine.isRunning {
      return nil
    }
    let engine = self.engine ?? AVAudioEngine()
    self.engine = engine
    if engine.isRunning && vpEnabled {
      // Kept running for an in-flight reply after a mic stop — just re-tap.
      if let err = installTap(on: engine) {
        return err
      }
      micActive = true
      NoaLog.debug("[PhoneVoiceEngine] mic re-tapped on running engine")
      return nil
    }
    if engine.isRunning {
      // VP must be toggled on a stopped engine.
      onWillStop?()
      engine.stop()
    }
    if !vpEnabled {
      do {
        try engine.inputNode.setVoiceProcessingEnabled(true)
        try engine.outputNode.setVoiceProcessingEnabled(true)
        vpEnabled = true
      } catch {
        return "voice processing setup failed: \(error)"
      }
    }
    engine.inputNode.isVoiceProcessingAGCEnabled = autoGain
    if #available(iOS 17.0, *) {
      // Do not duck our own speaker output (or other app audio) hard.
      engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration =
        AVAudioVoiceProcessingOtherAudioDuckingConfiguration(
          enableAdvancedDucking: false,
          duckingLevel: .min
        )
    }
    // Touch the mixer so the output side is connected before start.
    _ = engine.mainMixerNode
    if let err = installTap(on: engine) {
      return err
    }
    engine.prepare()
    do {
      try engine.start()
    } catch {
      removeTap()
      return "engine start failed: \(error)"
    }
    micActive = true
    installObservers()
    NoaLog.debug("[PhoneVoiceEngine] mic started (VP in+out, agc=\(autoGain))")
    return nil
  }

  private func stopMic() {
    guard micActive || tapInstalled else {
      return
    }
    micActive = false
    removeTap()
    if isTtsUtteranceActive?() == true {
      NoaLog.debug("[PhoneVoiceEngine] mic stopped — engine kept for in-flight TTS")
      return
    }
    onWillStop?()
    engine?.stop()
    NoaLog.debug("[PhoneVoiceEngine] mic stopped (engine kept)")
  }

  /// AppDelegate: the reply on this engine finished or was stopped. Stops the
  /// engine if the mic went away meanwhile.
  func ttsUtteranceEnded() {
    guard !micActive, let engine = engine, engine.isRunning else {
      return
    }
    onWillStop?()
    engine.stop()
    NoaLog.debug("[PhoneVoiceEngine] engine stopped after TTS (mic already off)")
  }

  /// Full stop for app termination.
  func shutdown() {
    micActive = false
    removeTap()
    onWillStop?()
    engine?.stop()
  }

  private func installTap(on engine: AVAudioEngine) -> String? {
    removeTap()
    let input = engine.inputNode
    let inFormat = input.outputFormat(forBus: 0)
    guard inFormat.sampleRate > 0, inFormat.channelCount > 0 else {
      return "input format unavailable (\(inFormat))"
    }
    // Local converter captured by this tap only — the render thread never
    // reads a property that main swaps on reinstall.
    guard let converter = AVAudioConverter(from: inFormat, to: micOutFormat) else {
      return "no converter \(inFormat) → 16 kHz int16"
    }
    inputFormatDescription = "\(Int(inFormat.sampleRate))Hz/\(inFormat.channelCount)ch"
    input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, _ in
      self?.convertAndSend(buffer, converter: converter)
    }
    tapInstalled = true
    return nil
  }

  private func removeTap() {
    if tapInstalled, let engine = engine {
      engine.inputNode.removeTap(onBus: 0)
    }
    tapInstalled = false
  }

  private func convertAndSend(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter) {
    guard buffer.frameLength > 0 else {
      return
    }
    let ratio = micOutFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 32)
    guard let out = AVAudioPCMBuffer(pcmFormat: micOutFormat, frameCapacity: capacity) else {
      return
    }
    var fed = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
      if fed {
        status.pointee = .noDataNow
        return nil
      }
      fed = true
      status.pointee = .haveData
      return buffer
    }
    guard error == nil, out.frameLength > 0, let samples = out.int16ChannelData else {
      return
    }
    let data = Data(bytes: samples[0], count: Int(out.frameLength) * 2)
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(FlutterStandardTypedData(bytes: data))
    }
  }

  // MARK: - Interruptions / config changes

  private func installObservers() {
    guard !observersInstalled else {
      return
    }
    observersInstalled = true
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance()
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleConfigurationChange(_:)),
      name: .AVAudioEngineConfigurationChange,
      object: nil
    )
  }

  @objc private func handleInterruption(_ notification: Notification) {
    // Posted on an arbitrary queue — all engine/TTS state is main-only.
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.handleInterruption(notification)
      }
      return
    }
    let hadMic = micActive
    guard hadMic || isTtsUtteranceActive?() == true,
          let info = notification.userInfo,
          let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
      return
    }
    switch type {
    case .began:
      NoaLog.debug("[PhoneVoiceEngine] interruption began")
      if hadMic {
        notifyDart("onInterruption", "interruption_began")
      }
    case .ended:
      restartEngine(reason: "interruption_ended")
      if hadMic && engine?.isRunning == true {
        notifyDart("onInterruptionEnded", nil)
      }
    @unknown default:
      break
    }
  }

  @objc private func handleConfigurationChange(_ notification: Notification) {
    // AVFoundation posts this on an internal queue — hop to main.
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [weak self] in
        self?.handleConfigurationChange(notification)
      }
      return
    }
    let ttsActive = isTtsUtteranceActive?() == true
    guard micActive || ttsActive,
          let changed = notification.object as? AVAudioEngine,
          changed === engine else {
      return
    }
    // Route/format change stops the engine; the input format may differ now.
    restartEngine(reason: "configuration_change")
  }

  private func restartEngine(reason: String) {
    let ttsActive = isTtsUtteranceActive?() == true
    guard micActive || ttsActive, let engine = engine else {
      return
    }
    // Mic off but a reply still playing: restart for TTS only, no tap.
    if micActive, let err = installTap(on: engine) {
      NoaLog.debug("[PhoneVoiceEngine] restart (\(reason)) tap failed: \(err)")
      notifyDart("onInterruption", "restart_failed")
      return
    }
    do {
      try AVAudioSession.sharedInstance().setActive(true)
      if !engine.isRunning {
        try engine.start()
      }
      NoaLog.debug("[PhoneVoiceEngine] restarted (\(reason))")
      onRestarted?()
    } catch {
      NoaLog.debug("[PhoneVoiceEngine] restart (\(reason)) failed: \(error)")
      notifyDart("onInterruption", "restart_failed")
    }
  }

  private func notifyDart(_ method: String, _ reason: String?) {
    DispatchQueue.main.async { [weak self] in
      self?.methodChannel?.invokeMethod(method, arguments: reason)
    }
  }
}
