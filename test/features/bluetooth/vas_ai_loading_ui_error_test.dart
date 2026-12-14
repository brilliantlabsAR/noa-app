import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/bluetooth/widgets/vas_ai_loading_ui.dart';

void main() {
  test('hasError is true when a listed model failed', () {
    final registry = <ModelId, ModelStatus>{
      ModelId.vad: const ModelStatus(phase: ModelPhase.ready),
      ModelId.whisper: const ModelStatus(
        phase: ModelPhase.error,
        errorMessage: 'startModel stalled',
      ),
    };
    expect(
      VasAiLoadingUi.hasError(registry, const [ModelId.vad, ModelId.whisper]),
      isTrue,
    );
    expect(VasAiLoadingUi.hasError(registry, const [ModelId.vad]), isFalse);
  });
}
