import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';

/// Last known MapLibre camera zoom (WorldPage writes on camera moves).
class MapCameraZoomNotifier extends Notifier<double> {
  @override
  double build() => MapViewportConstants.localZoomFallback;

  void setZoom(double zoom) {
    final clamped = zoom.clamp(1.0, 20.0);
    if ((state - clamped).abs() < 0.01) {
      return;
    }
    state = clamped;
  }
}

final mapCameraZoomProvider = NotifierProvider<MapCameraZoomNotifier, double>(
  MapCameraZoomNotifier.new,
);
