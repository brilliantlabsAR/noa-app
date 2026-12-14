import 'package:activity_recognition_flutter/activity_recognition_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/motion/motion_activity_gate.dart';
import 'package:noa/services/motion/motion_mode.dart';

final _t0 = DateTime(2026, 1, 1);

DateTime _at(int ms) => _t0.add(Duration(milliseconds: ms));

void main() {
  group('motionModeForActivityType', () {
    test('maps every activity type', () {
      expect(
        motionModeForActivityType(ActivityType.WALKING),
        MotionMode.walking,
      );
      expect(
        motionModeForActivityType(ActivityType.ON_FOOT),
        MotionMode.walking,
      );
      expect(
        motionModeForActivityType(ActivityType.RUNNING),
        MotionMode.running,
      );
      expect(motionModeForActivityType(ActivityType.STILL), MotionMode.still);
      expect(
        motionModeForActivityType(ActivityType.ON_BICYCLE),
        MotionMode.cycling,
      );
      expect(
        motionModeForActivityType(ActivityType.IN_VEHICLE),
        MotionMode.vehicle,
      );
      expect(
        motionModeForActivityType(ActivityType.UNKNOWN),
        MotionMode.unknown,
      );
    });

    test('TILTING is ignored', () {
      expect(motionModeForActivityType(ActivityType.TILTING), isNull);
    });

    test('every type is handled', () {
      for (final type in ActivityType.values) {
        // Must not throw; TILTING is the only null.
        final mode = motionModeForActivityType(type);
        expect(mode == null, type == ActivityType.TILTING);
      }
    });
  });

  group('MotionActivityGate', () {
    test('Android 5 s cadence: second matching detection switches', () {
      final g = MotionActivityGate();
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.vehicle,
          now: _at(0),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.vehicle,
          now: _at(5000),
        ),
        MotionMode.vehicle,
      );
    });

    test('leaving unknown uses the confident pace', () {
      final g = MotionActivityGate();
      expect(
        g.update(
          current: MotionMode.unknown,
          next: MotionMode.walking,
          now: _at(0),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.unknown,
          next: MotionMode.walking,
          now: _at(5000),
        ),
        MotionMode.walking,
      );
    });

    test('dropping to unknown needs three detections (about 10 s)', () {
      final g = MotionActivityGate();
      expect(
        g.update(
          current: MotionMode.vehicle,
          next: MotionMode.unknown,
          now: _at(0),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.vehicle,
          next: MotionMode.unknown,
          now: _at(5000),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.vehicle,
          next: MotionMode.unknown,
          now: _at(10000),
        ),
        MotionMode.unknown,
      );
    });

    test('iOS burst: two detections within the dwell wait for more time', () {
      final g = MotionActivityGate();
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.walking,
          now: _at(0),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.walking,
          now: _at(300),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.walking,
          now: _at(900),
        ),
        MotionMode.walking,
      );
    });

    test('a different detection restarts the count', () {
      final g = MotionActivityGate();
      g.update(
        current: MotionMode.still,
        next: MotionMode.vehicle,
        now: _at(0),
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.cycling,
          now: _at(5000),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.cycling,
          now: _at(10000),
        ),
        MotionMode.cycling,
      );
    });

    test('a detection matching the current mode clears what was pending', () {
      final g = MotionActivityGate();
      g.update(
        current: MotionMode.still,
        next: MotionMode.vehicle,
        now: _at(0),
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.still,
          now: _at(5000),
        ),
        isNull,
      );
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.vehicle,
          now: _at(10000),
        ),
        isNull,
      );
    });

    test('reset forgets pending hits', () {
      final g = MotionActivityGate();
      g.update(
        current: MotionMode.still,
        next: MotionMode.vehicle,
        now: _at(0),
      );
      g.reset();
      expect(
        g.update(
          current: MotionMode.still,
          next: MotionMode.vehicle,
          now: _at(5000),
        ),
        isNull,
      );
    });
  });
}
