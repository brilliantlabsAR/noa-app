part of 'world_native_marker_controller.dart';

/// Global crowd reads for the page (post bubbles, taps); state lives on the
/// controller ([MapCrowdLayout]).
extension WorldNativeMarkerCrowd on WorldNativeMarkerController {
  /// From this zoom the Global crowd also keeps faces off water as drawn:
  /// the country grid's ~5 km squares are about 70 px at city level, so a
  /// face by a coast could stand on the sea.
  static const double drawnWaterMinZoom = 6;

  /// The camera came to rest on Global at [drawnWaterMinZoom] or more:
  /// faces laid out while off screen were not checked against drawn water.
  /// The next sync lays the crowd out again (unchanged blocks are kept
  /// unless a face of theirs now stands on water).
  void recheckDrawnWater() {
    _lastSyncKey = null;
    _lastPeerKey = null;
  }

  /// Whether the map draws water at a point (the style's
  /// [MapStyleConstants.waterLayerId]), for the Global crowd zoomed in to
  /// [drawnWaterMinZoom] or more; null further out (the country grid is
  /// enough there). Off screen, or where tiles are not drawn yet, it says
  /// no and the grid decides.
  ///
  /// MapLibre answers feature queries asynchronously, so the camera and the
  /// water drawn in view are read once, as the crowd is about to be laid
  /// out, and each point is then tested against those shapes; answers are
  /// kept per 4 px of screen.
  static Future<WaterAt?> drawnWater(
    MapController controller,
    Size view,
  ) async {
    final ({double world, double cx, double cy, Offset centre}) frame;
    try {
      final camera = controller.getCamera();
      if (camera.zoom < drawnWaterMinZoom || view.isEmpty) {
        return null;
      }
      final world = 512.0 * math.pow(2.0, camera.zoom);
      frame = (
        world: world,
        cx: (camera.center.lon + 180) / 360 * world,
        cy: _mercatorY(camera.center.lat, world),
        // Where the centre is drawn (camera padding moves it).
        centre: controller.toScreenLocation(camera.center),
      );
    } catch (_) {
      return null;
    }
    final List<_DrawnWater> shapes;
    try {
      final features = await controller.queryRenderedFeatures(
        const QueryGeometry.viewport(),
        layerIds: const [MapStyleConstants.waterLayerId],
      );
      shapes = [
        for (final f in features)
          ...switch (f.geometry) {
            final Polygon p => [?_DrawnWater.of(p.rings)],
            final MultiPolygon m => [
              for (final rings in m.ringArrays) ?_DrawnWater.of(rings),
            ],
            _ => const <_DrawnWater>[],
          },
      ];
    } catch (_) {
      return null;
    }
    final memo = <(int, int), bool>{};
    return (lat, lng) {
      var dx = (lng + 180) / 360 * frame.world - frame.cx;
      if (dx > frame.world / 2) {
        dx -= frame.world;
      } else if (dx < -frame.world / 2) {
        dx += frame.world;
      }
      final sx = frame.centre.dx + dx;
      final sy = frame.centre.dy + _mercatorY(lat, frame.world) - frame.cy;
      if (sx < 0 || sy < 0 || sx > view.width || sy > view.height) {
        return false;
      }
      return memo[(sx ~/ 4, sy ~/ 4)] ??= shapes.any(
        (w) => w.contains(lng, lat),
      );
    };
  }

  static double _mercatorY(double lat, double world) {
    final r = lat.clamp(-85.05, 85.05) * math.pi / 180;
    return (1 - math.log(math.tan(math.pi / 4 + r / 2)) / math.pi) / 2 * world;
  }

  /// Where a post bubble over [userId]'s Global face or pin goes: the
  /// point its feature stands on, and the top middle of the face as drawn,
  /// in logical px from that point (x right, `lift` up). Null when it is
  /// not drawn or the map is not a crowd.
  ({double lat, double lng, double dx, double lift})? crowdHeadOf(
    String userId,
  ) {
    if (_crowdPinnedIds == null) {
      return null;
    }
    final face = lastClusterSpecs
        .where((s) => s.userId == userId && s.kind == 'cluster')
        .firstOrNull;
    final spec =
        face ??
        (_crowdPinnedIds!.contains(userId)
            ? lastSoloSpecs.where((s) => s.userId == userId).firstOrNull
            : null) ??
        _groupMarkerOf(userId);
    if (spec == null) {
      return null;
    }
    final height = spec.drawnPx;
    return (
      lat: spec.latitude,
      lng: spec.longitude,
      dx: spec.offsetX,
      lift: height - spec.offsetY,
    );
  }

  /// The "⋯" marker of the block [userId] waits in (no face of their own:
  /// the block is full), so their post bubble sits on the group instead of
  /// at the post's place.
  WorldNativeSymbolSpec? _groupMarkerOf(String userId) {
    for (final b in _lastCrowd?.blocks.values ?? const <MapCrowdBlock>[]) {
      if (b.marker == null || !b.waiting.any((u) => u.userId == userId)) {
        continue;
      }
      final pileId = MapCrowdPlacement.pileIdFor(b.id);
      return lastMoreSpecs.where((s) => s.cellId == pileId).firstOrNull;
    }
    return null;
  }

  /// Where the middle of [userId]'s Global crowd face is drawn right now,
  /// or null: a tap centres here, so the face stays under the finger. Read
  /// on screen at the camera's zoom (the layout's own zoom is rounded).
  (double, double)? crowdDrawnSpotOf(String userId, MapController controller) {
    if (_crowdPinnedIds == null) {
      return null;
    }
    final spec = lastClusterSpecs
        .where((s) => s.userId == userId && s.kind == 'cluster')
        .firstOrNull;
    if (spec == null) {
      return null;
    }
    try {
      final anchor = controller.toScreenLocation(
        Geographic(lat: spec.latitude, lon: spec.longitude),
      );
      final height = spec.drawnPx;
      final at = controller.toLngLat(
        anchor + Offset(spec.offsetX, spec.offsetY - height / 2),
      );
      return (at.lat, at.lon);
    } catch (_) {
      return null;
    }
  }
}

/// One water polygon as drawn (lng / lat rings), with its bounding box so
/// most points are ruled out without walking the rings.
class _DrawnWater {
  _DrawnWater._(this.rings, this.west, this.south, this.east, this.north);

  static _DrawnWater? of(List<PositionSeries> rings) {
    if (rings.isEmpty || rings.first.positionCount < 3) {
      return null;
    }
    final outer = rings.first;
    var west = double.infinity;
    var south = double.infinity;
    var east = double.negativeInfinity;
    var north = double.negativeInfinity;
    for (var i = 0; i < outer.positionCount; i++) {
      west = math.min(west, outer.x(i));
      east = math.max(east, outer.x(i));
      south = math.min(south, outer.y(i));
      north = math.max(north, outer.y(i));
    }
    return _DrawnWater._(rings, west, south, east, north);
  }

  final List<PositionSeries> rings;
  final double west;
  final double south;
  final double east;
  final double north;

  /// Inside the outer ring and outside every hole.
  bool contains(double lng, double lat) {
    if (lng < west || lng > east || lat < south || lat > north) {
      return false;
    }
    final point = Geographic(lat: lat, lon: lng);
    if (!rings.first.isPointInPolygon2D(point)) {
      return false;
    }
    for (final hole in rings.skip(1)) {
      if (hole.isPointInPolygon2D(point)) {
        return false;
      }
    }
    return true;
  }
}
