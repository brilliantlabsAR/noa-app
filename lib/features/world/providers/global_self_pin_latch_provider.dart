import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';

/// Latched Global self coords — walking GPS must not nudge the world pin.
class GlobalSelfPinLatch extends Notifier<({double lat, double lng})?> {
  @override
  ({double lat, double lng})? build() {
    ref.listen<MapZoomLevel>(mapZoomLevelNotifierProvider, (prev, next) {
      if (next == MapZoomLevel.global) {
        // Re-latch when entering Global (or first time while already Global).
        _captureFromGps();
      } else if (prev == MapZoomLevel.global) {
        // Drop latch off Global so the next entry re-reads GPS.
        state = null;
      }
    });

    // First GPS fix while on Global with empty latch (late permission / cold start).
    ref.listen(mapUserLocationNotifierProvider, (_, next) {
      if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
        return;
      }
      // Always fill empty latch; do not chase walking updates once set.
      if (state != null) {
        return;
      }
      final pos =
          next.value ??
          ref.read(mapUserLocationNotifierProvider.notifier).lastWalkFix;
      if (pos == null) {
        return;
      }
      state = (lat: pos.latitude, lng: pos.longitude);
    });

    final zoom = ref.read(mapZoomLevelNotifierProvider);
    if (zoom == MapZoomLevel.global) {
      return _readGps();
    }
    return null;
  }

  ({double lat, double lng})? _readGps() {
    final locState = ref.read(mapUserLocationNotifierProvider);
    final pos =
        locState.value ??
        ref.read(mapUserLocationNotifierProvider.notifier).lastWalkFix;
    if (pos == null) {
      return null;
    }
    return (lat: pos.latitude, lng: pos.longitude);
  }

  void _captureFromGps() {
    final next = _readGps();
    if (next != null) {
      state = next;
    }
  }

  /// Force a latch from the best available GPS (viewport paint fallback).
  void ensureLatched() {
    if (state != null) {
      return;
    }
    _captureFromGps();
  }
}

final globalSelfPinLatchProvider =
    NotifierProvider<GlobalSelfPinLatch, ({double lat, double lng})?>(
      GlobalSelfPinLatch.new,
    );
