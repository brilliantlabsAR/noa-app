import 'package:noa/services/voice/session/listening_voice_session_behavior.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Hybrid pipeline: on-device VAD + wake word, cloud agent STT/TTS.
///
/// Must not thread `speechOnDevice: true` into the model coordinator —
/// hybrid never loads Whisper/TTS in-session.
class HybridVoiceSessionBehavior extends ListeningVoiceSessionBehavior {
  const HybridVoiceSessionBehavior(super.ref);

  @override
  VoiceSessionMode get mode => VoiceSessionMode.hybridListening;

  @override
  bool get usesCloudAgentSpeech => true;

  @override
  bool get requiresTextAgentOutputMode => false;

  @override
  bool unloadsListeningModelsOnStop({required bool switchingMode}) =>
      !switchingMode;
}
