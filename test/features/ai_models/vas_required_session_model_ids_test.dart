import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';

/// Characterisation of the VAS tier → model-id mapping.
void main() {
  group('vasRequiredSessionModelIds', () {
    test('listening tier == listening gate set', () {
      expect(
        vasRequiredSessionModelIds(speechOnDevice: false),
        kVasListeningGateModelIds,
      );
    });

    test('speech tier == listening gate ∪ speech gate', () {
      final ids = vasRequiredSessionModelIds(speechOnDevice: true);
      expect(ids.toSet(), kVasPhase2GateModelIds.toSet());
      expect(ids.toSet(), containsAll(kVasListeningGateModelIds));
      expect(ids, containsAll(kVasSpeechGateModelIds));
    });

    test('speech tier is a strict superset of the listening tier', () {
      final listening = vasRequiredSessionModelIds(speechOnDevice: false);
      final speech = vasRequiredSessionModelIds(speechOnDevice: true);
      expect(speech.toSet(), containsAll(listening));
      expect(speech.length, greaterThan(listening.length));
    });

    test('neither tier includes vision / embedding models', () {
      for (final speechOnDevice in const [false, true]) {
        final ids = vasRequiredSessionModelIds(speechOnDevice: speechOnDevice);
        expect(ids, isNot(contains(ModelId.vlm)));
        expect(ids, isNot(contains(ModelId.imageEmbedding)));
        expect(ids, isNot(contains(ModelId.textEmbedding)));
      }
    });
  });
}
