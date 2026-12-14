import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/utils/map_crowd_blocks.dart';
import 'package:noa/features/world/utils/map_crowd_layout.dart';
import 'package:noa/models/friend_search_user.dart';

const _zoom = 3.5;

double _worldPx(double zoom) => 512.0 * math.pow(2.0, zoom);

double _x(double lng, double w) => (lng + 180) / 360 * w;

double _y(double lat, double w) {
  final rad = lat.clamp(-85.05, 85.05) * math.pi / 180;
  final merc = math.log(math.tan(math.pi / 4 + rad / 2));
  return (1 - merc / math.pi) / 2 * w;
}

FriendSearchUser _u(
  String id, {
  double? lat,
  double? lng,
  bool friend = false,
  bool post = false,
}) => FriendSearchUser(
  userId: id,
  username: id,
  latitude: lat,
  longitude: lng,
  requestStatus: friend ? 'accepted' : 'none',
  hasLivePost: post,
);

MapPresenceCluster _pile(
  String cellId,
  double lat,
  double lng,
  List<FriendSearchUser> reps, {
  int? count,
}) => MapPresenceCluster(
  cellId: cellId,
  count: count ?? reps.length,
  latitude: lat,
  longitude: lng,
  representatives: reps,
);

List<FriendSearchUser> _many(String prefix, int n, double lat, double lng) => [
  for (var i = 0; i < n; i++) _u('$prefix$i', lat: lat, lng: lng),
];

/// West of 0° is country 1, east of it country 2: all land.
int _halves(double lat, double lng) => lng < 0 ? 1 : 2;

/// No two faces (feet at their drawn spot, a [MapCrowdFace.sizePx] square
/// drawn up from the feet) come closer than the gap.
void _expectNoOverlap(MapCrowdPlacement p) {
  final w = _worldPx(p.layoutZoom);
  const gap = MapCrowdLayout.gapPx - 1e-6;
  final feet = [
    for (final f in p.faces)
      (_x(f.spotLongitude, w), _y(f.spotLatitude, w), f.sizePx),
  ];
  for (var i = 0; i < feet.length; i++) {
    for (var j = i + 1; j < feet.length; j++) {
      final (ax, ay, as_) = feet[i];
      final (bx, by, bs) = feet[j];
      var dx = (ax - bx).abs();
      dx = math.min(dx, w - dx);
      final apart =
          dx >= (as_ + bs) / 2 + gap ||
          ay - as_ >= by + gap ||
          by - bs >= ay + gap;
      expect(
        apart,
        isTrue,
        reason: '${p.faces[i].user.userId} / ${p.faces[j].user.userId}',
      );
    }
  }
}

/// Every face's feet stand on its person's country (anywhere in it).
void _expectInBlocks(MapCrowdPlacement p, CountryAt countryAt) {
  for (final f in p.faces) {
    expect(
      countryAt(f.spotLatitude, f.spotLongitude),
      countryAt(f.latitude, f.longitude),
      reason: f.user.userId,
    );
  }
}

MapCrowdPlacement _place(
  List<MapPresenceCluster> clusters, {
  double zoom = _zoom,
  CountryAt? countryAt = _halves,
  MapCrowdPlacement? previous,
  List<({String id, double lat, double lng, double size})> pinned = const [],
}) => MapCrowdLayout.place(
  clusters: clusters,
  zoom: zoom,
  selfUserId: 'me',
  countryAt: countryAt,
  previous: previous,
  pinned: pinned,
);

void main() {
  test('people far apart each get a big face in their own block', () {
    final p = _place([
      _pile('c', 40, -100, [
        _u('a', lat: 41, lng: -101),
        _u('b', lat: 45, lng: -90),
        _u('c', lat: 30, lng: -80),
      ]),
    ]);
    expect(p.faces, hasLength(3));
    for (final f in p.faces) {
      expect(f.sizePx, MapClusterConstants.crowdBlockFacePx.first);
    }
    expect(p.blocks, hasLength(3));
    expect(p.blocks.values.where((b) => b.marker != null), isEmpty);
    _expectInBlocks(p, _halves);
  });

  test('a busier block draws smaller faces than a quiet one', () {
    final p = _place([
      _pile('busy', 42, -102, _many('b', 20, 42, -102)),
      _pile('quiet', 32, -82, _many('q', 1, 32, -82)),
    ]);
    expect(p.faceOf('b0')!.sizePx, lessThan(p.faceOf('q0')!.sizePx));
    expect(p.faces.length, greaterThanOrEqualTo(18));
    _expectNoOverlap(p);
    _expectInBlocks(p, _halves);
  });

  test('a country full even at the smallest size shows "+N"', () {
    // Country 1: a 1° square, the sea all round.
    int small(double lat, double lng) =>
        lat >= 42 && lat < 43 && lng >= -103 && lng < -102 ? 1 : 0;
    final p = _place([
      _pile('c', 42.5, -102.5, _many('a', 40, 42.5, -102.5)),
    ], countryAt: small);
    final block = p.blocks.values.single;
    expect(block.sizePx, MapClusterConstants.crowdBlockFacePx.last);
    expect(block.faces.length + block.waiting.length, 40);
    expect(block.waiting, isNotEmpty);
    expect(block.marker, isNotNull);
    expect(block.more, block.waiting.length);
    final pile = p.piles.single;
    expect(MapCrowdPlacement.isBlockPile(pile.cellId), isTrue);
    expect(pile.count, 40);
    _expectNoOverlap(p);
    _expectInBlocks(p, small);
  });

  test('a crowd with room on its country shows everyone, no "+N"', () {
    final p = _place([_pile('c', 42, -102, _many('a', 40, 42, -102))]);
    expect(p.faces, hasLength(40));
    expect(p.blocks.values.single.marker, isNull);
    _expectNoOverlap(p);
    _expectInBlocks(p, _halves);
  });

  test('two tiny countries side by side never overlap', () {
    // Countries 1 and 2: 0.25° squares 1° apart, the sea all round.
    int tiny(double lat, double lng) {
      if (lat >= 26 && lat < 26.25 && lng >= 50.5 && lng < 50.75) {
        return 1;
      }
      if (lat >= 25.25 && lat < 25.5 && lng >= 51.5 && lng < 51.75) {
        return 2;
      }
      return 0;
    }

    final p = _place(
      [
        _pile('bh', 26.1, 50.6, _many('b', 5, 26.1, 50.6)),
        _pile('qa', 25.3, 51.6, _many('q', 5, 25.3, 51.6)),
      ],
      zoom: 3,
      countryAt: tiny,
    );
    expect(p.faces.where((f) => f.user.userId.startsWith('b')), isNotEmpty);
    expect(p.faces.where((f) => f.user.userId.startsWith('q')), isNotEmpty);
    _expectNoOverlap(p);
    for (final b in p.blocks.values) {
      expect(b.marker, isNotNull, reason: b.id);
    }
  });

  test('a slice of a country in a square still fills the rest of it', () {
    // Country 1 reaches 1° into the square north of 50° (Lille), the rest
    // of it lies south.
    int france(double lat, double lng) =>
        lat >= 43 && lat < 51 && lng >= -1 && lng < 7 ? 1 : 0;
    final p = _place(
      [_pile('lille', 50.6, 3.0, _many('l', 10, 50.6, 3.0))],
      zoom: 3,
      countryAt: france,
    );
    expect(p.faces, hasLength(10));
    expect(p.blocks.values.single.marker, isNull);
    _expectInBlocks(p, france);
    _expectNoOverlap(p);
  });

  test('a block the server only counted still shows its "+N"', () {
    final p = _place([_pile('c', 42, -102, const [], count: 7)]);
    final block = p.blocks.values.single;
    expect(block.faces, isEmpty);
    expect(block.more, 7);
    expect(block.marker, isNotNull);
    expect(p.piles.single.count, 7);
  });

  test('a tiny country beside a big crowd is never left empty', () {
    // Country 2: one 0.25° square inside country 1's land; country 1 has
    // a big crowd right there that could cover it.
    int map(double lat, double lng) {
      if (lat >= 46.5 && lat < 46.75 && lng >= 7.5 && lng < 7.75) {
        return 2;
      }
      return lat >= 40 && lat < 50 && lng >= 0 && lng < 12 ? 1 : 0;
    }

    final p = _place(
      [
        _pile('big', 46.6, 7.9, _many('b', 30, 46.6, 7.9)),
        _pile('tiny', 46.6, 7.6, _many('t', 3, 46.6, 7.6)),
      ],
      zoom: 3,
      countryAt: map,
    );
    final tinyFaces = p.faces.where((f) => f.user.userId.startsWith('t'));
    expect(tinyFaces, hasLength(1));
    // On its own point, or a step of about one face when that is taken.
    final t = tinyFaces.single;
    expect(
      math.sqrt(t.offsetX * t.offsetX + t.offsetY * t.offsetY),
      lessThan(60),
    );
    final tinyBlock = p.blocks.values.firstWhere((b) => b.id.startsWith('2:'));
    expect(tinyBlock.more, 2);
    expect(tinyBlock.marker, isNotNull);
    _expectNoOverlap(p);
  });

  test('people the server counted but did not send are in "+N"', () {
    final p = _place([
      _pile('c', 42, -102, _many('a', 2, 42, -102), count: 50),
    ]);
    expect(p.faces, hasLength(2));
    final block = p.blocks.values.single;
    expect(block.more, 48);
    expect(block.marker, isNotNull);
  });

  test('a small country: faces stay on it, the rest in "+N"', () {
    // Country 1 is a single 0.25° square; the sea all round.
    int sg(double lat, double lng) =>
        lat >= 1.25 && lat < 1.5 && lng >= 103.75 && lng < 104 ? 1 : 0;
    final p = _place([
      _pile('sg', 1.3, 103.8, _many('s', 20, 1.3, 103.8)),
    ], countryAt: sg);
    for (final f in p.faces) {
      expect(sg(f.spotLatitude, f.spotLongitude), 1, reason: f.user.userId);
    }
    final block = p.blocks.values.single;
    expect(block.faces.length + block.waiting.length, 20);
    expect(block.more, block.waiting.length);
    expect(block.marker, isNotNull);
  });

  test('a person just off the coast stands on the nearest land', () {
    // Land east of 101°, water west of it.
    int land(double lat, double lng) => lng >= 101 ? 7 : 0;
    final p = _place([
      _pile('sea', 42, 100.5, [_u('boat', lat: 42, lng: 100.5)]),
      _pile('shore', 42, 101.5, [_u('home', lat: 42, lng: 101.5)]),
    ], countryAt: land);
    final boat = p.faceOf('boat')!;
    expect(land(boat.spotLatitude, boat.spotLongitude), 7);
    expect(boat.longitude, closeTo(101, 0.06));
    expect(land(p.faceOf('home')!.spotLatitude, 101.5), 7);
  });

  test('far out at sea, a person stays where they are', () {
    int land(double lat, double lng) => lng >= 101 ? 7 : 0;
    final p = _place([
      _pile('sea', 42, 90, [_u('ship', lat: 42, lng: 90)]),
    ], countryAt: land);
    final ship = p.faceOf('ship')!;
    expect((ship.latitude, ship.longitude), (42.0, 90.0));
    expect(land(ship.spotLatitude, ship.spotLongitude), 0);
    expect(MapCrowdBlocks.blockOf(42, 90, land, 10).country, 0);
  });

  test('zoomed in, faces keep off water the map draws', () {
    // The grid says land everywhere; the map draws a lake west of -102°.
    bool lake(double lat, double lng) => lng < -102;
    final p = MapCrowdLayout.place(
      clusters: [_pile('c', 42, -102, _many('a', 12, 42, -102))],
      zoom: 9,
      selfUserId: 'me',
      countryAt: _halves,
      waterAt: lake,
    );
    expect(p.faces, isNotEmpty);
    for (final f in p.faces) {
      expect(lake(f.spotLatitude, f.spotLongitude), isFalse);
    }
    // A face kept from before that now stands on water is laid out again.
    final dry = MapCrowdLayout.place(
      clusters: [_pile('c', 42, -102, _many('a', 12, 42, -102))],
      zoom: 9,
      selfUserId: 'me',
      countryAt: _halves,
      previous: _place([
        _pile('c', 42, -102, _many('a', 12, 42, -102)),
      ], zoom: 9),
      waterAt: lake,
    );
    for (final f in dry.faces) {
      expect(lake(f.spotLatitude, f.spotLongitude), isFalse);
    }
  });

  test('a city crowd on spread points is drawn closer together', () {
    // 16 people on a 4×4 grid of snapped points about two faces apart,
    // inside one block.
    final w = _worldPx(6);
    final step = 2 * (MapClusterConstants.crowdBlockFacePx.first + 2) / w * 360;
    final reps = [
      for (var i = 0; i < 16; i++)
        _u('p$i', lat: 42 + (i ~/ 4) * step * 0.7, lng: -102 + (i % 4) * step),
    ];
    final p = _place([_pile('c', 42, -106, reps)], zoom: 6);
    expect(p.faces, hasLength(16));
    double spread(
      double Function(MapCrowdFace) x,
      double Function(MapCrowdFace) y,
    ) {
      final cx = p.faces.map(x).reduce((a, b) => a + b) / 16;
      final cy = p.faces.map(y).reduce((a, b) => a + b) / 16;
      return p.faces
              .map(
                (f) =>
                    math.sqrt(math.pow(x(f) - cx, 2) + math.pow(y(f) - cy, 2)),
              )
              .reduce((a, b) => a + b) /
          16;
    }

    final drawn = spread(
      (f) => _x(f.spotLongitude, w),
      (f) => _y(f.spotLatitude, w),
    );
    final real = spread((f) => _x(f.longitude, w), (f) => _y(f.latitude, w));
    expect(drawn, lessThan(real * 0.85));
    _expectNoOverlap(p);
  });

  test('without the country grid, blocks are whole squares', () {
    final p = _place([
      _pile('c', 42, -102, _many('a', 3, 42, -102)),
    ], countryAt: null);
    expect(p.faces, hasLength(3));
    expect(p.blocks.keys.single, startsWith('0:'));
  });

  test('posters, then friends, get slots first in a full block', () {
    final p = _place([
      _pile('c', 42, -102, [
        ..._many('a', 40, 42, -102),
        _u('pal', lat: 42, lng: -102, friend: true),
        _u('poster', lat: 42, lng: -102, post: true),
      ]),
    ]);
    expect(p.faceOf('poster'), isNotNull);
    expect(p.faceOf('pal'), isNotNull);
  });

  test('a poster joining a full block gets a face before kept spots', () {
    int small(double lat, double lng) =>
        lat >= 42 && lat < 43 && lng >= -103 && lng < -102 ? 1 : 0;
    final crowd = _many('a', 40, 42.5, -102.5);
    final first = _place([_pile('c', 42.5, -102.5, crowd)], countryAt: small);
    expect(first.blocks.values.single.waiting, isNotEmpty);
    final after = _place(
      [
        _pile('c', 42.5, -102.5, [
          ...crowd,
          _u('poster', lat: 42.5, lng: -102.5, post: true),
        ]),
      ],
      countryAt: small,
      previous: first,
    );
    expect(after.faceOf('poster'), isNotNull);
    _expectNoOverlap(after);
  });

  test('faces past the paint cap are counted in a "+N"', () {
    final p = MapCrowdLayout.place(
      clusters: [_pile('c', 42, -102, _many('a', 40, 42, -102))],
      zoom: _zoom,
      selfUserId: 'me',
      countryAt: _halves,
      maxFaces: 10,
    );
    expect(p.faces, hasLength(10));
    final block = p.blocks.values.single;
    expect(block.faces, hasLength(10));
    expect(block.waiting, hasLength(30));
    expect(block.marker, isNotNull);
    expect(p.piles.single.count, 40);
    // Room again (others left): the hidden people get their faces back.
    final roomy = MapCrowdLayout.place(
      clusters: [_pile('c', 42, -102, _many('a', 40, 42, -102))],
      zoom: _zoom,
      selfUserId: 'me',
      countryAt: _halves,
      previous: p,
      maxFaces: 200,
    );
    expect(roomy.faces, hasLength(40));
    expect(roomy.blocks.values.single.waiting, isEmpty);
  });

  test('the same people lay out the same: nothing to publish', () {
    final clusters = [_pile('c', 42, -102, _many('a', 6, 42, -102))];
    final first = _place(clusters);
    final again = _place(clusters, previous: first);
    expect(
      identical(again.blocks.values.single, first.blocks.values.single),
      isTrue,
    );
    expect(again.slots, first.slots);
  });

  test('a newcomer moves nobody in other blocks, nor in theirs', () {
    final before = [
      _pile('w', 42, -102, _many('w', 3, 42, -102)),
      _pile('e', 32, -82, _many('e', 2, 32, -82)),
    ];
    final first = _place(before);
    final after = _place([
      _pile('w', 42, -102, [
        ..._many('w', 3, 42, -102),
        _u('new', lat: 42, lng: -102),
      ]),
      before[1],
    ], previous: first);
    for (final id in ['e0', 'e1']) {
      expect(after.slots[id], first.slots[id], reason: id);
    }
    // Same size in the west block, so its people keep their slots.
    if (after.faceOf('w0')!.sizePx == first.faceOf('w0')!.sizePx) {
      for (final id in ['w0', 'w1', 'w2']) {
        expect(after.slots[id], first.slots[id], reason: id);
      }
    }
    _expectNoOverlap(after);
  });

  test('from the world view to city level, nobody shown is hidden', () {
    final clusters = [_pile('c', 42, -102, _many('a', 40, 42, -102))];
    final world = _place(clusters, zoom: 3).faces.map((f) => f.user.userId);
    final city = _place(clusters, zoom: 10).faces.map((f) => f.user.userId);
    expect(city.toSet().containsAll(world), isTrue);
    expect(city, hasLength(40));
  });

  test('a crowd at one place gathers round it, not in rows', () {
    final p = _place([_pile('c', 42, -102, _many('a', 12, 42, -102))], zoom: 8);
    _expectNoOverlap(p);
    final rows = {for (final f in p.faces) f.offsetY.round()};
    // A grid would put 12 faces on 3–4 rows.
    expect(rows.length, greaterThan(6));
  });

  test('many people in many blocks never overlap and stay in place', () {
    final rnd = math.Random(7);
    final reps = [
      for (var i = 0; i < 200; i++)
        _u(
          'r$i',
          lat: 30 + rnd.nextDouble() * 20,
          lng: -110 + rnd.nextDouble() * 30,
        ),
    ];
    for (final z in [3.0, 3.5, 4.5, 6.0]) {
      final p = _place([_pile('c', 40, -95, reps)], zoom: z);
      _expectNoOverlap(p);
      _expectInBlocks(p, _halves);
    }
  });

  test('either side of the date line, faces do not overlap', () {
    final p = _place([
      _pile('w', -17, 179.9, _many('w', 6, -17, 179.9)),
      _pile('e', -17, -179.9, _many('e', 6, -17, -179.9)),
    ]);
    expect(p.faces, isNotEmpty);
    _expectNoOverlap(p);
  });

  test('a pin and its name stay free of faces', () {
    const pin = (id: 's', lat: 42.5, lng: -102.5, size: 58.56);
    final p = _place(
      [
        _pile('c', 42.5, -102.5, [
          _u('s', lat: 42.5, lng: -102.5),
          ..._many('a', 6, 42.5, -102.5),
        ]),
      ],
      zoom: 5,
      pinned: const [pin],
    );
    expect(p.faceOf('s'), isNull);
    final w = _worldPx(p.layoutZoom);
    final px = _x(pin.lng, w);
    final feet = _y(pin.lat, w);
    for (final f in p.faces) {
      final s = f.sizePx;
      final fx = _x(f.spotLongitude, w);
      final fy = _y(f.spotLatitude, w);
      bool clearOf(double l, double r, double t, double b) =>
          fx + s / 2 + MapCrowdLayout.gapPx <= l + 1e-6 ||
          r + MapCrowdLayout.gapPx <= fx - s / 2 + 1e-6 ||
          fy + MapCrowdLayout.gapPx <= t + 1e-6 ||
          b + MapCrowdLayout.gapPx <= fy - s + 1e-6;
      expect(
        clearOf(px - pin.size / 2, px + pin.size / 2, feet - pin.size, feet),
        isTrue,
        reason: 'pin ${f.user.userId}',
      );
      expect(
        clearOf(px - 48, px + 48, feet, feet + 28),
        isTrue,
        reason: 'name ${f.user.userId}',
      );
    }
  });

  test('you are never drawn as a crowd face', () {
    final p = _place([
      _pile('c1', 40, -100, [
        _u('me', lat: 40, lng: -100),
        _u('a', lat: 40, lng: -100),
      ]),
    ]);
    expect(p.faces.map((f) => f.user.userId), ['a']);
  });

  test('200 people are laid out quickly, zoomed in too', () {
    final reps = [
      for (var i = 0; i < 200; i++)
        _u('c$i', lat: 14.6 + (i % 20) * 0.01, lng: 121 + (i ~/ 20) * 0.01),
    ];
    final watch = Stopwatch()..start();
    for (final z in [3.0, 6.5, 10.0]) {
      _place([_pile('m', 14.6, 121, reps)], zoom: z);
    }
    watch.stop();
    expect(watch.elapsedMilliseconds, lessThan(300));
  });

  test('a "+N" tap flies to its people, zoomed to fit them', () {
    // All in one place: city zoom, on them.
    final one = MapCrowdPlacement.cityView(
      _pile('c', 3.1, 101.7, _many('a', 5, 3.1, 101.7)),
      width: 400,
      height: 800,
    );
    expect(one.zoom, 10);
    expect((one.lat, one.lng), (3.1, 101.7));
    // Spread over a country: zoomed out to show them all, never past 6.5.
    final spread = MapCrowdPlacement.cityView(
      _pile('c', 3, 102, [
        _u('w', lat: 1.5, lng: 100.5),
        _u('e', lat: 5.5, lng: 103.5),
      ]),
      width: 400,
      height: 800,
    );
    expect(spread.zoom, lessThan(10));
    expect(spread.zoom, greaterThanOrEqualTo(6.5));
    expect(spread.lat, closeTo(3.5, 1e-9));
    expect(spread.lng, closeTo(102, 1e-9));
    final far = MapCrowdPlacement.cityView(
      _pile('c', 0, 0, [
        _u('w', lat: -30, lng: -60),
        _u('e', lat: 40, lng: 60),
      ]),
      width: 400,
      height: 800,
    );
    expect(far.zoom, 6.5);
  });

  test('a camera a hair under a half step lays out at that step', () {
    expect(MapCrowdLayout.layoutZoom(3.4999999), 3.5);
    expect(MapCrowdLayout.layoutZoom(3.49), 3.0);
  });
}
