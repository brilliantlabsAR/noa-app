import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_coincident_groups.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  FriendLocation loc(String id, {double lat = 48.85, double lng = 2.35}) {
    return FriendLocation(userId: id, name: id, latitude: lat, longitude: lng);
  }

  group('MapCoincidentGroups', () {
    test('leaves distinct pins as solos', () {
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 48.85, lng: 2.35),
          loc('b', lat: 51.5, lng: -0.12),
        ],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId).toSet(), {'a', 'b'});
      expect(result.clusters, isEmpty);
    });

    test('groups coincident solos into one synthetic cluster', () {
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 48.85, lng: 2.35),
          loc('b', lat: 48.8504, lng: 2.3503),
          loc('c', lat: 48.8496, lng: 2.3497),
        ],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos, isEmpty);
      expect(result.clusters.length, 1);
      expect(result.clusters.first.count, 3);
      expect(
        result.clusters.first.representatives.map((e) => e.userId).toSet(),
        {'a', 'b', 'c'},
      );
    });

    test('self touching a stack joins it as the first face', () {
      final result = MapCoincidentGroups.apply(
        solos: [loc('a'), loc('me'), loc('b')],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos, isEmpty);
      expect(result.clusters.length, 1);
      final pile = result.clusters.first;
      expect(pile.count, 3);
      expect(pile.representatives.map((e) => e.userId).toList(), [
        'me',
        'a',
        'b',
      ]);
    });

    test('self with one neighbour is a two-face pile, not an overlap', () {
      final result = MapCoincidentGroups.apply(
        solos: [loc('me'), loc('a', lat: 48.8503, lng: 2.3502)],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos, isEmpty);
      expect(result.clusters.single.count, 2);
      expect(result.clusters.single.representatives.first.userId, 'me');
    });

    test('self alone stays a solo at its own GPS', () {
      final result = MapCoincidentGroups.apply(
        solos: [loc('me'), loc('a', lat: 40.0, lng: -74.0)],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId).toSet(), {'me', 'a'});
      expect(result.solos.firstWhere((e) => e.userId == 'me').latitude, 48.85);
      expect(result.clusters, isEmpty);
    });

    test('self touching a backend pile joins it; pile keeps its identity', () {
      const existing = MapPresenceCluster(
        cellId: 'hub1',
        count: 15,
        latitude: 48.85,
        longitude: 2.35,
        representatives: [
          FriendSearchUser(userId: 'a', username: 'a', rank: 3),
          FriendSearchUser(userId: 'b', username: 'b', rank: 9),
        ],
      );
      final result = MapCoincidentGroups.apply(
        solos: [loc('me', lat: 48.8502, lng: 2.3501)],
        existingClusters: const [existing],
        selfUserId: 'me',
      );
      expect(result.solos, isEmpty);
      final pile = result.clusters.single;
      expect(pile.cellId, 'hub1');
      expect(pile.latitude, 48.85);
      expect(pile.count, 16);
      expect(pile.representatives.map((e) => e.userId).toList(), [
        'me',
        'a',
        'b',
      ]);
    });

    test('keeps nearby-but-not-exact GPS as separate solos', () {
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 48.85, lng: 2.35),
          loc('b', lat: 48.95, lng: 2.40), // ~0.1° — not same pin
        ],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId).toSet(), {'a', 'b'});
      expect(result.clusters, isEmpty);
    });

    test('cluster center stays on first shared pin (no average relocate)', () {
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 48.85, lng: 2.35),
          loc('b', lat: 48.8502, lng: 2.3501),
        ],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.clusters.length, 1);
      expect(result.clusters.first.latitude, 48.85);
      expect(result.clusters.first.longitude, 2.35);
    });

    test('keeps far Global cities as separate solos', () {
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('paris', lat: 48.85, lng: 2.35),
          loc('london', lat: 51.5, lng: -0.12),
        ],
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId).toSet(), {'paris', 'london'});
      expect(result.clusters, isEmpty);
    });

    test('drops solos already claimed by an existing cluster', () {
      const existing = MapPresenceCluster(
        cellId: 'hub1',
        count: 40,
        latitude: 48.85,
        longitude: 2.35,
        representatives: [FriendSearchUser(userId: 'a', username: 'a')],
      );
      final result = MapCoincidentGroups.apply(
        solos: [loc('a'), loc('b', lat: 40.0, lng: -74.0)],
        existingClusters: [existing],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId), ['b']);
      expect(result.clusters.length, 1);
      expect(result.clusters.first.cellId, 'hub1');
    });

    test('folds solos whose sprites overlap at the given radius', () {
      // ~0.03° apart: separate at exact-GPS epsilon, one pile at Global zoom.
      final solos = [
        loc('a', lat: 28.0, lng: 77.0),
        loc('b', lat: 28.03, lng: 77.0),
      ];
      final exact = MapCoincidentGroups.apply(
        solos: solos,
        existingClusters: const [],
        selfUserId: 'me',
      );
      expect(exact.solos.length, 2);
      expect(exact.clusters, isEmpty);

      final zoomed = MapCoincidentGroups.apply(
        solos: solos,
        existingClusters: const [],
        selfUserId: 'me',
        cellDegrees: 4.5,
      );
      expect(zoomed.solos, isEmpty);
      expect(zoomed.clusters.length, 1);
      expect(zoomed.clusters.first.count, 2);
      // Anchored on the first solo, not averaged.
      expect(zoomed.clusters.first.latitude, 28.0);
    });

    test('no grid-line split: proximity, not bucket, decides the group', () {
      // Straddle a 1.0° bucket edge — a floor/round bucket would split them.
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 28.49, lng: 77.0),
          loc('b', lat: 28.51, lng: 77.0),
        ],
        existingClusters: const [],
        selfUserId: 'me',
        cellDegrees: 1.0,
      );
      expect(result.clusters.length, 1);
      expect(result.solos, isEmpty);
    });

    test('solo overlapping a backend pile joins it, pile keeps identity', () {
      final pile = MapPresenceCluster(
        cellId: 'cell-9',
        count: 12,
        latitude: 28.0,
        longitude: 77.0,
        representatives: const [
          FriendSearchUser(userId: 'r1', username: 'r1', rank: 3),
          FriendSearchUser(userId: 'r2', username: 'r2', rank: 7),
        ],
      );
      final friend = FriendLocation(
        userId: 'f',
        name: 'f',
        latitude: 28.2,
        longitude: 77.1,
        relationship: FriendRequestStatus.friends,
        rank: 40,
      );
      final result = MapCoincidentGroups.apply(
        solos: [friend],
        existingClusters: [pile],
        selfUserId: 'me',
        cellDegrees: 4.5,
      );
      expect(result.solos, isEmpty);
      expect(result.clusters.length, 1);
      final merged = result.clusters.first;
      expect(merged.cellId, 'cell-9');
      expect(merged.latitude, 28.0);
      expect(merged.count, 13);
      // Friend first, then rank order.
      expect(merged.representatives.map((e) => e.userId), ['f', 'r1', 'r2']);
    });

    group('posters first', () {
      final pile = MapPresenceCluster(
        cellId: 'cell-9',
        count: 12,
        latitude: 28.0,
        longitude: 77.0,
        representatives: const [
          FriendSearchUser(userId: 'r1', username: 'r1', rank: 3),
          FriendSearchUser(userId: 'r2', username: 'r2', rank: 7),
          FriendSearchUser(userId: 'r3', username: 'r3', rank: 9),
        ],
      );
      final friend = FriendLocation(
        userId: 'f',
        name: 'f',
        latitude: 28.2,
        longitude: 77.1,
        relationship: FriendRequestStatus.friends,
        rank: 40,
      );

      test('a merged pile: poster, then friend, then rank', () {
        final result = MapCoincidentGroups.apply(
          solos: [friend],
          existingClusters: [pile],
          selfUserId: 'me',
          cellDegrees: 4.5,
          posterIds: {'r3'},
        );
        expect(result.clusters.single.representatives.map((e) => e.userId), [
          'r3',
          'f',
          'r1',
          'r2',
        ]);
      });

      test('a server pile alone: posters lead, the rest keep its order', () {
        final result = MapCoincidentGroups.apply(
          solos: const [],
          existingClusters: [pile],
          selfUserId: 'me',
          posterIds: {'r2'},
        );
        final alone = result.clusters.single;
        expect(alone.representatives.map((e) => e.userId), ['r2', 'r1', 'r3']);
        expect(alone.cellId, 'cell-9');
        expect(alone.count, 12);
      });

      test('the server flag leads too, with nothing loaded', () {
        final flagged = MapPresenceCluster(
          cellId: 'cell-9',
          count: 12,
          latitude: 28.0,
          longitude: 77.0,
          representatives: [
            const FriendSearchUser(userId: 'r1', username: 'r1', rank: 3),
            FriendSearchUser.fromJson(const {
              'userId': 'r2',
              'username': 'r2',
              'has_live_post': true,
            }),
          ],
        );
        final result = MapCoincidentGroups.apply(
          solos: const [],
          existingClusters: [flagged],
          selfUserId: 'me',
        );
        expect(result.clusters.single.representatives.first.userId, 'r2');
      });

      test('hasLivePost and has_live_post both read', () {
        for (final key in ['hasLivePost', 'has_live_post']) {
          final u = FriendSearchUser.fromJson({
            'userId': 'u',
            'username': 'u',
            key: true,
          });
          expect(u.hasLivePost, isTrue, reason: key);
        }
        expect(
          FriendSearchUser.fromJson(const {'userId': 'u', 'username': 'u'})
              .hasLivePost,
          isFalse,
        );
      });

      test('nobody posting: unchanged', () {
        final result = MapCoincidentGroups.apply(
          solos: const [],
          existingClusters: [pile],
          selfUserId: 'me',
        );
        expect(identical(result.clusters.single, pile), isTrue);
      });

      test('you still lead your own pile', () {
        final result = MapCoincidentGroups.apply(
          solos: [loc('a'), loc('me'), loc('b')],
          existingClusters: const [],
          selfUserId: 'me',
          posterIds: {'b'},
        );
        expect(
          result.clusters.single.representatives.map((e) => e.userId).toList(),
          ['me', 'b', 'a'],
        );
      });
    });

    test('two backend piles within the radius merge with summed count', () {
      final a = MapPresenceCluster(
        cellId: 'a',
        count: 60,
        latitude: 28.0,
        longitude: 77.0,
        representatives: const [
          FriendSearchUser(userId: 'a1', username: 'a1', rank: 2),
          FriendSearchUser(userId: 'a2', username: 'a2', rank: 9),
          FriendSearchUser(userId: 'a3', username: 'a3', rank: 11),
        ],
      );
      final b = MapPresenceCluster(
        cellId: 'b',
        count: 45,
        latitude: 28.0,
        longitude: 78.5,
        representatives: const [
          FriendSearchUser(userId: 'b1', username: 'b1', rank: 1),
          FriendSearchUser(userId: 'b2', username: 'b2', rank: 5),
          FriendSearchUser(userId: 'b3', username: 'b3', rank: 30),
        ],
      );
      final result = MapCoincidentGroups.apply(
        solos: const [],
        existingClusters: [a, b],
        selfUserId: 'me',
        cellDegrees: 4.5,
      );
      expect(result.clusters.length, 1);
      final merged = result.clusters.first;
      expect(merged.cellId, 'a');
      expect(merged.count, 105);
      expect(merged.tier, MapClusterTier.hub);
      expect(merged.representatives.length, 5);
      expect(merged.representatives.first.userId, 'b1');
    });

    test('self already among backend reps is counted once', () {
      const existing = MapPresenceCluster(
        cellId: 'hub1',
        count: 40,
        latitude: 48.85,
        longitude: 2.35,
        representatives: [
          FriendSearchUser(userId: 'me', username: 'me'),
          FriendSearchUser(userId: 'a', username: 'a'),
        ],
      );
      final result = MapCoincidentGroups.apply(
        solos: [loc('me'), loc('b', lat: 40.0, lng: -74.0)],
        existingClusters: [existing],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId).toSet(), {'b'});
      final pile = result.clusters.single;
      expect(pile.cellId, 'hub1');
      expect(pile.count, 40);
      expect(pile.representatives.map((e) => e.userId).toList(), ['me', 'a']);
      expect(pile.representatives.where((e) => e.userId == 'me').length, 1);
    });

    test('self far from a pile that listed it stays a solo; pile drops me', () {
      const existing = MapPresenceCluster(
        cellId: 'hub1',
        count: 40,
        latitude: 40.0,
        longitude: -74.0,
        representatives: [
          FriendSearchUser(userId: 'me', username: 'me'),
          FriendSearchUser(userId: 'a', username: 'a'),
        ],
      );
      final result = MapCoincidentGroups.apply(
        solos: [loc('me')],
        existingClusters: [existing],
        selfUserId: 'me',
      );
      expect(result.solos.map((e) => e.userId).toList(), ['me']);
      final pile = result.clusters.single;
      expect(pile.count, 39);
      expect(pile.representatives.map((e) => e.userId).toList(), ['a']);
    });
  });

  group('MapCoincidentGroups by drawn box', () {
    const zoom = 3.5;
    // Degrees of longitude per screen px at [zoom] (512 px tiles).
    final degPerPx = 360 / (512 * math.pow(2, zoom));

    MapPresenceCluster pile(
      String cellId,
      double lng, {
      int count = 30,
      List<String> ids = const ['a', 'b', 'c', 'd', 'e'],
    }) {
      return MapPresenceCluster(
        cellId: cellId,
        count: count,
        latitude: 20,
        longitude: lng,
        representatives: [
          for (final id in ids) FriendSearchUser(userId: id, username: id),
        ],
      );
    }

    test('two five-face piles 70 px apart merge (they would overlap)', () {
      // The old 36 px fold kept these apart: a five-face pile is ~105 px
      // wide, plus its "+N" circle.
      final result = MapCoincidentGroups.apply(
        solos: const [],
        existingClusters: [
          pile('c1', 10),
          pile('c2', 10 + 70 * degPerPx, ids: ['f', 'g', 'h', 'i', 'j']),
        ],
        selfUserId: 'me',
        zoom: zoom,
      );
      final merged = result.clusters.single;
      expect(merged.cellId, 'c1');
      expect(merged.count, 60);
      expect(merged.representatives, hasLength(5));
      expect(merged.memberCellIds, ['c1', 'c2']);
      expect(merged.knownMembers, hasLength(10));
    });

    test('NorCal and SoCal stay two piles, with fewer faces', () {
      // Zoomed out to 3.5 the two five-face piles would touch; with fewer
      // faces each they fit side by side instead of one pile at LA.
      MapPresenceCluster cal(String cellId, double lat, double lng, int n) {
        return MapPresenceCluster(
          cellId: cellId,
          count: n,
          latitude: lat,
          longitude: lng,
          representatives: [
            for (var i = 0; i < 5; i++)
              FriendSearchUser(userId: '$cellId$i', username: '$cellId$i'),
          ],
        );
      }

      final result = MapCoincidentGroups.apply(
        solos: const [],
        existingClusters: [
          cal('norcal', 37.97, -121.84, 12),
          cal('socal', 33.97, -118.30, 40),
        ],
        selfUserId: 'me',
        zoom: 3.5,
      );
      expect(result.clusters.map((c) => c.cellId).toSet(), {'norcal', 'socal'});
      for (final c in result.clusters) {
        expect(c.representatives.length, lessThan(5));
        // The faces left out are still in the "+N" list.
        expect(c.knownMembers, hasLength(5));
      }
    });

    test('piles far enough apart stay separate', () {
      final result = MapCoincidentGroups.apply(
        solos: const [],
        existingClusters: [
          pile('c1', 10),
          pile('c2', 10 + 200 * degPerPx, ids: ['f', 'g', 'h', 'i', 'j']),
        ],
        selfUserId: 'me',
        zoom: zoom,
      );
      expect(result.clusters.map((c) => c.cellId), ['c1', 'c2']);
      expect(result.clusters.first.serverCellIds, ['c1']);
    });

    test('solos a sprite and a gap apart stay solos', () {
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 20, lng: 10),
          loc('b', lat: 20, lng: 10 + 54 * degPerPx),
        ],
        existingClusters: const [],
        selfUserId: 'me',
        zoom: zoom,
      );
      expect(result.solos.map((e) => e.userId).toSet(), {'a', 'b'});
      expect(result.clusters, isEmpty);
    });

    test('pins either side of the date line merge', () {
      // 179.99° and -179.99° are a few px apart on the map, a whole world
      // apart in raw longitude.
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 20, lng: 179.99),
          loc('b', lat: 20, lng: -179.99),
        ],
        existingClusters: const [],
        selfUserId: 'me',
        zoom: zoom,
      );
      expect(result.solos, isEmpty);
      expect(result.clusters.single.count, 2);
    });

    test('a pile that grew by merging takes in the next one', () {
      // c is 60 px from a: clear of a lone sprite (52 px), but the two-face
      // pile a and b make is wider and reaches it.
      final result = MapCoincidentGroups.apply(
        solos: [
          loc('a', lat: 20, lng: 10),
          loc('b', lat: 20, lng: 10 + 20 * degPerPx),
          loc('c', lat: 20, lng: 10 + 60 * degPerPx),
        ],
        existingClusters: const [],
        selfUserId: 'me',
        zoom: zoom,
      );
      expect(result.solos, isEmpty);
      final merged = result.clusters.single;
      expect(merged.count, 3);
      expect(merged.serverCellIds, isEmpty);
      expect(merged.knownMembers.map((u) => u.userId).toSet(), {'a', 'b', 'c'});
    });
  });
}
