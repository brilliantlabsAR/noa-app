import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/bluetooth/widgets/vas_ai_loading_ui.dart';

void main() {
  const order = [ModelId.tts];

  test('registryFingerprint ignores downloaded byte ticks', () {
    const at10mb = ModelStatus(
      phase: ModelPhase.loading,
      progress: 0.5,
      activity: ModelActivity.downloading,
      downloadedBytes: 10 * 1024 * 1024,
      totalBytes: 100 * 1024 * 1024,
    );
    const at40mb = ModelStatus(
      phase: ModelPhase.loading,
      progress: 0.5,
      activity: ModelActivity.downloading,
      downloadedBytes: 40 * 1024 * 1024,
      totalBytes: 100 * 1024 * 1024,
    );
    expect(
      VasAiLoadingUi.registryFingerprint({ModelId.tts: at10mb}, order),
      VasAiLoadingUi.registryFingerprint({ModelId.tts: at40mb}, order),
    );
  });

  test('registryFingerprint changes when percent moves', () {
    const at40 = ModelStatus(
      phase: ModelPhase.loading,
      progress: 0.4,
      activity: ModelActivity.downloading,
    );
    const at50 = ModelStatus(
      phase: ModelPhase.loading,
      progress: 0.5,
      activity: ModelActivity.downloading,
    );
    expect(
      VasAiLoadingUi.registryFingerprint({ModelId.tts: at40}, order),
      isNot(VasAiLoadingUi.registryFingerprint({ModelId.tts: at50}, order)),
    );
  });
}
