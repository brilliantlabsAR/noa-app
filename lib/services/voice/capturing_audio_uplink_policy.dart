import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Whether capturing-mode mic PCM may be published as LiveKit `user_audio`.
///
/// Full on-device never uplinks matching audio (on-device STT →
/// `user_captured_speech`). Overlay / mute / charging pause are not note-taking.
abstract final class CapturingAudioUplinkPolicy {
  CapturingAudioUplinkPolicy._();

  static bool shouldPublish({
    required VoiceSessionMode mode,
    required SessionPhase sessionPhase,
    required bool overlayActive,
    required bool micMuted,
    required bool chargingPaused,
    bool noteTakingActive = true,
  }) {
    if (mode == VoiceSessionMode.fullOnDevice) {
      return false;
    }
    if (sessionPhase != SessionPhase.capturing) {
      return false;
    }
    if (overlayActive || micMuted || chargingPaused || !noteTakingActive) {
      return false;
    }
    return true;
  }
}
