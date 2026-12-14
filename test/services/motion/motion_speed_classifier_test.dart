import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/motion/motion_mode.dart';
import 'package:noa/services/motion/motion_speed_classifier.dart';

void main() {
  final t0 = DateTime(2026, 1, 1, 12);

  group('MotionSpeedClassifier.classify', () {
    test('maps speed bands', () {
      expect(MotionSpeedClassifier.classify(0.0), MotionMode.still);
      expect(MotionSpeedClassifier.classify(1.4), MotionMode.walking);
      expect(MotionSpeedClassifier.classify(5.0), MotionMode.cycling);
      expect(MotionSpeedClassifier.classify(16.6), MotionMode.vehicle);
    });
  });

  group('MotionSpeedClassifier.update (activity stream not attached)', () {
    test('still → vehicle after sustained speed', () {
      final c = MotionSpeedClassifier();
      expect(
        c.update(current: MotionMode.still, speedMps: 16.6, now: t0),
        isNull,
      );
      expect(
        c.update(
          current: MotionMode.still,
          speedMps: 17.0,
          now: t0.add(const Duration(seconds: 1)),
        ),
        MotionMode.vehicle,
      );
    });

    test('vehicle → still after sustained slow speed', () {
      final c = MotionSpeedClassifier();
      expect(
        c.update(current: MotionMode.vehicle, speedMps: 0.1, now: t0),
        isNull,
      );
      expect(
        c.update(
          current: MotionMode.vehicle,
          speedMps: 0.0,
          now: t0.add(const Duration(seconds: 1)),
        ),
        MotionMode.still,
      );
    });

    test('a single spike does not flip the mode', () {
      final c = MotionSpeedClassifier();
      expect(
        c.update(current: MotionMode.still, speedMps: 20.0, now: t0),
        isNull,
      );
      // Back to still — pending vehicle evidence is discarded.
      expect(
        c.update(
          current: MotionMode.still,
          speedMps: 0.0,
          now: t0.add(const Duration(seconds: 1)),
        ),
        isNull,
      );
      // A fresh spike must start dwell over again.
      expect(
        c.update(
          current: MotionMode.still,
          speedMps: 20.0,
          now: t0.add(const Duration(seconds: 2)),
        ),
        isNull,
      );
    });

    test('hits without dwell do not publish', () {
      final c = MotionSpeedClassifier();
      expect(
        c.update(current: MotionMode.still, speedMps: 16.6, now: t0),
        isNull,
      );
      expect(
        c.update(
          current: MotionMode.still,
          speedMps: 16.6,
          now: t0.add(const Duration(milliseconds: 100)),
        ),
        isNull,
      );
    });

    test('negative speed is ignored', () {
      final c = MotionSpeedClassifier();
      expect(
        c.update(current: MotionMode.still, speedMps: -1, now: t0),
        isNull,
      );
    });
  });
}
