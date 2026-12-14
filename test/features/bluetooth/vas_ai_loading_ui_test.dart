import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/bluetooth/widgets/vas_ai_loading_ui.dart';

void main() {
  group('VasAiLoadingUi error helpers', () {
    ModelRegistryState registryWith(Map<ModelId, ModelStatus> map) {
      return {
        for (final id in ModelId.values)
          id: map[id] ?? const ModelStatus(phase: ModelPhase.idle),
      };
    }

    test('errorCount and banner message scale', () {
      final registry = registryWith({
        ModelId.vad: const ModelStatus(
          phase: ModelPhase.error,
          errorMessage: 'a',
        ),
        ModelId.tts: const ModelStatus(
          phase: ModelPhase.error,
          errorMessage: 'b',
        ),
      });
      final order = [ModelId.vad, ModelId.tts];
      expect(VasAiLoadingUi.errorCount(registry, order), 2);
      expect(
        VasAiLoadingUi.errorBannerMessage(registry, order),
        contains('2 models failed'),
      );
    });

    test('single error banner points at row retry', () {
      final registry = registryWith({
        ModelId.whisper: const ModelStatus(
          phase: ModelPhase.error,
          errorMessage: 'x',
        ),
      });
      expect(
        VasAiLoadingUi.errorBannerMessage(registry, [ModelId.whisper]),
        contains('tap Retry on that row'),
      );
    });
  });
}
