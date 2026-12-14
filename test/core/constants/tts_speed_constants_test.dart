import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/tts_speed_constants.dart';

void main() {
  group('TtsSpeedConstants', () {
    test('default is 1.2x inside the 1.0–1.3x range', () {
      expect(TtsSpeedConstants.defaultSpeed, 1.2);
      expect(TtsSpeedConstants.clamp(TtsSpeedConstants.defaultSpeed), 1.2);
    });

    test('clamps to 1.0–1.3x so speech never outruns generation', () {
      expect(TtsSpeedConstants.clamp(0.5), 1.0);
      expect(TtsSpeedConstants.clamp(2.5), 1.3);
    });

    test('slider steps are 0.05x', () {
      expect(
        (TtsSpeedConstants.max - TtsSpeedConstants.min) /
            TtsSpeedConstants.divisions,
        closeTo(0.05, 1e-9),
      );
    });

    test('label shows two decimals', () {
      expect(TtsSpeedConstants.label(1.2), '1.20x');
      expect(TtsSpeedConstants.label(9), '1.30x');
    });
  });
}
