import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/services/voice/duck_controller.dart';

void main() {
  test('DuckController commits after sustained VAD speech', () async {
    var committed = false;
    var restored = false;
    final duck = DuckController(
      frameDuration: const Duration(milliseconds: 32),
    );
    duck.onCommit = () {
      committed = true;
    };
    duck.onRestore = () {
      restored = true;
    };

    duck.arm();
    final framesNeeded = (PipelineConfig.continuationMinSpeechMs / 32)
        .ceil()
        .clamp(1, 1000);
    for (var i = 0; i < framesNeeded; i++) {
      duck.onVadProbability(PipelineConfig.interruptionVadThreshold);
    }
    expect(committed, isTrue);
    expect(restored, isFalse);
  });

  test('DuckController restores when window elapses without speech', () async {
    var committed = false;
    var restored = false;
    final duck = DuckController(
      frameDuration: const Duration(milliseconds: 32),
    );
    duck.onCommit = () {
      committed = true;
    };
    duck.onRestore = () {
      restored = true;
    };

    duck.arm();
    await Future<void>.delayed(
      const Duration(milliseconds: PipelineConfig.continuationWindowMs + 50),
    );
    expect(committed, isFalse);
    expect(restored, isTrue);
  });
}
