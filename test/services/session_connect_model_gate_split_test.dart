import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';

void main() {
  group('ConnectUiSplit', () {
    const voice = [
      ModelId.vad,
      ModelId.wakeWord,
      ModelId.smartTurn,
      ModelId.whisper,
      ModelId.speakerId,
      ModelId.tts,
      ModelId.nemotronDiarization,
    ];
    const vision = [ModelId.vlm, ModelId.imageEmbedding, ModelId.textEmbedding];
    const order = [...voice, ...vision];

    test('7 voice + 3 vision steps split the ring 70 / 30', () {
      final split = ConnectUiSplit.fromFills(order, [
        for (final _ in order) 0.0,
      ]);
      expect(split.voiceShare, closeTo(0.7, 1e-9));
      expect(split.hasVision, isTrue);
      expect(split.overall, 0);
    });

    test('voice done, first vision model half way', () {
      final split = ConnectUiSplit.fromFills(order, [
        for (final _ in voice) 1.0,
        0.5,
        0.0,
        0.0,
      ]);
      expect(split.voiceFill, 1);
      expect(split.visionFill, closeTo(0.5 / 3, 1e-9));
      // Same as averaging all ten steps: 7.5 / 10.
      expect(split.overall, closeTo(0.75, 1e-9));
    });

    test('voice-only order is one full segment', () {
      final split = ConnectUiSplit.fromFills(voice, [
        for (final _ in voice) 0.5,
      ]);
      expect(split.hasVision, isFalse);
      expect(split.visionFill, 1);
      expect(split.overall, closeTo(0.5, 1e-9));
    });

    test('empty order counts as done', () {
      final split = ConnectUiSplit.fromFills(const [], const []);
      expect(split.overall, 1);
    });
  });
}
