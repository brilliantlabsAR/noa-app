import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';

final _log = Logger('IosAudioSession');

/// iOS AVAudioSession helpers for glassless (phone mic) mode only.
///
/// Halo uses BLE/LC3 audio — do not reconfigure the session for WebRTC
/// playout; LiveKit manages that on iOS.
abstract final class IosAudioSession {
  static Future<void> configureForPhoneCapture() async {
    if (!Platform.isIOS) {
      return;
    }
    try {
      // Phone capture is an active voice path — hold until release.
      await LiveKitNativeAudioSession.acquireVoiceSession(
        reason: 'phone_capture',
      );
      final session = await AudioSession.instance;
      // voiceChat mode engages Apple's platform AEC so speaker TTS
      // does not bleed into the phone mic. Glassless intentionally prefers
      // built-in speaker for AEC unless headphones are already routed
      // (acquireVoiceSession already gated defaultToSpeaker).
      await session.configure(noaPhoneCaptureAudioSessionConfiguration());
      await session.setActive(true);
      _log.info('[AudioSession] playAndRecord + voiceChat — phone capture');
    } catch (e) {
      _log.warning('[AudioSession] phone capture configure failed: $e');
    }
  }

  /// Drops phone-mic capture when leaving glassless / Phone mode.
  ///
  /// Releases the voice hold so idle AirPods/podcasts can reclaim when no
  /// LiveKit room is held. Never switch to `playback` + `spokenAudio`.
  static Future<void> releasePhoneCapture() async {
    if (!Platform.isIOS) {
      return;
    }
    try {
      await LiveKitNativeAudioSession.releaseVoiceSession(
        reason: 'phone_capture_released',
      );
      _log.info('[AudioSession] phone mic released — voice hold decremented');
    } catch (e) {
      _log.warning('[AudioSession] release phone capture failed: $e');
    }
  }
}
