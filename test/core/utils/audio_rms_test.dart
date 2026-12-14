import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/audio_rms.dart';

void main() {
  group('audioRmsEnergyAc', () {
    test('DC bias alone yields near-zero AC RMS', () {
      final dc = List<double>.filled(320, 0.20);
      expect(audioRmsEnergy(dc), closeTo(0.20, 1e-9));
      expect(audioRmsEnergyAc(dc), closeTo(0.0, 1e-9));
      expect(audioMean(dc), closeTo(0.20, 1e-9));
    });

    test('AC tone still has energy after mean removal', () {
      final samples = <double>[
        for (var i = 0; i < 64; i++) (i.isEven ? 0.3 : -0.3) + 0.2,
      ];
      expect(audioRmsEnergyAc(samples), greaterThan(0.25));
      expect(audioMean(samples), closeTo(0.2, 1e-9));
    });
  });
}
