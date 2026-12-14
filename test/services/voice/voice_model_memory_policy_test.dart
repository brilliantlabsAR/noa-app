import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/services/voice/voice_model_memory_policy.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Characterisation of [VoiceModelMemoryPolicy] per [VoiceSessionMode].
///
/// Pins the mode → model-set mapping before the voice pipeline split so a
/// moved branch cannot silently change which models a mode requires.
void main() {
  ModelRegistryState registryWith(Iterable<ModelId> ready) {
    return {
      for (final id in ModelId.values)
        id: ModelStatus(
          phase: ready.contains(id) ? ModelPhase.ready : ModelPhase.idle,
        ),
    };
  }

  group('VoiceModelMemoryPolicy.requiredSessionModelIds', () {
    test('hybridListening is the listening tier — never whisper / tts', () {
      final ids = VoiceModelMemoryPolicy.requiredSessionModelIds(
        VoiceSessionMode.hybridListening,
      );
      expect(ids, vasRequiredSessionModelIds(speechOnDevice: false));
      expect(ids, isNot(contains(ModelId.whisper)));
      expect(ids, isNot(contains(ModelId.tts)));
      expect(ids, containsAll(kVasListeningOnlyModelIds));
    });

    test('fullOnDevice is the speech tier — whisper + tts included', () {
      final ids = VoiceModelMemoryPolicy.requiredSessionModelIds(
        VoiceSessionMode.fullOnDevice,
      );
      expect(ids, vasRequiredSessionModelIds(speechOnDevice: true));
      expect(ids, containsAll(kVasSpeechGateModelIds));
      expect(ids, containsAll(kVasListeningOnlyModelIds));
    });

    test('no mode requires vision models', () {
      for (final mode in VoiceSessionMode.values) {
        final ids = VoiceModelMemoryPolicy.requiredSessionModelIds(mode);
        expect(ids, isNot(contains(ModelId.vlm)), reason: mode.name);
        expect(ids, isNot(contains(ModelId.imageEmbedding)), reason: mode.name);
        expect(ids, isNot(contains(ModelId.textEmbedding)), reason: mode.name);
      }
    });
  });

  group('VoiceModelMemoryPolicy.requiresSpeechModels', () {
    test('only fullOnDevice', () {
      expect(
        VoiceModelMemoryPolicy.requiresSpeechModels(
          VoiceSessionMode.hybridListening,
        ),
        isFalse,
      );
      expect(
        VoiceModelMemoryPolicy.requiresSpeechModels(
          VoiceSessionMode.fullOnDevice,
        ),
        isTrue,
      );
    });
  });

  group('VoiceModelMemoryPolicy.sessionModelsReady', () {
    test('hybridListening waits for the listening tier only', () {
      expect(
        VoiceModelMemoryPolicy.sessionModelsReady(
          registryWith(const []),
          VoiceSessionMode.hybridListening,
        ),
        isFalse,
      );
      expect(
        VoiceModelMemoryPolicy.sessionModelsReady(
          registryWith(vasRequiredSessionModelIds(speechOnDevice: false)),
          VoiceSessionMode.hybridListening,
        ),
        isTrue,
      );
    });

    test('fullOnDevice additionally waits for whisper + tts', () {
      final listeningOnly = vasRequiredSessionModelIds(speechOnDevice: false);
      expect(
        VoiceModelMemoryPolicy.sessionModelsReady(
          registryWith(listeningOnly),
          VoiceSessionMode.fullOnDevice,
        ),
        isFalse,
      );
      expect(
        VoiceModelMemoryPolicy.sessionModelsReady(
          registryWith(vasRequiredSessionModelIds(speechOnDevice: true)),
          VoiceSessionMode.fullOnDevice,
        ),
        isTrue,
      );
    });
  });
}
