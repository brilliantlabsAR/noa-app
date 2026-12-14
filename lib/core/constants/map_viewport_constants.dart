import 'dart:math' as math;

/// Discrete map zoom levels and Local street-block viewport math.
abstract final class MapViewportConstants {
  MapViewportConstants._();

  /// When `false`, [WorldPage] / MapLibre is not mounted (Whisper-only / Instruments).
  /// Keep `true` for normal app use — Local swipe chrome lives on the map layer.
  static const bool sharedMapLibreEnabled = true;

  /// Visible ground distance on the shorter map axis at Local.
  ///
  /// Tighter than street-block (~160 m) so MapLibre’s 60° pitch ceiling still
  /// reads as a strong tilt (foreshortening). Wider values look nearly flat.
  static const double localViewportMeters = 160;

  /// Half-span of the Local NPC/presence request box (600 m across).
  ///
  /// Temporary: the server returns only the kept NPC pins inside the box we
  /// send, so a 160 m box hides most of the batch after a short walk. 300 m
  /// matches the server's batch keep radius. Drop back to
  /// [localViewportMeters] / 2 once the server returns the whole kept batch.
  static const double localNpcPresenceHalfSpanMeters = 300;

  /// Local pitched street camera.
  ///
  /// MapLibre **Native** (iOS/Android) hard-caps pitch at **60°**
  /// (`MAXIMUM_PITCH` / `MAXIMUM_TILT`). Values above 60 are clamped — we cannot
  /// match Mapbox / design mocks that use ~80–85° with a big sky band without
  /// forking MapLibre Native. Keep both at the engine max.
  static const double localPitch = 60;

  /// MapLibre camera pitch ceiling (Native engine max).
  static const double localMaxPitch = 60;

  /// Global flat top-down camera.
  static const double globalPitch = 0;

  /// Debounce before requesting WS presence list on bbox/zoom change.
  static const Duration viewportUsersDebounce = Duration(milliseconds: 350);

  /// Global map overview, pulled back so many countries stay in frame:
  /// half a step further out than the first 3.5, to show more countries.
  static const double worldZoom = 3.0;

  /// Wait this long after Global list enqueue for `global_map_users` before
  /// retrying once / clearing stuck [globalLoading].
  static const Duration globalPresenceResponseTimeout = Duration(seconds: 12);

  /// Repeat Global list requests inside this window with the bbox centre
  /// within [globalPresenceRefreshMinMoveMeters] are skipped (rung entry,
  /// resume and REST pushes otherwise re-ask for an identical set).
  static const Duration globalPresenceRefreshMinInterval = Duration(
    seconds: 25,
  );
  static const double globalPresenceRefreshMinMoveMeters = 1000;

  /// `map.view.keepalive` while the map is open and still. The server keeps
  /// an open view 120 s, so live posts and map refreshes keep arriving
  /// without a pan.
  static const Duration mapViewKeepaliveInterval = Duration(seconds: 60);

  /// Max automatic Global list retries after a response timeout.
  static const int globalPresenceMaxRetries = 1;

  /// Wait this long after Local list enqueue for both placement frames before
  /// clearing stuck [localLoading] and asking again (never drops rows).
  static const Duration localPresenceResponseTimeout = Duration(seconds: 12);

  /// Max automatic Local list retries after an incomplete reply.
  static const int localPresenceMaxRetries = 1;

  /// Half-span for Global WS presence bbox around the bbox centre.
  /// ±4500 km → ~9000 km across. At [worldZoom] a 390 px-wide phone shows
  /// ~3800 km side to side at the equator and about twice that top to
  /// bottom, so the box covers a phone screen with room to pan. (A tall
  /// tablet screen can still show past it at the top and bottom.)
  static const double worldPresenceHalfSpanMeters = 4_500_000;

  /// Fallback Local/Home zoom when map size is unknown.
  static const double localZoomFallback = 14.5;

  /// Earth circumference used for Web Mercator zoom math (meters).
  static const double _earthCircumferenceMeters = 40075016.686;

  /// Tile size assumed by MapLibre (CSS pixels).
  static const double _tileSize = 512;

  /// Derive MapLibre zoom so [viewportMeters] spans [mapSizePx] on the shorter axis.
  static double zoomForViewportMeters({
    required double latitudeDeg,
    required double mapSizePx,
    required double viewportMeters,
  }) {
    if (mapSizePx <= 0 || viewportMeters <= 0) {
      return localZoomFallback;
    }
    final latRad = latitudeDeg * math.pi / 180;
    final metersPerPixel = viewportMeters / mapSizePx;
    final zoom =
        math.log(
          (_earthCircumferenceMeters * math.cos(latRad)) /
              (_tileSize * metersPerPixel),
        ) /
        math.ln2;
    return zoom.clamp(1.0, 20.0);
  }

  static double localZoom({
    required double latitudeDeg,
    required double mapSizePx,
  }) {
    return zoomForViewportMeters(
      latitudeDeg: latitudeDeg,
      mapSizePx: mapSizePx,
      viewportMeters: localViewportMeters,
    );
  }

  /// Build n/e/w/s bbox (degrees) for a square-ish box of [halfSpanMeters]
  /// around [lat]/[lng].
  ///
  /// Clamped to real coordinates: the World box (3000 km) near a pole ran past
  /// 90° latitude and wrapped longitude, and the server failed the request.
  static ({double n, double e, double w, double s}) bboxAround({
    required double lat,
    required double lng,
    double halfSpanMeters = localViewportMeters / 2,
  }) {
    final latRad = lat * math.pi / 180;
    final dLat = halfSpanMeters / 111320.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);
    final dLng = halfSpanMeters / (111320.0 * cosLat);
    final n = (lat + dLat).clamp(-90.0, 90.0);
    final s = (lat - dLat).clamp(-90.0, 90.0);
    if (dLng >= 180) {
      return (n: n, s: s, e: 180.0, w: -180.0);
    }
    return (
      n: n,
      s: s,
      e: (lng + dLng).clamp(-180.0, 180.0),
      w: (lng - dLng).clamp(-180.0, 180.0),
    );
  }

  /// Convert internal n/e/w/s bbox to API viewport (min/max Lat/Lng + zoom).
  static Map<String, double> viewportFromBbox({
    required double n,
    required double e,
    required double w,
    required double s,
    required double zoom,
  }) {
    return {'minLat': s, 'minLng': w, 'maxLat': n, 'maxLng': e, 'zoom': zoom};
  }
}
