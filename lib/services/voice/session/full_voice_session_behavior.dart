import 'package:noa/services/voice/session/listening_voice_session_behavior.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Full on-device pipeline: VAD + wake word + Whisper STT + on-device TTS.
///
/// Overlay hooks are inherited unchanged from [ListeningVoiceSessionBehavior]
/// — full mode is **out of overlay test scope** this milestone and must not
/// gain overlay-specific speech requirements. On-device STT/TTS gating stays
/// in the existing `isOnDeviceSpeechSupported()` call sites (encounter /
/// mini-app / genesis), untouched by this behavior.
class FullVoiceSessionBehavior extends ListeningVoiceSessionBehavior {
  const FullVoiceSessionBehavior(super.ref);

  @override
  VoiceSessionMode get mode => VoiceSessionMode.fullOnDevice;

  @override
  bool get usesCloudAgentSpeech => false;

  @override
  bool get requiresTextAgentOutputMode => true;

  @override
  bool unloadsListeningModelsOnStop({required bool switchingMode}) =>
      !switchingMode;
}
