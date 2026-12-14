import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Characterisation of [SessionConnectModelGate.isVoicePipelineReady] per
/// [VoiceSessionMode].
///
/// The positive fullOnDevice path resolves the vision tier through
/// `UserPrefs` (MMKV), which has no host-side test seam; every case here stops
/// before that lookup. Negative fullOnDevice cases short-circuit on the
/// speech-model gate and are pinned.
void main() {
  ModelRegistryState registryWith(Iterable<ModelId> ready) {
    return {
      for (final id in ModelId.values)
        id: ModelStatus(
          phase: ready.contains(id) ? ModelPhase.ready : ModelPhase.idle,
        ),
    };
  }

  group('SessionConnectModelGate.isVoicePipelineReady', () {
    test('hybridListening is not ready with an empty registry', () {
      expect(
        SessionConnectModelGate.isVoicePipelineReady(
          registryWith(const []),
          VoiceSessionMode.hybridListening,
        ),
        isFalse,
      );
    });

    test('hybridListening is ready once the listening gate is Ready', () {
      // The connect order for hybrid is the full listening gate set, so all of
      // it must be Ready — including speaker segmentation.
      expect(
        SessionConnectModelGate.isVoicePipelineReady(
          registryWith(kVasListeningGateModelIds),
          VoiceSessionMode.hybridListening,
        ),
        isTrue,
      );
    });

    test('hybridListening ignores includeVision', () {
      final ready = registryWith(kVasListeningGateModelIds);
      expect(
        SessionConnectModelGate.isVoicePipelineReady(
          ready,
          VoiceSessionMode.hybridListening,
          includeVision: true,
        ),
        isTrue,
      );
      expect(
        SessionConnectModelGate.isVoicePipelineReady(
          ready,
          VoiceSessionMode.hybridListening,
          includeVision: false,
        ),
        isTrue,
      );
      expect(
        SessionConnectModelGate.connectUiModelOrder(
          VoiceSessionMode.hybridListening,
          includeVision: true,
        ),
        SessionConnectModelGate.connectUiModelOrder(
          VoiceSessionMode.hybridListening,
          includeVision: false,
        ),
      );
    });

    test('hybridListening never asks for whisper / tts / vision', () {
      final order = SessionConnectModelGate.connectUiModelOrder(
        VoiceSessionMode.hybridListening,
      );
      expect(order, isNot(contains(ModelId.whisper)));
      expect(order, isNot(contains(ModelId.tts)));
      expect(order, isNot(contains(ModelId.vlm)));
      expect(order, isNot(contains(ModelId.imageEmbedding)));
      expect(order, isNot(contains(ModelId.textEmbedding)));
    });

    test('fullOnDevice is not ready with an empty registry', () {
      expect(
        SessionConnectModelGate.isVoicePipelineReady(
          registryWith(const []),
          VoiceSessionMode.fullOnDevice,
          includeVision: false,
        ),
        isFalse,
      );
    });

    test('fullOnDevice is not ready on the listening tier alone', () {
      expect(
        SessionConnectModelGate.isVoicePipelineReady(
          registryWith(vasRequiredSessionModelIds(speechOnDevice: false)),
          VoiceSessionMode.fullOnDevice,
          includeVision: false,
        ),
        isFalse,
      );
    });
  });
}
