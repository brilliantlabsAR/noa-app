import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/utils/map_crowd_layout.dart';
import 'package:noa/features/world/utils/map_more_badge.dart';
import 'package:noa/features/world/utils/world_native_geojson.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  const face = FriendSearchUser(
    userId: 'u1',
    username: 'u1',
    name: 'Ana',
    avatar: 'https://example.com/a128.png',
    avatarId: 'av1',
    avatarVersion: 3,
  );
  const placement = MapCrowdPlacement(
    faces: [
      MapCrowdFace(
        user: face,
        cellId: 'c1',
        latitude: 10,
        longitude: 20,
        sizePx: 40,
      ),
    ],
    layoutZoom: 3.5,
    slots: {},
  );

  test('a crowd face is a tappable pile face at its own spot', () {
    final f = WorldNativeGeoJson.buildCrowdSpecs(
      placement: placement,
      selectedId: null,
    ).single;
    expect(f.kind, 'cluster');
    expect(f.cellId, 'c1');
    expect((f.latitude, f.longitude), (10.0, 20.0));
    expect((f.offsetX, f.offsetY), (0.0, 0.0));
    expect(
      f.iconSize,
      WorldNativeGeoJson.crowdIconSize(
        40,
        imagePx: MapNativeLayerConstants.crowdFaceImagePx,
      ),
    );
    // Its picture lives in the Global lane, so a 128 px one replaces an
    // older 64 px one saved under the plain key.
    expect(
      f.avatar.cacheKey,
      'av1${MapNativeLayerConstants.globalFaceKeySuffix}@3',
    );
  });

  test('a full block\'s "+N" marker stands in its own spot', () {
    const ana = MapCrowdFace(
      user: face,
      cellId: 'c1',
      latitude: 10,
      longitude: 20,
      sizePx: 40,
    );
    const covering = MapCrowdPlacement(
      faces: [ana],
      layoutZoom: 3.5,
      slots: {},
      blocks: {
        '1:2:4': MapCrowdBlock(
          id: '1:2:4',
          key: 'k',
          sizePx: 40,
          faces: [ana],
          centerLatitude: 10,
          centerLongitude: 20,
          waiting: [FriendSearchUser(userId: 'u2', username: 'u2')],
          unsent: 1,
          marker: MapCrowdMarker(
            latitude: 10,
            longitude: 20,
            sizePx: 40,
            offsetX: 43,
          ),
        ),
      },
    );
    final more = WorldNativeGeoJson.buildCrowdMoreSpecs(placement: covering)
        .single;
    expect(more.kind, MapMoreBadge.kind);
    // "Show more", no count.
    expect(more.name, MapMoreBadge.moreLabel);
    expect(more.cellId, MapCrowdPlacement.pileIdFor('1:2:4'));
    expect((more.latitude, more.longitude), (10.0, 20.0));
    // In its own spot beside the face, not on it.
    expect(more.offsetX, 43);
    expect(
      covering.piles.single.cellId,
      more.cellId,
      reason: 'a tap on the "+N" finds its pile by cellId',
    );
    expect(MapCrowdPlacement.isBlockPile(more.cellId!), isTrue);
    // Nobody left out: no circle.
    expect(
      WorldNativeGeoJson.buildCrowdMoreSpecs(placement: placement),
      isEmpty,
    );
  });

  test('a face sits on its person and is drawn its step aside', () {
    const stepped = MapCrowdPlacement(
      faces: [
        MapCrowdFace(
          user: face,
          cellId: 'c1',
          latitude: 10,
          longitude: 20,
          sizePx: 24,
          offsetX: 12,
          offsetY: -8,
        ),
      ],
      layoutZoom: 3.5,
      slots: {},
    );
    final f = WorldNativeGeoJson.buildCrowdSpecs(
      placement: stepped,
      selectedId: null,
    ).single;
    expect((f.latitude, f.longitude), (10.0, 20.0));
    expect((f.offsetX, f.offsetY), (12.0, -8.0));
    expect(
      f.iconSize,
      WorldNativeGeoJson.crowdIconSize(
        24,
        imagePx: MapNativeLayerConstants.crowdFaceImagePx,
      ),
    );
  });

  test('a step too long for MapLibre draws the face at its spot', () {
    // MapLibre keeps icon corners as 16-bit numbers of 1/32 px of the
    // icon's image: a 28 px face 300 px from its person would wrap and draw
    // stretched across the map.
    const far = MapCrowdPlacement(
      faces: [
        MapCrowdFace(
          user: face,
          cellId: 'c1',
          latitude: 10,
          longitude: 20,
          sizePx: 28,
          offsetX: 300,
          offsetY: -40,
          spotLatitude: 9.5,
          spotLongitude: 23,
        ),
      ],
      layoutZoom: 3,
      slots: {},
    );
    final f = WorldNativeGeoJson.buildCrowdSpecs(
      placement: far,
      selectedId: null,
    ).single;
    expect((f.latitude, f.longitude), (9.5, 23.0));
    expect((f.offsetX, f.offsetY), (0.0, 0.0));
    expect(WorldNativeGeoJson.offsetFits(60, -20, f.iconSize), isTrue);
    expect(WorldNativeGeoJson.offsetFits(300, 0, f.iconSize), isFalse);
  });

  test('a crowd face uses its small picture, drawn the same size', () {
    final f = WorldNativeGeoJson.buildCrowdSpecs(
      placement: placement,
      selectedId: null,
    ).single;
    expect(f.imagePx, MapNativeLayerConstants.crowdFaceImagePx);
    expect(
      f.imageId,
      contains('-d${MapNativeLayerConstants.crowdFaceImagePx}'),
    );
    expect(f.drawnPx, closeTo(40, 1e-9));
    // The loader in its place (a full-size image) is drawn the same size.
    final loader = f.withImage(
      MapNativeLayerConstants.avatarLoaderImageId,
      imagePx: MapNativeLayerConstants.iconDecodeMaxPx,
    );
    expect(loader.drawnPx, closeTo(40, 1e-9));
    expect(loader.iconSize, lessThan(f.iconSize));
  });

  test('the selected face is bigger and on top', () {
    final f = WorldNativeGeoJson.buildCrowdSpecs(
      placement: placement,
      selectedId: 'u1',
    ).single;
    expect(f.selected, isTrue);
    expect(f.sortKey, greaterThan(0));
    expect(
      f.iconSize,
      greaterThan(
        WorldNativeGeoJson.crowdIconSize(
          40,
          imagePx: MapNativeLayerConstants.crowdFaceImagePx,
        ),
      ),
    );
  });
}
