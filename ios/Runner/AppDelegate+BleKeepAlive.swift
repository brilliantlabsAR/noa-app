import AVFoundation
import Flutter
import UIKit

// Silent local playback that keeps the app running in the background
// while speech plays on Halo over Bluetooth only.

extension AppDelegate {
  /// Near-silent looping PCM so iOS `audio` background mode keeps the process
  /// (and Flutter isolate) running while Halo plays LC3 over BLE only.
  @discardableResult
  func startBleKeepAlive(sampleRate: Double) -> Bool {
    bleKeepAliveWanted = true
    bleKeepAliveSampleRate = sampleRate
    bleKeepAliveGeneration += 1
    if bleKeepAliveActive,
       let engine = bleKeepAliveEngine,
       engine.isRunning,
       let player = bleKeepAlivePlayer {
      if !player.isPlaying { player.play() }
      scheduleBleKeepAliveSilence(sampleRate: sampleRate)
      return true
    }

    teardownBleKeepAliveEngine()
    configureBackgroundAudioSession(activate: true)

    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    engine.attach(player)
    guard let format = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: sampleRate,
      channels: 1,
      interleaved: false
    ) else { return false }

    engine.connect(player, to: engine.mainMixerNode, format: format)
    player.volume = 0.0
    do {
      try engine.start()
    } catch {
      NoaLog.debug("[TTS-Bridge] BLE keep-alive engine start failed: \(error)")
      return false
    }
    player.play()
    bleKeepAliveEngine = engine
    bleKeepAlivePlayer = player
    bleKeepAliveActive = true
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleBleKeepAliveEngineConfigChange(_:)),
      name: .AVAudioEngineConfigurationChange,
      object: engine
    )
    scheduleBleKeepAliveSilence(sampleRate: sampleRate)
    NoaLog.debug("[TTS-Bridge] BLE keep-alive started @ \(Int(sampleRate)) Hz")
    return true
  }

  /// Rebuilds the keep-alive when Dart still holds it but the engine stopped.
  /// [force] rebuilds even a running engine (media-services reset). The
  /// outcome goes to Dart so it shows in release logs.
  func restartBleKeepAliveIfWanted(reason: String, force: Bool) {
    guard bleKeepAliveWanted else { return }
    if !force,
       bleKeepAliveActive,
       bleKeepAliveEngine?.isRunning == true,
       bleKeepAlivePlayer?.isPlaying == true {
      return
    }
    teardownBleKeepAliveEngine()
    let started = startBleKeepAlive(sampleRate: bleKeepAliveSampleRate)
    ttsBridgeChannel?.invokeMethod(
      "bleKeepAliveRestarted",
      arguments: ["reason": reason, "ok": started]
    )
  }

  private func scheduleBleKeepAliveSilence(sampleRate: Double) {
    guard bleKeepAliveActive, let player = bleKeepAlivePlayer else { return }
    guard let format = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: sampleRate,
      channels: 1,
      interleaved: false
    ) else { return }
    // ~250 ms of silence per buffer; re-schedule on completion.
    let frames = AVAudioFrameCount(max(1, Int(sampleRate * 0.25)))
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
    buffer.frameLength = frames
    // Already zero-filled by AVAudioPCMBuffer.
    player.scheduleBuffer(buffer) { [weak self] in
      DispatchQueue.main.async {
        self?.scheduleBleKeepAliveSilence(sampleRate: sampleRate)
      }
    }
  }

  /// Dart released its last hold: stop and do not restart.
  func stopBleKeepAlive() {
    bleKeepAliveWanted = false
    teardownBleKeepAliveEngine()
  }

  private func teardownBleKeepAliveEngine() {
    guard bleKeepAliveActive || bleKeepAliveEngine != nil || bleKeepAlivePlayer != nil else {
      return
    }
    if let engine = bleKeepAliveEngine {
      NotificationCenter.default.removeObserver(
        self,
        name: .AVAudioEngineConfigurationChange,
        object: engine
      )
    }
    bleKeepAliveActive = false
    bleKeepAlivePlayer?.stop()
    bleKeepAlivePlayer?.reset()
    bleKeepAliveEngine?.stop()
    bleKeepAlivePlayer = nil
    bleKeepAliveEngine = nil
    NoaLog.debug("[TTS-Bridge] BLE keep-alive stopped")
  }

  @objc private func handleBleKeepAliveEngineConfigChange(_ notification: Notification) {
    // A route change (AirPods, call audio) stops the engine without telling us.
    DispatchQueue.main.async { [weak self] in
      guard let self = self,
            let engine = notification.object as? AVAudioEngine,
            engine === self.bleKeepAliveEngine else {
        return
      }
      self.restartBleKeepAliveIfWanted(reason: "engine_config_change", force: false)
    }
  }
}
