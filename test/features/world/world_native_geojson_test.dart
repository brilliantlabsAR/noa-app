import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_marker_badge.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/features/world/utils/world_native_geojson.dart';

void main() {
  group('WorldNativeGeoJson', () {
    test('a pile that holds "me" paints my face as a cluster spec', () {
      const pile = MapPresenceCluster(
        cellId: 'coincident_1',
        count: 3,
        latitude: 3.02,
        longitude: 101.75,
        representatives: [
          FriendSearchUser(userId: 'me', username: 'me'),
          FriendSearchUser(userId: 'a', username: 'a'),
          FriendSearchUser(userId: 'b', username: 'b'),
        ],
      );
      final specs = WorldNativeGeoJson.buildClusterSpecs(
        clusters: const [pile],
        selectedId: null,
      );
      final mine = specs.where((s) => s.userId == 'me').toList();
      expect(mine, hasLength(1));
      expect(mine.single.kind, 'cluster');
      expect(mine.single.cellId, 'coincident_1');
      // Three distinct slots: no two faces share an offset.
      final offsets = specs.map((s) => (s.offsetX, s.offsetY)).toSet();
      expect(offsets.length, 3);
    });

    test(
      'icon-size maps logical px against decode max (not worldMarkerBase)',
      () {
        final local = WorldNativeGeoJson.iconSizeForLogicalPx(
          WorldMarkerMetrics.localMarkerBase,
        );
        final world = WorldNativeGeoJson.iconSizeForLogicalPx(
          WorldMarkerMetrics.worldMarkerBase,
        );
        expect(
          local,
          closeTo(
            WorldMarkerMetrics.localMarkerBase /
                MapNativeLayerConstants.iconDecodeMaxPx,
            0.01,
          ),
        );
        expect(
          world,
          closeTo(
            WorldMarkerMetrics.worldMarkerBase /
                MapNativeLayerConstants.iconDecodeMaxPx,
            0.01,
          ),
        );
        // Peers stay below 1.0; Local self (240px) uses the full decode bitmap.
        expect(local, lessThan(1.0));
        expect(
          WorldNativeGeoJson.iconSizeForLogicalPx(240),
          closeTo(1.0, 0.01),
        );
        expect(MapNativeLayerConstants.iconDecodeMaxPx, 240);
      },
    );

    test('Local NPC within reach carries the ! image, beyond it does not', () {
      // ~40 m east of the viewer (1 deg lng ≈ 111 km × cos(28.5°)).
      const viewerLat = 28.5;
      const viewerLng = 77.2;
      const nearLng = viewerLng + 40 / (111320 * 0.8788);
      const farLng = viewerLng + 80 / (111320 * 0.8788);
      const near = FriendLocation(
        userId: 'npc-near',
        name: 'Milton',
        latitude: viewerLat,
        longitude: nearLng,
        isNpc: true,
      );
      const far = FriendLocation(
        userId: 'npc-far',
        name: 'Rex',
        latitude: viewerLat,
        longitude: farLng,
        isNpc: true,
      );
      const human = FriendLocation(
        userId: 'u2',
        name: 'Ada',
        latitude: viewerLat,
        longitude: nearLng,
      );
      final specs = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [near, far, human],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
        viewerLat: viewerLat,
        viewerLng: viewerLng,
      );
      final byId = {for (final s in specs) s.userId: s};
      expect(byId['npc-near']!.hasNudge, isTrue);
      expect(byId['npc-near']!.imageId, startsWith('noa-nudge-'));
      expect(byId['npc-far']!.hasNudge, isFalse);
      expect(byId['u2']!.hasNudge, isFalse);

      // No viewer fix → no reach badge.
      final blind = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [near],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
      );
      expect(blind.single.hasNudge, isFalse);

      // Global never lights reach.
      final global = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [near],
        level: MapZoomLevel.global,
        selfUserId: 'me',
        selectedId: null,
        viewerLat: viewerLat,
        viewerLng: viewerLng,
      );
      expect(global.single.hasNudge, isFalse);

      expect(
        npcIdsInReach(
          const [near, far, human],
          viewerLat: viewerLat,
          viewerLng: viewerLng,
        ),
        {'npc-near'},
      );
    });

    test('encodes solo FeatureCollection with icon properties', () {
      final specs = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [
          FriendLocation(
            userId: 'u1',
            name: 'Ada',
            latitude: 28.5,
            longitude: 77.2,
            avatar: 'https://example.com/a.png',
          ),
        ],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: 'u1',
      );
      expect(specs, hasLength(1));
      expect(specs.first.selected, isTrue);
      final json = WorldNativeGeoJson.encode(specs);
      expect(json, contains('"type":"FeatureCollection"'));
      expect(json, contains('"userId":"u1"'));
      expect(json, contains('"iconOffset"'));
    });

    test('icon-offset is pre-divided by icon-size so piles keep layout px', () {
      final specs = WorldNativeGeoJson.buildClusterSpecs(
        clusters: [
          MapPresenceCluster(
            cellId: 'c1',
            count: 60,
            latitude: 28.5,
            longitude: 77.2,
            representatives: const [
              FriendSearchUser(userId: 'a', username: 'a', rank: 1),
              FriendSearchUser(userId: 'b', username: 'b', rank: 2),
              FriendSearchUser(userId: 'c', username: 'c', rank: 3),
            ],
          ),
        ],
        selectedId: null,
      );
      expect(specs, hasLength(3));
      final decoded = jsonDecode(WorldNativeGeoJson.encode(specs)) as Map;
      final features = decoded['features'] as List;
      var sawNonZero = false;
      for (var i = 0; i < features.length; i++) {
        final props = (features[i] as Map)['properties'] as Map;
        final size = (props['size'] as num).toDouble();
        final off = (props['iconOffset'] as List).cast<num>();
        expect(off[0] * size, closeTo(specs[i].offsetX, 1e-6));
        expect(off[1] * size, closeTo(specs[i].offsetY, 1e-6));
        if (specs[i].offsetX != 0 || specs[i].offsetY != 0) {
          sawNonZero = true;
        }
      }
      expect(sawNonZero, isTrue);
    });

    test('caps painted solos', () {
      final many = [
        for (var i = 0; i < 80; i++)
          FriendLocation(
            userId: 'u$i',
            name: 'U$i',
            latitude: 28.0 + i * 0.001,
            longitude: 77.0,
          ),
      ];
      final specs = WorldNativeGeoJson.buildSoloSpecs(
        friends: many,
        level: MapZoomLevel.global,
        selfUserId: 'u0',
        selectedId: 'u5',
        maxPainted: 48,
      );
      expect(specs.length, lessThanOrEqualTo(48));
      expect(specs.any((s) => s.userId == 'u0'), isTrue);
      expect(specs.any((s) => s.userId == 'u5'), isTrue);
    });

    test('solo depth sortKey puts southern markers above northern', () {
      final specs = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [
          FriendLocation(
            userId: 'north',
            name: 'North',
            latitude: 28.6,
            longitude: 77.2,
          ),
          FriendLocation(
            userId: 'south',
            name: 'South',
            latitude: 28.4,
            longitude: 77.2,
          ),
        ],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
      );
      final north = specs.firstWhere((s) => s.userId == 'north');
      final south = specs.firstWhere((s) => s.userId == 'south');
      expect(south.sortKey, greaterThan(north.sortKey));
      expect(
        WorldMarkerMetrics.depthSortKey(latitude: 28.4, selected: true),
        greaterThan(south.sortKey),
      );
    });

    test('Local challengeCount paints a distinct nudge image id', () {
      final specs = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [
          FriendLocation(
            userId: 'npc-1',
            name: 'Binky',
            latitude: 28.5,
            longitude: 77.2,
            isNpc: true,
            challengeCount: 1,
            avatar: 'https://example.com/binky.png',
            avatarId: 'npc/binky',
            avatarVersion: 1,
          ),
        ],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
      );
      expect(specs, hasLength(1));
      expect(specs.first.hasNudge, isTrue);
      expect(specs.first.imageId, startsWith('noa-nudge-'));
    });

    test('Local: self gets its own top layer, every NPC draws below it', () {
      final specs = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [
          FriendLocation(
            userId: 'me',
            name: 'Me',
            latitude: 28.5,
            longitude: 77.2,
          ),
          FriendLocation(
            userId: 'ahead',
            name: 'Ahead',
            latitude: 28.5005,
            longitude: 77.2,
            isNpc: true,
          ),
          FriendLocation(
            userId: 'behind',
            name: 'Behind',
            latitude: 28.4995,
            longitude: 77.2,
            isNpc: true,
          ),
        ],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
        viewerLat: 28.5,
        viewerLng: 77.2,
        cameraBearingDeg: 0,
      );
      int depth(String id) =>
          specs.firstWhere((s) => s.userId == id).depthLayer;
      expect(depth('me'), MapNativeLayerConstants.soloDepthSelf);
      expect(depth('ahead'), MapNativeLayerConstants.soloDepthFront);
      expect(depth('behind'), MapNativeLayerConstants.soloDepthFront);
    });

    test('selected pin label carries the walk-closer hint', () {
      final spec = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [
          FriendLocation(
            userId: 'npc-1',
            name: 'Mina',
            latitude: 28.5,
            longitude: 77.2,
            isNpc: true,
          ),
        ],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: 'npc-1',
        selectedHint: 'Walk 21 m closer',
      ).single;
      expect(spec.name, 'Mina\nWalk 21 m closer');
    });

    test('Local self pin is hero-sized; Global self stays compact', () {
      const me = FriendLocation(
        userId: 'me',
        name: 'Me',
        latitude: 28.5,
        longitude: 77.2,
      );
      const peer = FriendLocation(
        userId: 'peer',
        name: 'Peer',
        latitude: 28.5002,
        longitude: 77.2,
      );
      final local = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [me, peer],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
      );
      final global = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [me, peer],
        level: MapZoomLevel.global,
        selfUserId: 'me',
        selectedId: null,
      );
      final localMe = local.firstWhere((s) => s.userId == 'me');
      final localPeer = local.firstWhere((s) => s.userId == 'peer');
      final globalMe = global.firstWhere((s) => s.userId == 'me');
      final globalPeer = global.firstWhere((s) => s.userId == 'peer');
      expect(localMe.iconSize, closeTo(1.0, 0.02));
      expect(localPeer.iconSize, lessThan(0.4));
      expect(localMe.iconSize, greaterThan(localPeer.iconSize * 2));
      expect(globalMe.iconSize, lessThan(0.25));
      expect(globalMe.iconSize, closeTo(globalPeer.iconSize, 0.02));
    });
  });

  group('WorldMarkerMetrics Global pin sizes', () {
    test('self stays 48px family; others are 44–48', () {
      const me = FriendLocation(
        userId: 'me',
        name: 'Me',
        latitude: 28.5,
        longitude: 77.2,
        rank: 1,
      );
      final others = [
        const FriendLocation(
          userId: 'a',
          name: 'A',
          latitude: 28.6,
          longitude: 77.2,
          rank: 2,
        ),
        const FriendLocation(
          userId: 'b',
          name: 'B',
          latitude: 28.7,
          longitude: 77.2,
          rank: 8,
        ),
        const FriendLocation(
          userId: 'c',
          name: 'C',
          latitude: 28.8,
          longitude: 77.2,
          rank: 20,
        ),
      ];
      final all = [me, ...others];
      final selfSize = WorldMarkerMetrics.avatarSize(
        level: MapZoomLevel.global,
        friend: me,
        isSelected: false,
        all: all,
        isSelf: true,
      );
      expect(selfSize, 48);
      expect(WorldMarkerMetrics.worldMarkerBase, 48);

      final peerSizes = [
        for (final friend in others)
          WorldMarkerMetrics.avatarSize(
            level: MapZoomLevel.global,
            friend: friend,
            isSelected: false,
            all: all,
          ),
      ];
      // Self occupies rank slot 0, so others are 46 / 44 / 44.
      expect(peerSizes, [46, 44, 44]);
      for (final size in peerSizes) {
        expect(size, inInclusiveRange(44, 48));
        expect(selfSize - size, lessThanOrEqualTo(4));
      }
    });

    test('highest-ranked other person can match the 48px self pin', () {
      const me = FriendLocation(
        userId: 'me',
        name: 'Me',
        latitude: 28.5,
        longitude: 77.2,
        rank: 40,
      );
      const topPeer = FriendLocation(
        userId: 'ace',
        name: 'Ace',
        latitude: 29.0,
        longitude: 77.2,
        rank: 1,
      );
      final all = [me, topPeer];
      expect(
        WorldMarkerMetrics.avatarSize(
          level: MapZoomLevel.global,
          friend: topPeer,
          isSelected: false,
          all: all,
        ),
        48,
      );
    });
  });

  group('WorldMarkerMetrics Local perspective', () {
    const viewerLat = 28.5;
    const viewerLng = 77.2;
    const metersPerDegLat = 111320.0;
    final metersPerDegLng =
        metersPerDegLat * math.cos(viewerLat * math.pi / 180);

    /// Peer [north] / [east] metres from the viewer.
    ({double lat, double lng}) at({double north = 0, double east = 0}) {
      return (
        lat: viewerLat + north / metersPerDegLat,
        lng: viewerLng + east / metersPerDegLng,
      );
    }

    double scaleAt({double north = 0, double east = 0, double b = 0}) {
      final p = at(north: north, east: east);
      return WorldMarkerMetrics.perspectiveScale(
        viewerLat: viewerLat,
        viewerLng: viewerLng,
        peerLat: p.lat,
        peerLng: p.lng,
        cameraBearingDeg: b,
      );
    }

    const near = MapMotionConstants.perspectiveNearScale;
    const far = MapMotionConstants.perspectiveFarScale;
    const farM = MapMotionConstants.perspectiveFarMeters;

    test('level with or behind the viewer (bottom) is full size', () {
      expect(scaleAt(), closeTo(near, 1e-6));
      expect(scaleAt(north: -10), closeTo(near, 1e-6));
      expect(scaleAt(north: -200), closeTo(near, 1e-6));
    });

    test('shrinks steadily with distance ahead, floors past far metres', () {
      final s10 = scaleAt(north: 10);
      final s40 = scaleAt(north: 40);
      final s70 = scaleAt(north: 70);
      expect(s10, greaterThan(s40));
      expect(s40, greaterThan(s70));
      expect(scaleAt(north: farM / 2), closeTo((near + far) / 2, 1e-3));
      expect(scaleAt(north: farM), closeTo(far, 1e-3));
      expect(scaleAt(north: 500), closeTo(far, 1e-6));
    });

    test('sideways offset does not change size (same screen row)', () {
      expect(scaleAt(north: 40, east: -60), closeTo(scaleAt(north: 40), 1e-3));
      expect(scaleAt(north: 40, east: 60), closeTo(scaleAt(north: 40), 1e-3));
    });

    test('follows the compass heading', () {
      // Facing south: a peer to the north is behind → full size.
      expect(scaleAt(north: 60, b: 180), closeTo(near, 1e-6));
      // Facing east: a peer to the east is ahead → shrinks.
      expect(scaleAt(east: 60, b: 90), lessThan(near));
      expect(scaleAt(east: 60, b: 90), closeTo(scaleAt(north: 60), 1e-3));
    });

    FriendLocation peer(String id, {required double north, int? rank}) {
      final p = at(north: north);
      return FriendLocation(
        userId: id,
        name: id,
        latitude: p.lat,
        longitude: p.lng,
        rank: rank,
      );
    }

    test('nearer pin is never smaller, whatever the rank', () {
      final lowRankNear = peer('near', north: 5, rank: 99);
      final topRankFar = peer('far', north: 70, rank: 1);
      final all = [lowRankNear, topRankFar];
      double size(FriendLocation f) => WorldMarkerMetrics.avatarSize(
        level: MapZoomLevel.local,
        friend: f,
        isSelected: false,
        all: all,
        viewerLat: viewerLat,
        viewerLng: viewerLng,
        cameraBearingDeg: 0,
      );
      expect(size(lowRankNear), greaterThan(size(topRankFar)));
      expect(
        size(lowRankNear),
        closeTo(WorldMarkerMetrics.localMarkerBase * scaleAt(north: 5), 1e-6),
      );
    });

    test('self avatar size never changes', () {
      const me = FriendLocation(
        userId: 'me',
        name: 'Me',
        latitude: viewerLat,
        longitude: viewerLng,
      );
      for (final b in [0.0, 90.0, 180.0, 270.0]) {
        expect(
          WorldMarkerMetrics.avatarSize(
            level: MapZoomLevel.local,
            friend: me,
            isSelected: false,
            all: const [me],
            isSelf: true,
            viewerLat: viewerLat,
            viewerLng: viewerLng,
            cameraBearingDeg: b,
          ),
          MapClusterConstants.localSelfMarkerPx,
        );
      }
    });

    test('nearer pin draws on top; order follows the heading', () {
      int key(double north, double b) {
        final p = at(north: north);
        return WorldMarkerMetrics.depthSortKey(
          latitude: p.lat,
          longitude: p.lng,
          selected: false,
          viewerLat: viewerLat,
          viewerLng: viewerLng,
          cameraBearingDeg: b,
        );
      }

      expect(key(5, 0), greaterThan(key(60, 0)));
      // 1 m apart still orders (float32-exact keys, no rounding ties).
      expect(key(5, 0), greaterThan(key(6, 0)));
      for (final k in [key(-500, 0), key(0, 0), key(900, 0)]) {
        expect(k, lessThan(1 << 24));
      }
      // Facing south the northern pin is the nearer one.
      expect(key(60, 180), greaterThan(key(5, 180)));
      expect(
        WorldMarkerMetrics.depthSortKey(
          latitude: viewerLat,
          selected: true,
          longitude: viewerLng,
          viewerLat: viewerLat,
          viewerLng: viewerLng,
          cameraBearingDeg: 0,
        ),
        greaterThan(key(-500, 0)),
      );
    });
  });

  group('Local draw order vs self avatar', () {
    test('self draws above every peer on every heading', () {
      const viewerLat = 28.5;
      const viewerLng = 77.2;
      for (final b in [0.0, 45.0, 90.0, 180.0, 270.0]) {
        final selfKey = WorldMarkerMetrics.depthSortKey(
          latitude: viewerLat,
          longitude: viewerLng,
          selected: false,
          isSelf: true,
          viewerLat: viewerLat,
          viewerLng: viewerLng,
          cameraBearingDeg: b,
        );
        for (final dLat in [-0.002, -0.0001, 0.0, 0.0001, 0.002]) {
          final peerKey = WorldMarkerMetrics.depthSortKey(
            latitude: viewerLat + dLat,
            longitude: viewerLng,
            selected: false,
            viewerLat: viewerLat,
            viewerLng: viewerLng,
            cameraBearingDeg: b,
          );
          expect(selfKey, greaterThan(peerKey));
        }
      }
      // A tapped (selected) pin still draws above self.
      expect(
        WorldMarkerMetrics.depthSortKey(latitude: viewerLat, selected: true),
        greaterThan(
          WorldMarkerMetrics.depthSortKey(
            latitude: viewerLat,
            selected: false,
            isSelf: true,
          ),
        ),
      );
    });

    test('buildSoloSpecs marks self on top only on Local', () {
      const viewerLat = 28.5;
      const viewerLng = 77.2;
      const me = FriendLocation(
        userId: 'me',
        name: 'Me',
        latitude: viewerLat,
        longitude: viewerLng,
      );
      const npcBehind = FriendLocation(
        userId: 'npc',
        name: 'Npc',
        latitude: viewerLat - 0.0001,
        longitude: viewerLng,
      );
      final local = WorldNativeGeoJson.buildSoloSpecs(
        friends: const [me, npcBehind],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
        viewerLat: viewerLat,
        viewerLng: viewerLng,
        cameraBearingDeg: 0,
      );
      final selfKey = local.firstWhere((s) => s.userId == 'me').sortKey;
      final npcKey = local.firstWhere((s) => s.userId == 'npc').sortKey;
      expect(selfKey, greaterThan(npcKey));
    });
  });

  group('Local self framing', () {
    test('native camera padding and Flutter hero share the feet row', () {
      // MapLibre top padding T puts the GPS point at h/2 + T/2; the hero puts
      // feet at h/2 + offset. Same row ⇔ padding = 2 × the hero's offset.
      expect(
        MapMotionConstants.localCameraTopPaddingPx,
        closeTo(2 * AvatarMapLayoutConstants.homeFeetBelowCenter, 1e-9),
      );
      expect(MapClusterConstants.localSelfMarkerPx, 240);
    });

    test('the sprite centre is dead centre on any screen height', () {
      // It used to be a fraction tuned on an ~850px phone, so a taller screen
      // pushed the avatar — and the map framed around it — below centre.
      for (final h in [667.0, 852.0, 932.0, 1024.0]) {
        final feetY = h / 2 + AvatarMapLayoutConstants.homeFeetBelowCenter;
        final centreY = feetY - AvatarMapLayoutConstants.homeAvatarSize / 2;
        expect(centreY, closeTo(h / 2, 1e-9), reason: 'height $h');
      }
    });
  });
}
