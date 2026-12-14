import AVFoundation
import Flutter
import UIKit

// The shared AVAudioSession: category and route set-up, and the
// interruption, route-change and media-services-reset observers.

extension AppDelegate {
  // MARK: - Audio Session

  /// Configures playAndRecord with BT headphone options.
  ///
  /// - Parameter activate: When true, takes audio focus (TTS / interruption resume).
  ///   Cold start must pass false so podcasts on AirPods keep playing.
  /// - Parameter forceSpeaker: When non-nil, overrides headphone-aware default.
  ///   `defaultToSpeaker` is omitted when external headphones are connected.
  func configureBackgroundAudioSession(
    activate: Bool = true,
    forceSpeaker: Bool? = nil
  ) {
    let session = AVAudioSession.sharedInstance()
    do {
      var options: AVAudioSession.CategoryOptions = [
        .allowBluetooth,
        .allowBluetoothA2DP,
        .mixWithOthers,
      ]
      let preferSpeaker = forceSpeaker ?? !Self.hasExternalHeadphones(session)
      if preferSpeaker {
        options.insert(.defaultToSpeaker)
      }
      try session.setCategory(
        .playAndRecord,
        mode: .default,
        options: options
      )
      if activate {
        try session.setActive(true)
        NoaLog.debug(
          "[Audio] Session activated (playAndRecord, speaker=\(preferSpeaker))"
        )
      } else {
        NoaLog.debug(
          "[Audio] Session category configured without activate (speaker=\(preferSpeaker))"
        )
      }
    } catch {
      NoaLog.debug("[Audio] Failed to configure audio session: \(error)")
    }
  }

  private static func hasExternalHeadphones(_ session: AVAudioSession) -> Bool {
    for output in session.currentRoute.outputs {
      switch output.portType {
      case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones, .headsetMic:
        return true
      default:
        continue
      }
    }
    return false
  }

  // MARK: - Audio Interruption Handling  ← NEW

  func registerAudioInterruptionObserver() {
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleAudioInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance()
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleAudioRouteChange(_:)),
      name: AVAudioSession.routeChangeNotification,
      object: AVAudioSession.sharedInstance()
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleMediaServicesReset(_:)),
      name: AVAudioSession.mediaServicesWereResetNotification,
      object: AVAudioSession.sharedInstance()
    )
  }

  @objc private func handleMediaServicesReset(_ notification: Notification) {
    // Every engine is invalid after a reset; rebuild the keep-alive from scratch.
    DispatchQueue.main.async { [weak self] in
      self?.restartBleKeepAliveIfWanted(reason: "media_services_reset", force: true)
    }
  }

  @objc private func handleAudioInterruption(_ notification: Notification) {
    guard let info = notification.userInfo,
          let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }

    switch type {
    case .began:
      // Only skip when TTS is on Halo LC3. Halo linked + speaker/AirPods still
      // pause/resume the phone TTS player normally.
      if haloBleAudioOutputActive {
        NoaLog.debug("[Audio] Interruption began — Halo BLE output, ignore")
        break
      }
      NoaLog.debug("[Audio] Interruption began — pausing TTS")
      ttsPlayer?.pause()

    case .ended:
      restartBleKeepAliveIfWanted(reason: "interruption_ended", force: false)
      if haloBleAudioOutputActive {
        NoaLog.debug(
          "[Audio] Interruption ended — Halo BLE output, skip setActive/TTS resume"
        )
        break
      }
      NoaLog.debug("[Audio] Interruption ended — resuming TTS if needed")
      let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
      if options.contains(.shouldResume) {
        // Phone speaker / AirPods TTS — re-activate only for that path.
        if ttsOnSharedEngine {
          // PhoneVoiceEngine restarts its engine and resumes the player.
          break
        }
        configureBackgroundAudioSession(activate: true)
        if let engine = ttsEngine, !engine.isRunning {
          try? engine.start()
        }
        if ttsEngine?.isRunning == true {
          ttsPlayer?.play()
        }
      }

    @unknown default:
      break
    }
  }

  @objc private func handleAudioRouteChange(_ notification: Notification) {
    guard let info = notification.userInfo,
          let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }

    if reason == .oldDeviceUnavailable {
      // Do not re-apply defaultToSpeaker / setActive — that yankes remaining
      // routes to the built-in speaker and can block AirPods reconnect.
      NoaLog.debug("[Audio] Route changed (device removed) — leaving session as-is")
    }
  }
}
