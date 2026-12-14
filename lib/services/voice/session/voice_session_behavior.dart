import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/voice/session/full_voice_session_behavior.dart';
import 'package:noa/services/voice/session/hybrid_voice_session_behavior.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// Per-[VoiceSessionMode] strategy for the NOA voice pipeline.
///
/// Replaces scattered `isSupported()` / `isHybrid` / `isFull` branches in the
/// LiveKit mixins with mode-resolved delegation. Behaviors are **stateless**
/// (everything is read through [ref] / [LiveKitController]) so they can be
/// created per call from [VoiceSessionBehavior.forMode].
///
/// **Locked invariants (do not violate in any behavior):**
/// - Never call `stopAndResetModel` on vad/ww/whisper/tts during a session
///   (see `VoiceModelMemoryPolicy`).
/// - Overlay enter/exit is software + BLE mic only — zero model unloads.
/// - `VoiceInteractionCoordinator` stays a sidecar; behaviors never own
///   overlay preemption.
/// - Never raise the agent-speaking mic gate from a behavior; only the
///   overlay gate is managed around overlays (by LiveKitController).
abstract class VoiceSessionBehavior {
  const VoiceSessionBehavior(this.ref);

  /// Riverpod ref of the owning [LiveKitController].
  final Ref ref;

  VoiceSessionMode get mode;

  /// Whisper + on-device TTS are required in-session (full on-device only).
  bool get requiresSpeechModels => mode == VoiceSessionMode.fullOnDevice;

  /// STT/TTS handled by the cloud agent (hybrid).
  bool get usesCloudAgentSpeech;

  /// Initial `set_output_mode` must be `text` (on-device TTS).
  bool get requiresTextAgentOutputMode;

  /// Whether `_tearDownCaptureSession` unloads VAD/WW when no explicit choice
  /// was made. Identical in every mode today — the point is that the default is
  /// stated per mode instead of inherited from a nullable parameter.
  bool unloadsListeningModelsOnStop({required bool switchingMode});

  /// An overlay (Genesis / Encounter / MiniApp) took over the interaction.
  ///
  /// Called by [LiveKitController] after the shared conversing → capturing
  /// core transition. Must be idempotent.
  Future<void> onOverlayEnter(LiveKitController lk);

  /// All overlays ended — resume the NOA voice pipeline for this mode.
  ///
  /// Called by [LiveKitController] after its debounce + connection guards.
  /// Must be idempotent and safe when a new overlay started concurrently.
  Future<void> onOverlayExit(LiveKitController lk);

  /// Resolves the behavior for [mode].
  static VoiceSessionBehavior forMode(Ref ref, VoiceSessionMode mode) {
    switch (mode) {
      case VoiceSessionMode.hybridListening:
        return HybridVoiceSessionBehavior(ref);
      case VoiceSessionMode.fullOnDevice:
        return FullVoiceSessionBehavior(ref);
    }
  }
}
