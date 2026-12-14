import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/local_peer_slots.dart';
import 'package:noa/features/world/utils/map_more_badge.dart';
import 'package:noa/features/world/utils/world_native_geojson.dart';

void main() {
  const lat = 28.5;
  const lng = 77.2;
  const me = FriendLocation(
    userId: 'me',
    name: 'Me',
    latitude: lat,
    longitude: lng,
  );
  // North-up camera: south of you is lower on screen, i.e. in front.
  const front = FriendLocation(
    userId: 'front',
    name: 'Front',
    latitude: lat - 0.0003,
    longitude: lng,
    isNpc: true,
  );
  const back = FriendLocation(
    userId: 'back',
    name: 'Back',
    latitude: lat + 0.0003,
    longitude: lng,
    isNpc: true,
  );

  List<WorldNativeSymbolSpec> specs({Set<String> slotted = const {}}) =>
      WorldNativeGeoJson.buildSoloSpecs(
        friends: const [me, front, back],
        level: MapZoomLevel.local,
        selfUserId: 'me',
        selectedId: null,
        viewerLat: lat,
        viewerLng: lng,
        cameraBearingDeg: 0,
        slottedIds: slotted,
      );

  int key(List<WorldNativeSymbolSpec> s, String id) =>
      s.firstWhere((x) => x.userId == id).sortKey;
  int layer(List<WorldNativeSymbolSpec> s, String id) =>
      s.firstWhere((x) => x.userId == id).depthLayer;

  test('nobody in a place: unchanged, you on top, NPCs below your layer', () {
    final s = specs();
    expect(key(s, 'me'), greaterThan(key(s, 'front')));
    expect(key(s, 'me'), greaterThan(key(s, 'back')));
    expect(layer(s, 'front'), MapNativeLayerConstants.soloDepthFront);
  });

  test('in a place: in front draws over you, behind is covered', () {
    final s = specs(slotted: {'front', 'back'});
    expect(layer(s, 'front'), MapNativeLayerConstants.soloDepthSelf);
    expect(layer(s, 'back'), MapNativeLayerConstants.soloDepthSelf);
    expect(layer(s, 'me'), MapNativeLayerConstants.soloDepthSelf);
    expect(key(s, 'front'), greaterThan(key(s, 'me')));
    expect(key(s, 'me'), greaterThan(key(s, 'back')));
  });

  test('turning the map round swaps who is in front', () {
    final s = WorldNativeGeoJson.buildSoloSpecs(
      friends: const [me, front, back],
      level: MapZoomLevel.local,
      selfUserId: 'me',
      selectedId: null,
      viewerLat: lat,
      viewerLng: lng,
      cameraBearingDeg: 180,
      slottedIds: const {'front', 'back'},
    );
    expect(key(s, 'back'), greaterThan(key(s, 'me')));
    expect(key(s, 'me'), greaterThan(key(s, 'front')));
  });

  test('a tapped (selected) one still draws above everyone', () {
    final s = WorldNativeGeoJson.buildSoloSpecs(
      friends: const [me, front, back],
      level: MapZoomLevel.local,
      selfUserId: 'me',
      selectedId: 'back',
      viewerLat: lat,
      viewerLng: lng,
      cameraBearingDeg: 0,
      slottedIds: const {'front', 'back'},
    );
    expect(key(s, 'back'), greaterThan(key(s, 'front')));
    expect(key(s, 'back'), greaterThan(key(s, 'me')));
  });

  group('Local "+N"', () {
    test('none without a centre or anyone hidden', () {
      expect(
        WorldNativeGeoJson.buildLocalMoreSpec(center: null, hidden: 3),
        isNull,
      );
      expect(
        WorldNativeGeoJson.buildLocalMoreSpec(
          center: (lat: lat, lng: lng),
          hidden: 0,
        ),
        isNull,
      );
    });

    test('right of the circle at your feet, opening the circle list', () {
      final spec = WorldNativeGeoJson.buildLocalMoreSpec(
        center: (lat: lat, lng: lng),
        hidden: 2,
      )!;
      expect(spec.kind, MapMoreBadge.kind);
      expect(spec.name, MapMoreBadge.moreLabel);
      expect(spec.cellId, LocalPeerSlots.pileCellId);
      // Without a zoom it cannot place itself: on the centre.
      expect(spec.latitude, lat);
      expect(spec.longitude, lng);
      expect(spec.offsetY, 0);
      // Clear of a peer standing in the furthest place.
      expect(
        WorldNativeGeoJson.localMoreDistancePx,
        greaterThan(LocalPeerSlots.outerRadiusPx + 36),
      );
    });

    // Metres per screen px at this latitude, zoom 17, 512 px tiles.
    double metersPerPx() =>
        40075016.686 *
        math.cos(lat * math.pi / 180) /
        (512 * math.pow(2.0, 17));

    test('placed on the map, not pushed by an icon offset', () {
      // A large icon offset on a small icon overflows in MapLibre and drew
      // the "+N" under your feet.
      final north = WorldNativeGeoJson.buildLocalMoreSpec(
        center: (lat: lat, lng: lng),
        hidden: 2,
        zoom: 17,
      )!;
      expect(north.offsetX, 0);
      // Facing north, screen right is east.
      expect(north.latitude, closeTo(lat, 1e-9));
      expect(north.longitude, greaterThan(lng));
      final eastM =
          (north.longitude - lng) * 111320 * math.cos(lat * math.pi / 180);
      expect(
        eastM / metersPerPx(),
        closeTo(WorldNativeGeoJson.localMoreDistancePx, 0.5),
      );
      // Facing east, screen right is south.
      final east = WorldNativeGeoJson.buildLocalMoreSpec(
        center: (lat: lat, lng: lng),
        hidden: 2,
        zoom: 17,
        cameraBearingDeg: 90,
      )!;
      expect(east.latitude, lessThan(lat));
      expect(east.longitude, closeTo(lng, 1e-9));
    });
  });

  test('"!" comes from real positions, not where a place draws it', () {
    // Drawn 60 m away (a place round you) but standing on you: in reach.
    const drawnFar = FriendLocation(
      userId: 'npc',
      name: 'Npc',
      latitude: lat + 0.00054,
      longitude: lng,
      isNpc: true,
    );
    List<WorldNativeSymbolSpec> build(Set<String>? reach) =>
        WorldNativeGeoJson.buildSoloSpecs(
          friends: const [me, drawnFar],
          level: MapZoomLevel.local,
          selfUserId: 'me',
          selectedId: null,
          viewerLat: lat,
          viewerLng: lng,
          cameraBearingDeg: 0,
          slottedIds: const {'npc'},
          inReachNpcIds: reach,
        );
    bool nudge(List<WorldNativeSymbolSpec> s) =>
        s.firstWhere((x) => x.userId == 'npc').hasNudge;
    expect(nudge(build(const {'npc'})), isTrue);
    expect(nudge(build(const {})), isFalse);
  });
}
