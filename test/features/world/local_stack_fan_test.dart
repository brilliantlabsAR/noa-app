import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/local_peer_slots.dart';
import 'package:noa/features/world/utils/local_stack_fan.dart';

void main() {
  const zoom = 17.0;
  const metersPerDeg = 111320.0;

  FriendLocation at(String id, {double north = 0, double east = 0}) =>
      FriendLocation(
        userId: id,
        name: id,
        latitude: north / metersPerDeg,
        longitude: east / metersPerDeg,
      );

  test('two on one spot stand side by side, evenly', () {
    final o = LocalStackFan.offsets(
      friends: [at('a', north: 200), at('b', north: 200)],
      zoom: zoom,
    );
    expect(o['a'], -LocalStackFan.stepPx / 2);
    expect(o['b'], LocalStackFan.stepPx / 2);
  });

  test('far apart: nobody moves', () {
    final o = LocalStackFan.offsets(
      friends: [at('a', north: 200), at('b', north: 400)],
      zoom: zoom,
    );
    expect(o, isEmpty);
  });

  test('you and those in a place round you are left alone', () {
    final o = LocalStackFan.offsets(
      friends: [at('me'), at('slot'), at('x', north: 300)],
      zoom: zoom,
      skipIds: {'me', 'slot'},
    );
    expect(o, isEmpty);
  });

  test('a big pile fans four; the rest stay behind them', () {
    final o = LocalStackFan.offsets(
      friends: [for (var i = 0; i < 6; i++) at('p$i', north: 300)],
      zoom: zoom,
    );
    // Four lined up; the other two stay at the pile's centre (offset 0).
    final moved = o.values.where((v) => v != 0).toSet();
    expect(moved, hasLength(LocalStackFan.maxFanned));
    expect(o.values.where((v) => v == 0), hasLength(2));
  });

  test('same pile, same order every time', () {
    final a = LocalStackFan.offsets(
      friends: [at('z', north: 300), at('a', north: 300)],
      zoom: zoom,
    );
    final b = LocalStackFan.offsets(
      friends: [at('a', north: 300), at('z', north: 300)],
      zoom: zoom,
    );
    expect(a, b);
  });

  test('no zoom: nothing', () {
    expect(
      LocalStackFan.offsets(friends: [at('a'), at('b')], zoom: null),
      isEmpty,
    );
  });

  // At the equator, zoom 17 with 512 px tiles: metres per screen px.
  const metersPerPx = 40075016.686 / (512 * 131072);

  double drawnX(FriendLocation f, Map<String, double> o) =>
      f.longitude * metersPerDeg / metersPerPx + (o[f.userId] ?? 0);

  test('near, not on the same spot: keep their order, a full step apart', () {
    // b stands 40 px left of a (inside the pile distance).
    final a = at('a', north: 300);
    final b = at('b', north: 300, east: -40 * metersPerPx);
    final o = LocalStackFan.offsets(friends: [a, b], zoom: zoom);
    expect(drawnX(b, o), lessThan(drawnX(a, o)));
    expect(drawnX(a, o) - drawnX(b, o), closeTo(LocalStackFan.stepPx, 0.01));
  });

  test('a chain A–B–C is one pile, evenly spaced', () {
    final people = [
      for (var i = 0; i < 3; i++)
        at('p$i', north: 300, east: i * 40 * metersPerPx),
    ];
    final o = LocalStackFan.offsets(friends: people, zoom: zoom);
    expect(o, hasLength(3));
    final xs = [for (final p in people) drawnX(p, o)];
    expect(xs[1] - xs[0], closeTo(LocalStackFan.stepPx, 0.01));
    expect(xs[2] - xs[1], closeTo(LocalStackFan.stepPx, 0.01));
  });

  test('turning the map round flips who is on the left', () {
    final a = at('a', north: 300);
    final b = at('b', north: 300, east: 20 * metersPerPx);
    final north = LocalStackFan.offsets(friends: [a, b], zoom: zoom);
    final south = LocalStackFan.offsets(
      friends: [a, b],
      zoom: zoom,
      cameraBearingDeg: 180,
    );
    // Facing north, a (west) is on the left: pushed left.
    expect(north['a']!, lessThan(0));
    // Facing south, a is on the right: pushed right.
    expect(south['a']!, greaterThan(0));
  });

  group('those in a place round you', () {
    // Screen px between two drawn sprites (north-up, no tilt).
    double gap(FriendLocation a, FriendLocation b, Map<String, double> o) {
      final metersPerPx = 40075016.686 / (512 * math.pow(2.0, zoom)) * 1.0;
      final dx =
          (a.longitude - b.longitude) * metersPerDeg / metersPerPx +
          (o[a.userId] ?? 0) -
          (o[b.userId] ?? 0);
      final dy = (a.latitude - b.latitude) * metersPerDeg / metersPerPx;
      return math.sqrt(dx * dx + dy * dy);
    }

    test('never move; one just outside the circle steps aside', () {
      final metersPerPx = 40075016.686 / (512 * math.pow(2.0, zoom));
      for (var px = 131.0; px <= 170; px += 3) {
        final slots = LocalPeerSlots();
        final painted = slots.place(
          friends: [
            at('me'),
            at('in-place', north: -20),
            at('outside', north: -px * metersPerPx),
          ],
          selfUserId: 'me',
          viewerLat: 0,
          viewerLng: 0,
          zoom: zoom,
        );
        expect(slots.slotted, {'in-place'});
        final o = LocalStackFan.offsets(
          friends: painted,
          zoom: zoom,
          skipIds: {'me'},
          fixedIds: slots.slotted,
        );
        expect(o.containsKey('in-place'), isFalse);
        final placed = painted.firstWhere((f) => f.userId == 'in-place');
        final outside = painted.firstWhere((f) => f.userId == 'outside');
        expect(
          gap(placed, outside, o),
          greaterThanOrEqualTo(LocalStackFan.overlapPx),
          reason: '${px.toStringAsFixed(0)} px out',
        );
      }
    });

    test('a pile beside a place moves as one, still evenly', () {
      final o = LocalStackFan.offsets(
        friends: [
          at('place', north: 200),
          at('a', north: 200, east: 5),
          at('b', north: 200, east: 5),
        ],
        zoom: zoom,
        fixedIds: {'place'},
      );
      expect(o.containsKey('place'), isFalse);
      expect(o['b']! - o['a']!, closeTo(LocalStackFan.stepPx, 0.001));
      // Both clear of the place, on its right (where they stand).
      expect(o['a']!, greaterThan(0));
    });

    test('nobody near a place: same as before', () {
      final withPlace = LocalStackFan.offsets(
        friends: [
          at('place', north: -200),
          at('a', north: 200),
          at('b', north: 200),
        ],
        zoom: zoom,
        fixedIds: {'place'},
      );
      final without = LocalStackFan.offsets(
        friends: [at('a', north: 200), at('b', north: 200)],
        zoom: zoom,
      );
      expect(withPlace, without);
    });
  });
}
