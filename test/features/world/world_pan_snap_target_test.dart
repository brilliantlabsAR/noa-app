import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/world_pan_snap_target.dart';

void main() {
  const centre = Offset(200, 400);

  group('WorldPanSnapTarget glide', () {
    test('time constant matches Apple normal deceleration (~0.5 s)', () {
      expect(WorldPanSnapTarget.timeConstantSec, closeTo(0.4995, 0.001));
    });

    test('glide distance is velocity × time constant', () {
      final d = WorldPanSnapTarget.glideDistance(const Offset(1000, 0));
      expect(d.dx, closeTo(499.5, 0.5));
      expect(d.dy, 0);
    });

    test('decay keeps 0.998 per ms', () {
      final v = WorldPanSnapTarget.decay(const Offset(1000, 0), 1);
      expect(v.dx, closeTo(998, 0.001));
    });
  });

  group('WorldPanSnapTarget.landingVelocity', () {
    test('glide from the landing velocity ends exactly on the candidate', () {
      const candidate = Offset(690, 420);
      final v = WorldPanSnapTarget.landingVelocity(
        centre: centre,
        candidate: candidate,
      );
      // Content moves by the glide distance, so the candidate reaches centre.
      final landed = candidate + WorldPanSnapTarget.glideDistance(v);
      expect(landed.dx, closeTo(centre.dx, 0.001));
      expect(landed.dy, closeTo(centre.dy, 0.001));
    });
  });

  group('WorldPanSnapTarget.pick', () {
    test('snaps to the candidate nearest the landing point', () {
      // Finger left at 1000 px/s → content glides ~500 px left, so the point
      // now ~500 px right of centre lands in the middle.
      final index = WorldPanSnapTarget.pick(
        centre: centre,
        fingerVelocity: const Offset(-1000, 0),
        candidates: const [
          Offset(100, 400), // behind the swipe
          Offset(320, 400), // short of the landing point
          Offset(690, 420), // near the landing point
        ],
        snapRadiusPx: 120,
      );
      expect(index, 2);
    });

    test('nothing near the landing point → plain glide', () {
      final index = WorldPanSnapTarget.pick(
        centre: centre,
        fingerVelocity: const Offset(-1000, 0),
        candidates: const [Offset(250, 400), Offset(200, 900)],
        snapRadiusPx: 120,
      );
      expect(index, isNull);
    });

    test('skips a candidate already centred', () {
      final index = WorldPanSnapTarget.pick(
        centre: centre,
        fingerVelocity: const Offset(-400, 0),
        candidates: const [Offset(210, 400), Offset(400, 400)],
        snapRadiusPx: 120,
      );
      expect(index, 1);
    });

    test('slow lift glides but never snaps', () {
      final index = WorldPanSnapTarget.pick(
        centre: centre,
        fingerVelocity: const Offset(-200, 0),
        candidates: const [Offset(300, 400)],
        snapRadiusPx: 120,
      );
      expect(index, isNull);
    });
  });
}
