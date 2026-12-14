import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/map_bearing_follower.dart';
import 'package:noa/features/world/utils/map_compass_heading.dart';

void main() {
  const frame = 1 / 60;

  double run(double from, double to, double seconds) {
    var shown = from;
    for (var t = 0.0; t < seconds; t += frame) {
      shown = MapBearingFollower.step(
        shown: shown,
        target: to,
        dtSeconds: frame,
      );
    }
    return shown;
  }

  test('reaches the target smoothly within a second', () {
    final shown = run(0, 40, 1);
    expect(mapCompassShortestDeltaDeg(shown, 40).abs(), lessThan(0.5));
  });

  test('never turns faster than the cap, even for a big jump', () {
    final next = MapBearingFollower.step(
      shown: 0,
      target: 170,
      dtSeconds: frame,
    );
    expect(next, lessThanOrEqualTo(MapBearingFollower.maxDegPerSecond * frame));
    // A half turn takes a few frames, not one leap.
    expect(
      mapCompassShortestDeltaDeg(run(0, 170, 0.1), 170).abs(),
      greaterThan(1),
    );
  });

  test('every frame moves less than the last as it closes in', () {
    var shown = 0.0;
    var lastStep = double.infinity;
    for (var i = 0; i < 60; i++) {
      final next = MapBearingFollower.step(
        shown: shown,
        target: 20,
        dtSeconds: frame,
      );
      final moved = next - shown;
      expect(moved, lessThanOrEqualTo(lastStep + 1e-9));
      lastStep = moved;
      shown = next;
    }
  });

  test('turns the short way across north', () {
    final next = MapBearingFollower.step(
      shown: 350,
      target: 10,
      dtSeconds: frame,
    );
    expect(next > 350 || next < 10, isTrue);
  });

  test('a long frame (app paused) does not leap', () {
    final next = MapBearingFollower.step(shown: 0, target: 90, dtSeconds: 2);
    expect(next, lessThanOrEqualTo(MapBearingFollower.maxDegPerSecond * 0.1));
  });
}
