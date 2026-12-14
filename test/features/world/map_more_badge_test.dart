import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/utils/map_more_badge.dart';
import 'package:noa/features/world/utils/world_native_geojson.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  MapPresenceCluster pile(String cellId, int count, int reps) {
    return MapPresenceCluster(
      cellId: cellId,
      count: count,
      latitude: 20,
      longitude: 10,
      representatives: [
        for (var i = 0; i < reps; i++)
          FriendSearchUser(userId: '$cellId-u$i', username: 'u$i'),
      ],
    );
  }

  test('a "+N" shows "show more", no count', () {
    expect(MapMoreBadge.moreLabel, '⋯');
    expect(
      MapMoreBadge.imageIdFor(MapMoreBadge.moreLabel),
      'noa-more-soft-ellipsis',
    );
  });

  group('buildMoreBadgeSpecs', () {
    test('only piles with more people than faces get a circle', () {
      final clusters = [pile('full', 5, 5), pile('more', 39, 5)];
      final faces = WorldNativeGeoJson.buildClusterSpecs(
        clusters: clusters,
        selectedId: null,
      );
      final badges = WorldNativeGeoJson.buildMoreBadgeSpecs(
        clusters: clusters,
        faceSpecs: faces,
      );
      expect(badges, hasLength(1));
      final badge = badges.single;
      expect(badge.kind, MapMoreBadge.kind);
      expect(badge.cellId, 'more');
      expect(badge.userId, 'more:more');
      // 39 people, 5 drawn → 34 hidden: "show more", no count.
      expect(badge.name, MapMoreBadge.moreLabel);
      expect(badge.imageId, MapMoreBadge.imageIdFor(MapMoreBadge.moreLabel));
    });

    test('the circle sits clear to the right of every face', () {
      final clusters = [pile('c', 60, 5)];
      final faces = WorldNativeGeoJson.buildClusterSpecs(
        clusters: clusters,
        selectedId: null,
      );
      final badge = WorldNativeGeoJson.buildMoreBadgeSpecs(
        clusters: clusters,
        faceSpecs: faces,
      ).single;
      final badgeLeft =
          badge.offsetX - MapClusterConstants.moreBadgeWidthPx / 2;
      for (final f in faces) {
        final right =
            f.offsetX +
            f.iconSize * MapNativeLayerConstants.iconLayoutReferencePx / 2;
        expect(badgeLeft, greaterThan(right));
      }
      // Logical width, by the same maths the hit tests use.
      expect(
        badge.iconSize * MapNativeLayerConstants.iconLayoutReferencePx,
        closeTo(MapClusterConstants.moreBadgeWidthPx, 1e-9),
      );
    });

    test('a pile the paint cap left without faces gets no circle', () {
      final clusters = [pile('a', 50, 5), pile('b', 50, 5)];
      final faces = WorldNativeGeoJson.buildClusterSpecs(
        clusters: clusters,
        selectedId: null,
        maxPainted: 5,
      );
      final badges = WorldNativeGeoJson.buildMoreBadgeSpecs(
        clusters: clusters,
        faceSpecs: faces,
      );
      expect(badges.map((b) => b.cellId), ['a']);
    });
  });
}
