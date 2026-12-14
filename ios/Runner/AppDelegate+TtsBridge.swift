import AVFoundation
import Flutter
import UIKit

// The `tts_audio_bridge` channel: streamed speech playback on its own
// engine or on the phone-mic voice-processing engine, ducking and teardown.

extension AppDelegate {
  func setupPhoneVoiceEngine(messenger: FlutterBinaryMessenger) {
    let voice = PhoneVoiceEngine.shared
    voice.register(with: messenger)
    voice.isTtsUtteranceActive = { [weak self] in
      guard let self = self else {
        return false
      }
      return self.ttsOnSharedEngine && self.ttsSharedUtteranceActive
    }
    voice.onWillStop = { [weak self] in
      self?.detachTtsFromSharedEngine()
    }
    voice.onRestarted = { [weak self] in
      guard let self = self, self.ttsOnSharedEngine, self.ttsSharedUtteranceActive,
            let player = self.ttsPlayer else {
        return
      }
      if !player.isPlaying {
        player.play()
      }
    }
  }

  /// Drops the TTS player from the shared engine (phone mic stopping). Queued
  /// buffers' completion handlers fire on stop, so a pending
  /// waitForPlaybackComplete still resolves. Next startStream rebuilds.
  private func detachTtsFromSharedEngine() {
    guard ttsOnSharedEngine else {
      return
    }
    if let player = ttsPlayer {
      player.stop()
      player.reset()
      ttsEngine?.detach(player)
    }
    ttsPlayer = nil
    ttsEngine = nil
    ttsOnSharedEngine = false
    ttsSharedUtteranceActive = false
    ttsStreamPrepared = false
    ttsScheduledFrames = 0
    NoaLog.debug("[TTS-Bridge] TTS player detached from shared phone engine")
  }

  /// The reply on the shared engine finished or was stopped — lets the engine
  /// stop if the phone mic went away mid-reply.
  private func endSharedTtsUtterance() {
    guard ttsOnSharedEngine, ttsSharedUtteranceActive else {
      return
    }
    ttsSharedUtteranceActive = false
    PhoneVoiceEngine.shared.ttsUtteranceEnded()
  }

  // MARK: - TTS Audio Bridge

  func setupTTSBridge(messenger: FlutterBinaryMessenger) {
    guard ttsBridgeChannel == nil else { return }
    
    let channel = FlutterMethodChannel(
      name: "tts_audio_bridge",
     binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "startStream":
        let sr = (call.arguments as? NSNumber)?.doubleValue ?? 16000
        self?.startTTSStream(sampleRate: sr)
        // Diagnostic for Dart logs (NoaLog does not reach `flutter run`).
        result(self?.ttsStreamDiagnostic())
      case "appendChunk":
        if let typed = call.arguments as? FlutterStandardTypedData {
          self?.appendTTSChunk(typedData: typed)
        }
        result(nil)
      case "stopStream":
        self?.stopTTSStream()
        result(nil)
      case "waitForPlaybackComplete":
        self?.waitForPlaybackComplete(result: result)
        return  // result is called by the sentinel completion callback
      case "setTtsDuck":
        let map = call.arguments as? [String: Any]
        let gain = (map?["gain"] as? NSNumber)?.doubleValue ?? 1.0
        let ramp = (map?["rampMs"] as? NSNumber)?.doubleValue ?? 80.0
        self?.setTtsDuck(targetGain: gain, durationMs: ramp)
        result(nil)
      case "startBleKeepAlive":
        let sr = (call.arguments as? NSNumber)?.doubleValue ?? 16000
        let started = self?.startBleKeepAlive(sampleRate: sr) ?? false
        result(started)
      case "stopBleKeepAlive":
        self?.stopBleKeepAlive()
        result(nil)
      case "setHaloBleAudioOutput":
        let active = (call.arguments as? NSNumber)?.boolValue ?? false
        self?.haloBleAudioOutputActive = active
        NoaLog.debug("[Audio] Halo BLE audio output=\(active)")
        result(nil)
      case "teardownAudio":
        // Return immediately so Flutter is never blocked, then perform engine
        // teardown after a short delay so BLE / LiveKit audio clients settle.
        // setActive(false) is NOT called here — VAD keeps the session alive;
        // full deactivation only happens in applicationWillTerminate.
        result(nil)
        let keepAliveGeneration = self?.bleKeepAliveGeneration ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
          guard let self = self else { return }
          // A keep-alive started inside this window belongs to a new hold.
          if self.bleKeepAliveGeneration == keepAliveGeneration {
            self.stopBleKeepAlive()
          }
          self.teardownAudioEnginesOnly()
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    ttsBridgeChannel = channel
  }
  
  /// Ramp AVAudioPlayerNode volume for soft barge-in (StageAI setTtsDuck).
  private func setTtsDuck(targetGain: Double, durationMs: Double) {
    let target = Float(max(0.0, min(1.0, targetGain)))
    duckStartGain = duckCurrentGain
    duckTargetGain = target
    let frames = Int((durationMs / 1000.0) * ttsSampleRate)
    duckRampFramesTotal = max(1, frames)
    duckRampFramesRemaining = duckRampFramesTotal
    applyDuckGainNow()
    duckRampTimer?.invalidate()
    let stepFrames = max(1, Int(ttsSampleRate * 0.010))  // 10 ms of frames
    duckRampTimer = Timer.scheduledTimer(withTimeInterval: 0.010, repeats: true) {
      [weak self] timer in
      guard let self = self else {
        timer.invalidate()
        return
      }
      self.advanceDuckGain(byFrames: stepFrames)
      if self.duckRampFramesRemaining <= 0 {
        timer.invalidate()
        if self.duckRampTimer === timer {
          self.duckRampTimer = nil
        }
      }
    }
  }

  private func applyDuckGainNow() {
    let base: Float = ttsOnSharedEngine ? Self.sharedEngineTtsGain : 1.0
    ttsPlayer?.volume = duckCurrentGain * base
  }

  private func advanceDuckGain(byFrames frames: Int) {
    guard duckRampFramesRemaining > 0 else {
      duckCurrentGain = duckTargetGain
      applyDuckGainNow()
      return
    }
    let step = min(frames, duckRampFramesRemaining)
    duckRampFramesRemaining -= step
    let t = 1.0 - (Float(duckRampFramesRemaining) / Float(duckRampFramesTotal))
    duckCurrentGain = duckStartGain + (duckTargetGain - duckStartGain) * t
    applyDuckGainNow()
  }

  /// Which engine the reply plays on and the session it plays in — the echo
  /// canceller only has a reference when this says `shared`.
  private func ttsStreamDiagnostic() -> String {
    let session = AVAudioSession.sharedInstance()
    let port = session.currentRoute.outputs.first?.portType.rawValue ?? "none"
    let voice = PhoneVoiceEngine.shared
    return "engine=\(ttsOnSharedEngine ? "shared" : "standalone") "
      + "micLive=\(voice.micActive) mode=\(session.mode.rawValue) "
      + "out=\(port) vol=\(String(format: "%.2f", session.outputVolume)) "
      + "sr=\(Int(session.sampleRate)) in=\(voice.inputFormatDescription)"
  }

  private func startTTSStream(sampleRate: Double) {
    // Phone mic live → play on its voice-processing engine so TTS is the
    // echo-cancel reference. The session is already playAndRecord + voiceChat
    // for capture; re-applying mode .default here would undo that.
    let sharedEngine = PhoneVoiceEngine.shared.runningEngine
    if sharedEngine == nil {
      // Phone TTS needs an active session; prefer speaker only when no headphones.
      configureBackgroundAudioSession(activate: true)
    }
    if (sharedEngine != nil) != ttsOnSharedEngine {
      // Mic started or stopped since the last utterance — rebuild on the
      // right engine.
      if ttsOnSharedEngine {
        detachTtsFromSharedEngine()
        // Engine may only have been kept alive for the last reply.
        PhoneVoiceEngine.shared.ttsUtteranceEnded()
      } else {
        ttsPlayer?.stop()
        ttsPlayer?.reset()
        ttsEngine?.stop()
        ttsPlayer = nil
        ttsEngine = nil
        ttsStreamPrepared = false
      }
    }

    ttsSampleRate = sampleRate
    ttsScheduledFrames = 0
    duckCurrentGain = 1.0
    duckTargetGain = 1.0
    duckRampFramesRemaining = 0
    duckRampTimer?.invalidate()
    duckRampTimer = nil
    applyDuckGainNow()
    
    // Reuse the warm engine — stopTTSStream only stops/resets the player,
    // so the engine keeps running between utterances.
    if ttsStreamPrepared, let player = ttsPlayer, let engine = ttsEngine, engine.isRunning {
      if ttsOnSharedEngine {
        ttsSharedUtteranceActive = true
      }
      if !player.isPlaying { player.play() }
      // Schedule a short silent pad (20ms) so the hardware render cycle has
      // real buffered frames before the first real PCM chunk arrives via
      // appendChunk. Without this, the brief empty-queue gap after
      // player.reset() + player.play() causes an audible glitch/pop on the
      // first chunk of each utterance.
      if let padFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: sampleRate,
        channels: 1,
        interleaved: false
      ) {
        let padFrames = AVAudioFrameCount(sampleRate * 0.020)  // 20 ms silence
        if let padBuffer = AVAudioPCMBuffer(pcmFormat: padFormat, frameCapacity: padFrames) {
          padBuffer.frameLength = padFrames
          // floatChannelData is zero-filled by default — no explicit memset needed.
          player.scheduleBuffer(padBuffer)
        }
      }
      return
    }
    
    // Fresh start
    ttsStreamPrepared = false
    guard let format = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: sampleRate,
      channels: 1,
      interleaved: false
    ) else { return }

    if let shared = sharedEngine {
      // A player left on the shared engine at another rate is replaced.
      if ttsOnSharedEngine, let old = ttsPlayer {
        old.stop()
        shared.detach(old)
      }
      let player = AVAudioPlayerNode()
      shared.attach(player)
      shared.connect(player, to: shared.mainMixerNode, format: format)
      player.play()
      ttsEngine = shared
      ttsPlayer = player
      ttsOnSharedEngine = true
      ttsSharedUtteranceActive = true
      ttsStreamPrepared = true
      applyDuckGainNow()
      NoaLog.debug("[TTS-Bridge] Stream started at \(sampleRate) Hz on shared phone VP engine")
      return
    }

    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    engine.attach(player)

    engine.connect(player, to: engine.mainMixerNode, format: format)

    do {
      try engine.start()
    } catch {
      NoaLog.debug("[TTS-Bridge] AVAudioEngine start failed: \(error)")
      return
    }

    player.play()
    ttsEngine = engine
    ttsPlayer = player
    ttsOnSharedEngine = false
    ttsStreamPrepared = true
    applyDuckGainNow()
    NoaLog.debug("[TTS-Bridge] Stream started at \(sampleRate) Hz")
  }
  
  private func appendTTSChunk(typedData: FlutterStandardTypedData) {
    guard let player = ttsPlayer else { return }
    
    let doubles = typedData.data.withUnsafeBytes {
      Array($0.bindMemory(to: Double.self))
    }
    guard !doubles.isEmpty else { return }
    
    guard let format = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: ttsSampleRate,
      channels: 1,
      interleaved: false
    ) else { return }
    
    guard let buffer = AVAudioPCMBuffer(
      pcmFormat: format,
      frameCapacity: AVAudioFrameCount(doubles.count)
    ) else { return }
    
    buffer.frameLength = AVAudioFrameCount(doubles.count)
    let channelData = buffer.floatChannelData![0]
    for i in 0..<doubles.count {
      channelData[i] = Float(doubles[i])
    }
    
    player.scheduleBuffer(buffer)
    ttsScheduledFrames += Int64(doubles.count)
  }
  
  private func stopTTSStream() {
    guard let player = ttsPlayer else { return }
    player.stop()
    player.reset()
    ttsScheduledFrames = 0
    NoaLog.debug("[TTS-Bridge] Stream stopped (engine kept warm)")
    endSharedTtsUtterance()
  }

  /// Schedules a 1-sample silent sentinel buffer and resolves [result] when
  /// it plays — at that point all previously-queued audio has drained from
  /// the hardware buffer, giving an exact end-of-playback signal.
  private func waitForPlaybackComplete(result: @escaping FlutterResult) {
    guard
      let player = ttsPlayer,
      let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: ttsSampleRate,
        channels: 1,
        interleaved: false
      ),
      let sentinel = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1)
    else {
      result(nil)
      return
    }
    sentinel.frameLength = 1
    player.scheduleBuffer(sentinel) { [weak self] in
      DispatchQueue.main.async {
        result(nil)
        self?.endSharedTtsUtterance()
      }
    }
  }

  /// Stops the TTS engine after BLE disconnect. The keep-alive is stopped by
  /// the caller, which knows whether a new hold started meanwhile.
  /// Does NOT deactivate AVAudioSession — VAD keeps it alive for reconnect.
  private func teardownAudioEnginesOnly() {
    if ttsOnSharedEngine {
      // The shared engine belongs to the phone mic — drop only our player.
      detachTtsFromSharedEngine()
      return
    }
    ttsPlayer?.stop()
    ttsPlayer?.reset()
    ttsEngine?.stop()
    ttsPlayer = nil
    ttsEngine = nil
    ttsStreamPrepared = false
    ttsScheduledFrames = 0
    NoaLog.debug("[TTS-Bridge] teardownAudio — TTS engine released (session kept active)")
  }

  /// Full teardown including audio-session deactivation.
  /// Only called from `applicationWillTerminate` where blocking is acceptable.
  func teardownAudioForPowerSave() {
    stopBleKeepAlive()
    detachTtsFromSharedEngine()
    PhoneVoiceEngine.shared.shutdown()
    ttsPlayer?.stop()
    ttsPlayer?.reset()
    ttsEngine?.stop()
    ttsPlayer = nil
    ttsEngine = nil
    ttsStreamPrepared = false
    do {
      try AVAudioSession.sharedInstance().setActive(
        false,
        options: .notifyOthersOnDeactivation
      )
      NoaLog.debug("[TTS-Bridge] teardownAudio — engine released, session deactivated")
    } catch {
      NoaLog.debug("[TTS-Bridge] AVAudioSession deactivate failed: \(error)")
    }
  }
}
