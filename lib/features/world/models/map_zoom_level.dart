/// Discrete map camera zoom levels on the Home map surface.
///
/// Pinch ladder (zoom in ← → zoom out):
/// [local] (~400 m, pitched) ↔ [global] (overview, flat).
enum MapZoomLevel {
  /// Near street framing (~400 m, pitched); Talk to Noa + bubble chrome when enabled.
  local,

  /// Country / world overview; cluster-sized markers; flat top-down.
  global,
}

extension MapZoomLevelX on MapZoomLevel {
  /// Pinch out ladder: Local → Global (farther out).
  MapZoomLevel get pinchOut {
    switch (this) {
      case MapZoomLevel.local:
        return MapZoomLevel.global;
      case MapZoomLevel.global:
        return MapZoomLevel.global;
    }
  }

  /// Pinch in ladder: Global → Local (closer in).
  MapZoomLevel get pinchIn {
    switch (this) {
      case MapZoomLevel.global:
        return MapZoomLevel.local;
      case MapZoomLevel.local:
        return MapZoomLevel.local;
    }
  }

  /// Map chrome (collapsed bubble + Talk to Noa) is always on Local only.
  /// [mapHomeChromeProvider] mirrors this rung (off on Global).
  /// Chrome must not change pin layout or avatar size.
  bool get allowsMapChrome => this == MapZoomLevel.local;
}
