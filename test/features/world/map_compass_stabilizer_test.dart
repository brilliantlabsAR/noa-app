import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/map_compass_heading.dart';
import 'package:noa/features/world/utils/map_compass_stabilizer.dart';

MapCompassStabilizer _make() {
  return MapCompassStabilizer(
    maxAccuracyDeg: 45,
    alphaMin: 0.08,
    alphaTracking: 0.3,
    alphaMax: 0.5,
    alphaFullDeltaDeg: 60,
    enterDeadbandDeg: 3,
    exitDeadbandDeg: 0.5,
    emitInterval: const Duration(milliseconds: 66),
  );
}

final _t0 = DateTime(2026, 1, 1);

DateTime _at(int ms) => _t0.add(Duration(milliseconds: ms));

void main() {
  group('MapCompassStabilizer', () {
    test('first accepted sample publishes immediately', () {
      final s = _make();
      expect(
        s.update(headingDeg: 90, accuracyDeg: 15, now: _at(0)),
        closeTo(90, 1e-9),
      );
    });

    test('wraps negative Android azimuths into 0..360', () {
      // Android azimuths arrive as -180..180 (west is negative).
      final s = _make();
      expect(
        s.update(headingDeg: -90, accuracyDeg: 10, now: _at(0)),
        closeTo(270, 1e-9),
      );
      expect(
        _make().update(headingDeg: -180, accuracyDeg: 10, now: _at(0)),
        closeTo(180, 1e-9),
      );
    });

    test('drops NaN and inaccurate samples', () {
      final s = _make();
      expect(
        s.update(headingDeg: double.nan, accuracyDeg: 10, now: _at(0)),
        isNull,
      );
      expect(s.update(headingDeg: 10, accuracyDeg: 46, now: _at(0)), isNull);
      expect(s.update(headingDeg: 10, accuracyDeg: -1, now: _at(0)), isNull);
      // Unknown accuracy (Android without status) is accepted.
      expect(
        s.update(headingDeg: 10, accuracyDeg: null, now: _at(0)),
        closeTo(10, 1e-9),
      );
    });

    test('hand jitter under the deadband never moves the camera', () {
      final s = _make();
      s.update(headingDeg: 180, accuracyDeg: 15, now: _at(0));
      final jitter = [182.0, 178.5, 181.0, 179.0, 182.5, 177.5, 180.5];
      var ms = 100;
      for (final h in jitter) {
        expect(
          s.update(headingDeg: h, accuracyDeg: 15, now: _at(ms)),
          isNull,
          reason: 'jitter sample $h emitted',
        );
        ms += 100;
      }
    });

    test('a real turn is followed and settles within the exit band', () {
      final s = _make();
      s.update(headingDeg: 0, accuracyDeg: 15, now: _at(0));
      double? last;
      var settledAtMs = -1;
      for (var i = 1; i <= 40; i++) {
        final out = s.update(
          headingDeg: 90,
          accuracyDeg: 15,
          now: _at(i * 100),
        );
        if (out != null) {
          last = out;
          settledAtMs = i * 100;
        }
      }
      expect(last, isNotNull);
      expect(mapCompassShortestDeltaDeg(last!, 90).abs(), lessThan(0.5));
      // Converges in well under two seconds, then goes quiet.
      expect(settledAtMs, lessThan(2000));
    });

    test('stays quiet once settled on a steady heading', () {
      final s = _make();
      s.update(headingDeg: 0, accuracyDeg: 15, now: _at(0));
      for (var i = 1; i <= 30; i++) {
        s.update(headingDeg: 90, accuracyDeg: 15, now: _at(i * 100));
      }
      for (var i = 31; i <= 40; i++) {
        expect(
          s.update(headingDeg: 90, accuracyDeg: 15, now: _at(i * 100)),
          isNull,
        );
      }
    });

    test('a noisy sensor settles after a turn instead of chasing noise', () {
      final s = _make();
      s.update(headingDeg: 0, accuracyDeg: 15, now: _at(0));
      // Turned to ~90, raw heading jumping ±4° (a ±15° Android sensor).
      const noise = [3.5, -4.0, 2.0, -3.0, 4.0, -2.5, 1.0, -3.5, 3.0, -1.5];
      final emitsAt = <int>[];
      for (var i = 1; i <= 100; i++) {
        final ms = i * 66;
        final out = s.update(
          headingDeg: 90 + noise[i % noise.length],
          accuracyDeg: 15,
          now: _at(ms),
        );
        if (out != null) {
          emitsAt.add(ms);
        }
      }
      // Follows the turn, then goes quiet: nothing in the last 3 seconds.
      expect(emitsAt, isNotEmpty);
      expect(emitsAt.last, lessThan(100 * 66 - 3000));
    });

    test('large deltas use the fast alpha', () {
      final s = _make();
      s.update(headingDeg: 0, accuracyDeg: 15, now: _at(0));
      final out = s.update(headingDeg: 120, accuracyDeg: 15, now: _at(100));
      // alpha clamps to 0.5 → half-way in one sample.
      expect(out, closeTo(60, 1e-6));
    });

    test('tracks across the 0/360 wrap along the shortest arc', () {
      final s = _make();
      s.update(headingDeg: 350, accuracyDeg: 15, now: _at(0));
      final out = s.update(headingDeg: 10, accuracyDeg: 15, now: _at(100));
      expect(out, isNotNull);
      // Moved clockwise past north, not the long way round.
      expect(out! > 350 || out < 10, isTrue);
    });

    test('rate-limits emits while tracking', () {
      final s = _make();
      s.update(headingDeg: 0, accuracyDeg: 15, now: _at(0));
      expect(
        s.update(headingDeg: 90, accuracyDeg: 15, now: _at(100)),
        isNotNull,
      );
      // 20 ms later: inside emitInterval → held even though still tracking.
      expect(s.update(headingDeg: 90, accuracyDeg: 15, now: _at(120)), isNull);
      expect(
        s.update(headingDeg: 90, accuracyDeg: 15, now: _at(200)),
        isNotNull,
      );
    });

    test('reset forgets history so the next sample snaps', () {
      final s = _make();
      s.update(headingDeg: 0, accuracyDeg: 15, now: _at(0));
      s.reset();
      expect(
        s.update(headingDeg: 270, accuracyDeg: 15, now: _at(100)),
        closeTo(270, 1e-9),
      );
    });
  });
}
