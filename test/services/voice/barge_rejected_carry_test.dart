import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/barge_rejected_carry.dart';

void main() {
  // Mic stream where sample value == absolute position.
  List<double> span(int from, int to) =>
      List<double>.generate(to - from, (i) => (from + i).toDouble());

  group('BargeRejectedCarry.join', () {
    test(
      'fills the gap between tries from the ring — no repeats, no holes',
      () {
        // Rejected try covered 1000..5000; next capture's 4800-sample prefill
        // is 7200..12000 (mic now at 12000). Gap 5000..7200 comes from ring.
        final carry = span(1000, 5000);
        final recent = span(0, 12000);
        final joined = BargeRejectedCarry.join(
          carry: carry,
          carryEndPos: 5000,
          captureStartPos: 12000 - 4800,
          ageMs: 300,
          recentAudio: recent,
          prefillSamples: 4800,
        );
        // Carry + gap ends exactly where the new capture (prefill) begins.
        expect(joined.first, 1000);
        expect(joined.last, 7199);
        expect(joined.length, 7200 - 1000);
        // Contiguous: every sample exactly once.
        for (var i = 1; i < joined.length; i++) {
          expect(joined[i] - joined[i - 1], 1);
        }
      },
    );

    test('cuts the carry tail the new prefill already holds', () {
      // Next capture starts 200 samples before the carry ended.
      final joined = BargeRejectedCarry.join(
        carry: span(1000, 9000),
        carryEndPos: 9000,
        captureStartPos: 8800,
        ageMs: 50,
        recentAudio: span(0, 13600),
        prefillSamples: 4800,
      );
      expect(joined.first, 1000);
      expect(joined.last, 8799);
    });

    test('drops a carry from too far back (likely echo or a pause)', () {
      final joined = BargeRejectedCarry.join(
        carry: span(1000, 9000),
        carryEndPos: 9000,
        captureStartPos: 9000 + 16001,
        ageMs: 300,
        recentAudio: span(0, 30000),
        prefillSamples: 4800,
      );
      expect(joined, isEmpty);
    });

    test('drops a carry that is too old in wall-clock time', () {
      final joined = BargeRejectedCarry.join(
        carry: span(1000, 9000),
        carryEndPos: 9000,
        captureStartPos: 9500,
        ageMs: 1501,
        recentAudio: span(0, 14300),
        prefillSamples: 4800,
      );
      expect(joined, isEmpty);
    });

    test('drops the carry when the gap already left the ring', () {
      // Ring only holds the last 5000 samples — the gap is not in it.
      final joined = BargeRejectedCarry.join(
        carry: span(1000, 9000),
        carryEndPos: 9000,
        captureStartPos: 12000,
        ageMs: 300,
        recentAudio: span(11800, 16800),
        prefillSamples: 4800,
      );
      expect(joined, isEmpty);
    });
  });
}
