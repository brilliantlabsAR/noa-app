import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/utils/map_cluster_avatar_rules.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  group('MapClusterTier', () {
    test('maps count to chart tiers', () {
      expect(MapClusterTierX.fromCount(1), MapClusterTier.solo);
      expect(MapClusterTierX.fromCount(2), MapClusterTier.pair);
      expect(MapClusterTierX.fromCount(50), MapClusterTier.pair);
      expect(MapClusterTierX.fromCount(51), MapClusterTier.city);
      expect(MapClusterTierX.fromCount(100), MapClusterTier.city);
      expect(MapClusterTierX.fromCount(101), MapClusterTier.hub);
    });
  });

  group('MapClusterAvatarRules', () {
    FriendSearchUser u(String id, {int? rank, bool friend = false}) {
      return FriendSearchUser(
        userId: id,
        username: id,
        rank: rank,
        requestStatus: friend ? 'accepted' : 'none',
      );
    }

    test('uses backend reps (no friends-first cull); selected becomes largest', () {
      final cluster = MapPresenceCluster(
        cellId: 'c1',
        count: 80,
        latitude: 1,
        longitude: 2,
        representatives: [
          u('a', rank: 10),
          u('b', rank: 2, friend: true),
          u('c', rank: 1),
          u('d', rank: 5, friend: true),
        ],
      );
      final visible = MapClusterAvatarRules.visibleAvatars(
        cluster: cluster,
        selectedUserId: 'c',
        maxSlots: 3,
      );
      // City tier slots = 3; backend order a,b,c then selected forced largest.
      expect(visible.length, 3);
      expect(visible.first.userId, 'c');
      expect(visible.map((e) => e.userId).toSet(), {'a', 'b', 'c'});
    });

    test('self placed first by the fold survives the face cap of a hub', () {
      // 120 people: hub tier = 4 faces. "Me" leads the reps (fold rule) and
      // outranks nobody; it must still be one of the four faces drawn.
      final cluster = MapPresenceCluster(
        cellId: 'hub',
        count: 120,
        latitude: 0,
        longitude: 0,
        representatives: [
          u('me'),
          u('a', rank: 1),
          u('b', rank: 2),
          u('c', rank: 3),
          u('d', rank: 4),
          u('e', rank: 5),
        ],
      );
      final visible = MapClusterAvatarRules.visibleAvatars(
        cluster: cluster,
        maxSlots: MapClusterAvatarRules.maxVisibleForTier(cluster.tier),
      );
      expect(visible.length, 5);
      expect(visible.map((e) => e.userId), contains('me'));
    });

    test('injects search user not among representatives as largest', () {
      final cluster = MapPresenceCluster(
        cellId: 'c-city',
        count: 60,
        latitude: 28.5,
        longitude: -80.8,
        representatives: [u('r1', rank: 2), u('r2', rank: 5), u('r3', rank: 9)],
      );
      final injected = u('searched', rank: 40);
      final visible = MapClusterAvatarRules.visibleAvatars(
        cluster: cluster,
        selectedUserId: 'searched',
        injectSelected: injected,
      );
      expect(visible.length, 4);
      expect(visible.first.userId, 'searched');
      expect(visible.map((e) => e.userId).toSet(), {
        'searched',
        'r1',
        'r2',
        'r3',
      });
    });

    test('size ladder: lead clearly largest, satellites step down', () {
      expect(MapClusterAvatarRules.sizeScaleForIndex(0, 4), 1.0);
      expect(
        MapClusterAvatarRules.sizeScaleForIndex(1, 4),
        MapClusterConstants.avatarSizeScales[1],
      );
      expect(
        MapClusterAvatarRules.sizeScaleForIndex(1, 4),
        inInclusiveRange(0.66, 0.74),
      );
      expect(
        MapClusterAvatarRules.sizeScaleForIndex(3, 4),
        inInclusiveRange(0.52, 0.60),
      );
      for (var i = 1; i < MapClusterConstants.avatarSizeScales.length; i++) {
        expect(
          MapClusterConstants.avatarSizeScales[i],
          lessThan(MapClusterConstants.avatarSizeScales[i - 1]),
        );
      }
    });

    test('every pile tier draws up to five faces', () {
      expect(MapClusterAvatarRules.maxVisibleForTier(MapClusterTier.solo), 1);
      expect(MapClusterAvatarRules.maxVisibleForTier(MapClusterTier.pair), 5);
      expect(MapClusterAvatarRules.maxVisibleForTier(MapClusterTier.city), 5);
      expect(MapClusterAvatarRules.maxVisibleForTier(MapClusterTier.hub), 5);
    });

    test('highest-ranked visible user gets the largest slot (WS payload)', () {
      final cluster = MapPresenceCluster(
        cellId: '570:1544:0.05',
        count: 12,
        latitude: 28.504865975,
        longitude: -80.77306096666666,
        representatives: [
          u('user009', rank: 12),
          u('player_one', rank: 8, friend: true),
        ],
      );
      final visible = MapClusterAvatarRules.visibleAvatars(
        cluster: cluster,
        maxSlots: MapClusterAvatarRules.maxVisibleForTier(cluster.tier),
      );
      expect(visible.length, 2);
      expect(visible.first.userId, 'player_one');
      expect(visible.last.userId, 'user009');
    });

    test('parses shared cluster JSON shape', () {
      final cluster = MapPresenceCluster.fromJson({
        'cellId': '570:1544:0.05',
        'count': 24,
        'center': {'latitude': 28.51, 'longitude': -80.78},
        'representatives': [
          {
            'userId': 'u1',
            'username': 'alice',
            'rank': 15,
            'location': {'latitude': 28.51, 'longitude': -80.78},
            'is_npc': false,
          },
        ],
      });
      expect(cluster.cellId, '570:1544:0.05');
      expect(cluster.count, 24);
      expect(cluster.tier, MapClusterTier.pair);
      expect(cluster.representatives.single.userId, 'u1');
    });
  });

  group('WorldMarkerMetrics.paintsNativeSelfMarker', () {
    test('Local embryo stays on Flutter hero; Global paints native self', () {
      expect(
        WorldMarkerMetrics.paintsNativeSelfMarker(
          exposeHatchedAvatar: false,
          level: MapZoomLevel.local,
        ),
        isFalse,
      );
      expect(
        WorldMarkerMetrics.paintsNativeSelfMarker(
          exposeHatchedAvatar: false,
          level: MapZoomLevel.global,
        ),
        isTrue,
      );
      expect(
        WorldMarkerMetrics.paintsNativeSelfMarker(
          exposeHatchedAvatar: true,
          level: MapZoomLevel.local,
        ),
        isTrue,
      );
    });
  });
}
