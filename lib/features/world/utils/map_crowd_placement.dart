import 'dart:math' as math;

import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/models/friend_search_user.dart';

/// One face placed in the Global crowd: on its person's point, or the
/// nearest free spot of a spiral round it, in its block.
class MapCrowdFace {
  const MapCrowdFace({
    required this.user,
    required this.cellId,
    required this.latitude,
    required this.longitude,
    required this.sizePx,
    this.offsetX = 0,
    this.offsetY = 0,
    double? spotLatitude,
    double? spotLongitude,
  }) : spotLatitude = spotLatitude ?? latitude,
       spotLongitude = spotLongitude ?? longitude;

  final FriendSearchUser user;

  /// The backend pile it came from; null for someone sent on their own.
  final String? cellId;

  /// Where its person is: the feature stands here.
  final double latitude;
  final double longitude;

  /// Drawn size (logical px), the same for every face of its block.
  final double sizePx;

  /// The step (logical px, y down) from its person's point to its feet.
  /// Drawn as a screen offset, so while the camera zooms the face keeps its
  /// place beside its person.
  final double offsetX;
  final double offsetY;

  /// Where its feet are drawn at the layout zoom (the camera centres here
  /// on a tap, so the face stays under the finger).
  final double spotLatitude;
  final double spotLongitude;
}

/// Where a full block's "+N" group marker stands: on a person's point,
/// drawn a step aside like a face.
class MapCrowdMarker {
  const MapCrowdMarker({
    required this.latitude,
    required this.longitude,
    required this.sizePx,
    this.offsetX = 0,
    this.offsetY = 0,
    double? spotLatitude,
    double? spotLongitude,
  }) : spotLatitude = spotLatitude ?? latitude,
       spotLongitude = spotLongitude ?? longitude;

  final double latitude;
  final double longitude;
  final double sizePx;
  final double offsetX;
  final double offsetY;

  /// Where it is drawn at the layout zoom.
  final double spotLatitude;
  final double spotLongitude;
}

/// One block's part of a layout: a country's land inside one square (see
/// `MapCrowdBlocks`).
class MapCrowdBlock {
  const MapCrowdBlock({
    required this.id,
    required this.key,
    required this.sizePx,
    required this.faces,
    required this.centerLatitude,
    required this.centerLongitude,
    this.waiting = const [],
    this.unsent = 0,
    this.marker,
  });

  /// `"{country}:{latIndex}:{lngIndex}:{degrees}"`.
  final String id;

  /// Everything its layout depends on: the same key lays out the same.
  final String key;

  final double sizePx;
  final List<MapCrowdFace> faces;

  /// Middle of its people's points (where its pile stands).
  final double centerLatitude;
  final double centerLongitude;

  /// People sent but with no room left, even at the smallest size.
  final List<FriendSearchUser> waiting;

  /// People the server counted in this block but did not send.
  final int unsent;

  /// Its "+N" group marker, when it has one.
  final MapCrowdMarker? marker;

  /// The "+N" number.
  int get more => waiting.length + unsent;
}

/// The result of [MapCrowdLayout.place].
class MapCrowdPlacement {
  const MapCrowdPlacement({
    required this.faces,
    required this.layoutZoom,
    required this.slots,
    this.blocks = const {},
  });

  final List<MapCrowdFace> faces;

  /// The zoom the faces were laid out for (see [MapCrowdLayout.layoutZoom]).
  final double layoutZoom;

  /// Each face's feet in world px at [layoutZoom], rounded.
  final Map<String, (int, int)> slots;

  /// By block id.
  final Map<String, MapCrowdBlock> blocks;

  /// [MapPresenceCluster.cellId] of a full block's "+N".
  static String pileIdFor(String blockId) =>
      '${MapPresenceCluster.syntheticCellPrefix}crowd-$blockId';

  /// True for a pile made by [piles] (a full block's "+N").
  static bool isBlockPile(String cellId) =>
      cellId.startsWith('${MapPresenceCluster.syntheticCellPrefix}crowd-');

  /// Where a tap on [pile]'s "+N" flies: the middle of its people, at the
  /// zoom that shows them all on a [width] × [height] (logical px) map,
  /// from [minZoom] (people far apart) to [maxZoom] (all in one place: a
  /// city, where the crowd has room for everyone).
  static ({double lat, double lng, double zoom}) cityView(
    MapPresenceCluster pile, {
    required double width,
    required double height,
    double minZoom = 6.5,
    double maxZoom = 10,
  }) {
    var south = double.infinity;
    var north = -double.infinity;
    var west = double.infinity;
    var east = -double.infinity;
    for (final u in [...pile.representatives, ...pile.knownMembers]) {
      final lat = u.latitude;
      final lng = u.longitude;
      if (lat == null || lng == null) {
        continue;
      }
      south = math.min(south, lat);
      north = math.max(north, lat);
      west = math.min(west, lng);
      east = math.max(east, lng);
    }
    if (south > north || west > east || width <= 0 || height <= 0) {
      return (lat: pile.latitude, lng: pile.longitude, zoom: maxZoom);
    }
    // Web Mercator at zoom z is 512·2^z px round the world; the people
    // take up to 60% of the view, so their faces round them fit too.
    double mercY(double lat) {
      final r = lat.clamp(-85.0, 85.0) * math.pi / 180;
      return math.log(math.tan(math.pi / 4 + r / 2)) / (2 * math.pi);
    }

    final spanX = (east - west) / 360;
    final spanY = mercY(north) - mercY(south);
    double fit(double span, double px) =>
        span <= 0 ? maxZoom : math.log(px * 0.6 / (512 * span)) / math.ln2;
    final zoom = math
        .min(fit(spanX, width), fit(spanY, height))
        .clamp(minZoom, maxZoom);
    return (lat: (south + north) / 2, lng: (west + east) / 2, zoom: zoom);
  }

  /// One pile per "+N" marker, at the middle of its block's people.
  List<MapPresenceCluster> get piles => [
    for (final b in blocks.values)
      if (b.marker != null)
        MapPresenceCluster(
          cellId: pileIdFor(b.id),
          count: b.faces.length + b.more,
          latitude: b.centerLatitude,
          longitude: b.centerLongitude,
          representatives: [for (final f in b.faces) f.user, ...b.waiting],
          knownMembers: [for (final f in b.faces) f.user, ...b.waiting],
        ),
  ];

  /// [userId]'s face, or null when it is not drawn.
  MapCrowdFace? faceOf(String userId) {
    for (final f in faces) {
      if (f.user.userId == userId) {
        return f;
      }
    }
    return null;
  }
}
