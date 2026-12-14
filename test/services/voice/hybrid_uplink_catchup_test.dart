import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/hybrid_uplink_catchup.dart';

void main() {
  group('HybridUplinkCatchup.tail', () {
    test('returns empty when there are no samples', () {
      expect(HybridUplinkCatchup.tail(const [], 16000), isEmpty);
    });

    test('returns empty when maxSamples is not positive', () {
      expect(HybridUplinkCatchup.tail(const [0.1, 0.2], 0), isEmpty);
    });

    test('returns a copy when the clip is already within the cap', () {
      const src = [0.1, 0.2, 0.3];
      final out = HybridUplinkCatchup.tail(src, 16000);
      expect(out, src);
      out[0] = 9;
      expect(src[0], 0.1);
    });

    test('keeps only the newest maxSamples', () {
      final src = List<double>.generate(8, (i) => i.toDouble());
      expect(HybridUplinkCatchup.tail(src, 3), [5.0, 6.0, 7.0]);
    });
  });
}
