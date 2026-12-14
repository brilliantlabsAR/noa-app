import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/local_peer_slots.dart';

void main() {
  const zoom = 17.0;
  const metersPerDeg = 111320.0;
  // At the equator, zoom 17 with 512 px tiles is ~0.597 m per px.
  final radiusM =
      LocalPeerSlots.radiusPx * 40075016.686 / (512 * math.pow(2, zoom));

  FriendLocation at(String id, {double north = 0, double east = 0}) =>
      FriendLocation(
        userId: id,
        name: id,
        latitude: north / metersPerDeg,
        longitude: east / metersPerDeg,
      );

  final me = at('me');

  List<FriendLocation> place(
    LocalPeerSlots slots,
    List<FriendLocation> peers, {
    double? z = zoom,
  }) => slots.place(
    friends: [me, ...peers],
    selfUserId: 'me',
    viewerLat: null,
    viewerLng: null,
    zoom: z,
  );

  FriendLocation byId(List<FriendLocation> list, String id) =>
      list.firstWhere((f) => f.userId == id);

  double meters(FriendLocation f) =>
      math.sqrt(math.pow(f.latitude, 2) + math.pow(f.longitude, 2)) *
      metersPerDeg;

  double bearing(FriendLocation f) =>
      (math.atan2(f.longitude, f.latitude) * 180 / math.pi + 360) % 360;

  // Each one's own distance from you and its direction for a place.
  double ownRadius(String id) => radiusM * LocalPeerSlots.scatterOf(id).scale;
  double placeDeg(String id, double slotDeg) =>
      (slotDeg + LocalPeerSlots.scatterOf(id).deg + 360) % 360;

  // On screen, tilted 60° facing north: north is shortened to half.
  double screenMeters60(FriendLocation f) {
    final east = f.longitude * metersPerDeg;
    final north = f.latitude * metersPerDeg * 0.5;
    return math.sqrt(east * east + north * north);
  }

  test('nobody near: the same list back, nothing moved', () {
    final slots = LocalPeerSlots();
    final far = at('far', north: radiusM * 3);
    final out = place(slots, [far]);
    expect(byId(out, 'far').latitude, far.latitude);
    expect(slots.realOf(far), same(far));
  });

  test('self never moves', () {
    final slots = LocalPeerSlots();
    final out = place(slots, [at('a', north: 5)]);
    expect(byId(out, 'me'), same(me));
  });

  test('someone near stands on the circle in their own direction', () {
    final slots = LocalPeerSlots();
    final out = place(slots, [at('a', east: 10)]);
    final a = byId(out, 'a');
    expect(meters(a), closeTo(ownRadius('a'), 0.01));
    // East (90°) → nearest place 60°.
    expect(bearing(a), closeTo(placeDeg('a', 60), 0.01));
  });

  test('two on your exact spot get two different places', () {
    final slots = LocalPeerSlots();
    final out = place(slots, [at('a'), at('b')]);
    final a = byId(out, 'a');
    final b = byId(out, 'b');
    expect(meters(a), closeTo(ownRadius('a'), 0.01));
    expect(meters(b), closeTo(ownRadius('b'), 0.01));
    expect(bearing(a), isNot(closeTo(bearing(b), 1)));
  });

  test('seven near: six places, the farthest hides behind "+1"', () {
    final slots = LocalPeerSlots();
    final peers = [
      for (var i = 0; i < 7; i++) at('p$i', north: 1.0 + i, east: 1.0 + i),
    ];
    final out = place(slots, peers);
    final bearings = <int>{};
    for (var i = 0; i < 6; i++) {
      final p = byId(out, 'p$i');
      expect(meters(p), closeTo(ownRadius('p$i'), 0.01));
      bearings.add(bearing(p).round());
    }
    expect(bearings, hasLength(6));
    expect(out.any((f) => f.userId == 'p6'), isFalse);
    expect(slots.hidden, 1);
    expect(slots.slotted, hasLength(6));
    expect(slots.slotted.contains('p6'), isFalse);
    // The list is everyone in the circle, nearest first, real positions.
    final pile = slots.pile!;
    expect(pile.cellId, LocalPeerSlots.pileCellId);
    expect(pile.serverCellIds, isEmpty);
    expect(pile.count, 7);
    expect(pile.knownMembers.map((u) => u.userId), [
      for (var i = 0; i < 7; i++) 'p$i',
    ]);
    expect(slots.near.last, same(peers[6]));
  });

  test('six or fewer near: no "+N", no pile', () {
    final slots = LocalPeerSlots();
    place(slots, [at('a', north: 2), at('b', east: 2)]);
    expect(slots.hidden, 0);
    expect(slots.pile, isNull);
    expect(slots.slotted, {'a', 'b'});
  });

  test('nobody near: nothing slotted, no centre', () {
    final slots = LocalPeerSlots();
    place(slots, [at('far', north: radiusM * 3)]);
    expect(slots.slotted, isEmpty);
    expect(slots.center, isNull);
    expect(slots.pile, isNull);
  });

  FriendLocation toward(String id, double deg, double m) {
    final rad = deg * math.pi / 180;
    return at(id, north: m * math.cos(rad), east: m * math.sin(rad));
  }

  test('jitter up to 90° off its place: the place is kept', () {
    final slots = LocalPeerSlots();
    final first = place(slots, [toward('a', 0, 20), toward('b', 90, 20)]);
    final second = place(slots, [toward('a', 80, 20), toward('b', 90, 20)]);
    expect(
      bearing(byId(second, 'a')),
      closeTo(bearing(byId(first, 'a')), 0.01),
    );
    expect(
      bearing(byId(second, 'b')),
      closeTo(bearing(byId(first, 'b')), 0.01),
    );
  });

  test('closer than 10 m: the place never changes, even on the far side', () {
    final slots = LocalPeerSlots();
    final first = place(slots, [toward('a', 0, 8)]);
    final second = place(slots, [toward('a', 180, 8)]);
    expect(
      bearing(byId(second, 'a')),
      closeTo(bearing(byId(first, 'a')), 0.01),
    );
  });

  test('walked past (10 m+, clearly behind you): moves to that side', () {
    final slots = LocalPeerSlots();
    final first = place(slots, [toward('a', 0, 20)]);
    expect(bearing(byId(first, 'a')), closeTo(placeDeg('a', 0), 0.01));
    final second = place(slots, [toward('a', 180, 20)]);
    expect(bearing(byId(second, 'a')), closeTo(placeDeg('a', 180), 0.01));
    // And stays there while it stays behind.
    final third = place(slots, [toward('a', 170, 20)]);
    expect(bearing(byId(third, 'a')), closeTo(placeDeg('a', 180), 0.01));
  });

  test('just past the edge after joining: still in place (no flicker)', () {
    final slots = LocalPeerSlots();
    place(slots, [at('a', north: radiusM * 0.9)]);
    final out = place(slots, [at('a', north: radiusM * 1.1)]);
    expect(meters(byId(out, 'a')), closeTo(ownRadius('a'), 0.01));
    final gone = place(slots, [at('a', north: radiusM * 1.5)]);
    expect(meters(byId(gone, 'a')), closeTo(radiusM * 1.5, 0.01));
  });

  test('no zoom or no centre: nothing moves', () {
    final slots = LocalPeerSlots();
    final a = at('a', north: 1);
    expect(byId(place(slots, [a], z: null), 'a'), same(a));
    final noSelf = slots.place(
      friends: [a],
      selfUserId: 'me',
      viewerLat: null,
      viewerLng: null,
      zoom: zoom,
    );
    expect(noSelf.single, same(a));
  });

  test('without your own row the circle centres on the viewer', () {
    final slots = LocalPeerSlots();
    final out = slots.place(
      friends: [at('a', north: 1)],
      selfUserId: 'me',
      viewerLat: 0,
      viewerLng: 0,
      zoom: zoom,
    );
    expect(meters(out.single), closeTo(ownRadius('a'), 0.01));
  });

  test('bad coordinates are left alone', () {
    final slots = LocalPeerSlots();
    const bad = FriendLocation(
      userId: 'bad',
      name: 'bad',
      latitude: double.nan,
      longitude: 0,
    );
    final out = place(slots, [bad]);
    expect(byId(out, 'bad'), same(bad));
  });

  test('the real row comes back for a moved one', () {
    final slots = LocalPeerSlots();
    final a = at('a', north: 3);
    final moved = byId(place(slots, [a]), 'a');
    expect(moved.latitude, isNot(a.latitude));
    expect(slots.realOf(moved), same(a));
  });

  test('same list, centre and zoom: the cached answer', () {
    final slots = LocalPeerSlots();
    final friends = [me, at('a', north: 3)];
    final first = slots.place(
      friends: friends,
      selfUserId: 'me',
      viewerLat: null,
      viewerLng: null,
      zoom: zoom,
    );
    final again = slots.place(
      friends: friends,
      selfUserId: 'me',
      viewerLat: 5,
      viewerLng: 5,
      zoom: zoom,
    );
    expect(again, same(first));
  });

  test('clear forgets places and real rows', () {
    final slots = LocalPeerSlots();
    final a = at('a', north: 3);
    final moved = byId(place(slots, [a]), 'a');
    slots.clear();
    expect(slots.realOf(moved), same(moved));
  });

  test('a tapped one is never hidden behind "+N"', () {
    final slots = LocalPeerSlots();
    final peers = [
      for (var i = 0; i < 7; i++) at('p$i', north: 1.0 + i, east: 1.0 + i),
    ];
    // p6 is the farthest: without a keep it is the one hidden.
    final out = slots.place(
      friends: [me, ...peers],
      selfUserId: 'me',
      viewerLat: null,
      viewerLng: null,
      zoom: zoom,
      keepIds: {'p6'},
    );
    expect(out.any((f) => f.userId == 'p6'), isTrue);
    expect(slots.slotted.contains('p6'), isTrue);
    expect(slots.hidden, 1);
  });

  test('tilted map: places ahead and behind sit further out', () {
    final slots = LocalPeerSlots();
    final out = slots.place(
      friends: [me, at('ahead', north: 5), at('side', east: 5)],
      selfUserId: 'me',
      viewerLat: null,
      viewerLng: null,
      zoom: zoom,
      cameraBearingDeg: 0,
      pitchDeg: 60,
    );
    // Facing north at 60°: on screen both sit at their own radius, so the
    // one ahead is much further out on the ground.
    final ahead = byId(out, 'ahead');
    final side = byId(out, 'side');
    expect(screenMeters60(ahead), closeTo(ownRadius('ahead'), 0.05));
    expect(screenMeters60(side), closeTo(ownRadius('side'), 0.05));
    expect(meters(ahead), greaterThan(ownRadius('ahead') * 1.5));
    expect(meters(side), greaterThan(ownRadius('side')));
  });

  test('scatter: fixed per id, within its bounds, not all the same', () {
    final ids = [for (var i = 0; i < 50; i++) 'user-$i'];
    final all = [for (final id in ids) LocalPeerSlots.scatterOf(id)];
    for (final s in all) {
      expect(s.deg.abs(), lessThanOrEqualTo(12));
      expect(s.scale, inInclusiveRange(0.92, 1.15));
    }
    expect(LocalPeerSlots.scatterOf('user-3'), all[3]);
    expect(all.map((s) => s.deg.round()).toSet().length, greaterThan(10));
    expect(
      LocalPeerSlots.outerRadiusPx,
      greaterThanOrEqualTo(
        LocalPeerSlots.radiusPx * all.map((s) => s.scale).reduce(math.max),
      ),
    );
  });

  test('tilted map: someone ahead counts as near sooner', () {
    final slots = LocalPeerSlots();
    // 1.5 radii ahead: off the circle when flat, inside it when tilted.
    final flat = place(slots, [at('a', north: radiusM * 1.5)]);
    expect(meters(byId(flat, 'a')), closeTo(radiusM * 1.5, 0.05));
    final tilted = LocalPeerSlots().place(
      friends: [
        me,
        at('a', north: radiusM * 1.5),
      ],
      selfUserId: 'me',
      viewerLat: null,
      viewerLng: null,
      zoom: zoom,
      cameraBearingDeg: 0,
      pitchDeg: 60,
    );
    expect(screenMeters60(byId(tilted, 'a')), closeTo(ownRadius('a'), 0.05));
  });
}
