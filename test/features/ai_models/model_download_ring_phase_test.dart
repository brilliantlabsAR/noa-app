import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_progress.dart';

ModelPrefetchUiState _state({
  int voice = 0,
  int vision = 0,
  bool visionActive = false,
  bool isComplete = false,
}) {
  return ModelPrefetchUiState(
    isComplete: isComplete,
    voiceDetail: PrefetchProgressDetail(aggregatePercent: voice),
    visionDetail: PrefetchProgressDetail(aggregatePercent: vision),
    visionActive: visionActive,
  );
}

void main() {
  group('ModelPrefetchUiState.ringPhase', () {
    test('voice first, even while vision is idle', () {
      expect(_state(voice: 40).ringPhase, ModelDownloadRingPhase.voice);
    });

    test('voice done by percent or by the ready rule', () {
      expect(_state(voice: 100).voiceDone, isTrue);
      expect(_state(voice: 70, isComplete: true).voiceDone, isTrue);
    });

    test('nothing to show once voice is done and vision is not running', () {
      expect(_state(voice: 100).ringPhase, ModelDownloadRingPhase.none);
      expect(
        _state(voice: 100, vision: 30).ringPhase,
        ModelDownloadRingPhase.none,
      );
    });

    test('vision shows only while it downloads and is not finished', () {
      expect(
        _state(voice: 100, vision: 30, visionActive: true).ringPhase,
        ModelDownloadRingPhase.vision,
      );
      expect(
        _state(voice: 100, vision: 100, visionActive: true).ringPhase,
        ModelDownloadRingPhase.none,
      );
    });

    test('voice still wins while both download', () {
      expect(
        _state(voice: 50, vision: 30, visionActive: true).ringPhase,
        ModelDownloadRingPhase.voice,
      );
    });
  });
}
