import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// **Locked model-memory policies** for the NOA voice pipeline.
///
/// These policies are verified against `model_registry_notifier.dart`,
/// `vas_model_load_sequence.dart`, and `qlip_lifecycle_adapter.dart`.
/// Session behaviors ([VoiceSessionMode]-routed code) must NOT change them.
///
/// ## VAD + wake word (iOS + Android, hybrid/full)
/// - Session-resident after load until `VAS.stop(unloadModels: true)`.
/// - Overlay enter/exit is software-only (`_inferSuspended`) — never
///   `stopAndResetModel(vad/ww)` mid-session.
///
/// ## iOS full on-device
/// - Whisper encoder resident when vision is OFF; unload around VLM when ON.
/// - The voice model (Phonon / Pocket TTS) stays resident.
///
/// ## Android full on-device
/// - Every model resident for the session: Whisper, the voice model,
///   Nemotron, VLM, CLIP, EmbeddingGemma. No racing group, no swaps.
///
/// ## Hybrid
/// - VAD + wake word + smart-turn (CPU, soft-fail) + speaker ID + segmentation.
/// - Never Whisper / on-device voice on hybrid.
///
/// ## Rules
/// - Do not invalidate vad/ww/whisper/tts mid-session.
/// - Android: never unload a model to make room for another.
/// - Unload Whisper on iOS only around VLM when vision is enabled.
/// - Never pass `speechOnDevice: true` on hybrid.
abstract final class VoiceModelMemoryPolicy {
  VoiceModelMemoryPolicy._();

  /// Model IDs that must be resident for [mode] during an active session.
  ///
  /// Maps [VoiceSessionMode] onto the existing tier gates so behaviors never
  /// hand-roll model lists.
  static List<ModelId> requiredSessionModelIds(VoiceSessionMode mode) {
    switch (mode) {
      case VoiceSessionMode.hybridListening:
        return vasRequiredSessionModelIds(speechOnDevice: false);
      case VoiceSessionMode.fullOnDevice:
        return vasRequiredSessionModelIds(speechOnDevice: true);
    }
  }

  /// True when [mode] requires the on-device speech models (Whisper + TTS).
  static bool requiresSpeechModels(VoiceSessionMode mode) {
    return mode == VoiceSessionMode.fullOnDevice;
  }

  /// Session models required before the voice pipeline may start (post–LiveKit join).
  static bool sessionModelsReady(
    ModelRegistryState registry,
    VoiceSessionMode mode,
  ) {
    return areVasSessionModelsReadyForTier(
      registry,
      speechOnDevice: requiresSpeechModels(mode),
    );
  }
}
