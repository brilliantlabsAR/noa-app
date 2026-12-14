import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/hybrid_barge_uplink_seed.dart';

void main() {
  group('HybridBargeUplinkSeed', () {
    test('injects full WW→confirm window (not a short post-stop tail)', () {
      final buf = List<double>.generate(20000, (i) => i.toDouble());
      final result = HybridBargeUplinkSeed.selectWithSource(
        interruptionBuffer: buf,
        wwSpeechOffset: 1000,
        postStopOffset: 16000,
        recentAudio: const [],
      );
      expect(result.source, 'interrupt_ww');
      // Full window from WW offset — includes audio before TTS hard-stop.
      expect(result.samples.length, 19000);
      expect(result.samples.first, 1000);
      expect(result.samples.last, 19999);
    });

    test('uses full interrupt buffer when WW offset is null', () {
      final buf = List<double>.generate(5000, (i) => i.toDouble());
      final result = HybridBargeUplinkSeed.selectWithSource(
        interruptionBuffer: buf,
        wwSpeechOffset: null,
        postStopOffset: null,
        recentAudio: const [],
      );
      expect(result.source, 'interrupt_ww');
      expect(result.samples.length, 5000);
      expect(result.samples.first, 0);
    });

    test('uses recent prefill when interrupt buffer empty', () {
      final recent = List<double>.generate(20000, (i) => i.toDouble());
      final result = HybridBargeUplinkSeed.selectWithSource(
        interruptionBuffer: const [],
        wwSpeechOffset: null,
        postStopOffset: null,
        recentAudio: recent,
        recentPrefillSamples: 16000,
      );
      expect(result.source, 'recent');
      expect(result.samples.length, 16000);
      expect(result.samples.first, 4000);
    });
  });
}
