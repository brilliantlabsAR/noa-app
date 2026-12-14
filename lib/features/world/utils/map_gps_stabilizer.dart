import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';

/// Accuracy-aware GPS hold for the Local self pin / camera.
abstract final class MapGpsStabilizer {
  MapGpsStabilizer._();

  /// Whether [lat]/[lng] should replace the painted pin.
  ///
  /// Heading must never be a reason to accept — GPS course jitters while
  /// sitting still and would otherwise drag the pin around.
  static bool shouldAcceptFix({
    required double? lastLat,
    required double? lastLng,
    required double lastAccuracyMeters,
    required double lat,
    required double lng,
    required double accuracyMeters,
    required double speedMps,
  }) {
    if (lastLat == null || lastLng == null) {
      return true;
    }
    // Persisted seed has no accuracy — take the first live fix.
    if (lastAccuracyMeters <= 0) {
      return true;
    }

    final distance = Geolocator.distanceBetween(lastLat, lastLng, lat, lng);
    final accuracy = accuracyMeters > 0
        ? accuracyMeters
        : MapMotionConstants.unknownAccuracyMeters;
    final lastAccuracy = lastAccuracyMeters > 0
        ? lastAccuracyMeters
        : MapMotionConstants.unknownAccuracyMeters;

    if (accuracy > MapMotionConstants.maxUsefulAccuracyMeters &&
        lastAccuracy <= MapMotionConstants.maxUsefulAccuracyMeters &&
        distance < lastAccuracy) {
      return false;
    }

    final walking = speedMps >= MapMotionConstants.walkingSpeedMps;
    if (!walking) {
      final hold = math.max(
        MapMotionConstants.stationaryMinMoveMeters,
        accuracy,
      );
      return distance >= hold;
    }

    if (distance < lastAccuracy && accuracy >= lastAccuracy) {
      return false;
    }

    final gate = math.max(
      MapMotionConstants.walkingMinMoveMeters,
      accuracy * 0.6,
    );
    return distance >= gate;
  }

  static ({double lat, double lng}) blendToward({
    required double lastLat,
    required double lastLng,
    required double lat,
    required double lng,
    required double distanceMeters,
    double alpha = MapMotionConstants.positionBlendAlpha,
  }) {
    if (distanceMeters >= MapMotionConstants.blendMaxJumpMeters) {
      return (lat: lat, lng: lng);
    }
    return (
      lat: lastLat + (lat - lastLat) * alpha,
      lng: lastLng + (lng - lastLng) * alpha,
    );
  }
}
