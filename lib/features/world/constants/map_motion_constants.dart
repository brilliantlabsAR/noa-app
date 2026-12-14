import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';

/// Local map GPS + compass hold so sitting still does not twitch the camera.
abstract final class MapMotionConstants {
  MapMotionConstants._();

  /// Treat as walking/running — tighter GPS gate.
  static const double walkingSpeedMps = 0.8;

  /// GPS course (not magnetometer) is only a compass fallback above this speed.
  static const double gpsCourseMinSpeedMps = 1.2;

  /// Minimum pin move while walking.
  static const double walkingMinMoveMeters = 12;

  /// Sitting / standing: ignore urban GPS jumps inside this hold.
  static const double stationaryMinMoveMeters = 40;

  /// Fixes worse than this are not useful for Local (~160 m viewport).
  static const double maxUsefulAccuracyMeters = 80;

  /// When the platform omits accuracy, assume city-canyon noise.
  static const double unknownAccuracyMeters = 25;

  /// Blend accepted jumps under this distance so the pin eases, not teleports.
  static const double blendMaxJumpMeters = 80;

  static const double positionBlendAlpha = 0.4;

  /// Recenter the Local camera only after the pin actually moved.
  static const double cameraRecenterMeters = 12;

  // ── OS compass → Local bearing (see MapCompassStabilizer) ──

  /// Drop samples the platform flags less accurate than this (iOS real,
  /// Android 15/30/45 by sensor status).
  static const double compassMaxAccuracyDeg = 45;

  /// EMA weight for tiny deltas at rest (hand jitter), while tracking a turn,
  /// and for a full turn. Tracking follows the sensor closely: the camera's
  /// own easing (MapBearingFollower) smooths the turn, and a second heavy
  /// smoothing here only added lag (the map kept turning after the phone
  /// stopped, and was late to reverse).
  static const double compassAlphaMin = 0.08;
  static const double compassAlphaTracking = 0.7;
  static const double compassAlphaMax = 0.9;

  /// Delta at which the EMA reaches [compassAlphaMax].
  static const double compassAlphaFullDeltaDeg = 60;

  /// Camera stays put until the heading drifts this far, then tracks it down
  /// to the exit band so a turn settles on target.
  static const double compassDeadbandEnterDeg = 3;
  static const double compassDeadbandExitDeg = 0.5;

  static const Duration compassEmitInterval = Duration(milliseconds: 33);

  /// No sample after start → treat as missing sensor and back off.
  static const Duration compassNoSampleTimeout = Duration(seconds: 6);
  static const Duration compassRetryAfterFault = Duration(seconds: 45);

  /// GPS-course fallback step clamp (compass path is pre-stabilised).
  static const double compassMaxStepDeg = 28;

  static const Duration bearingThrottle = Duration(milliseconds: 50);

  /// Local framing: the 240px self sprite is vertically centred (feet at
  /// 50% + half sprite). MapLibre top padding T puts the GPS point at
  /// h/2 + T/2, so this is 2 × [AvatarMapLayoutConstants.homeFeetBelowCenter].
  static const double localCameraTopPaddingPx =
      AvatarMapLayoutConstants.homeFeetBelowCenter * 2;

  // ── Local peer perspective (see WorldMarkerMetrics.avatarSize) ──

  /// Bearing-follow puts the heading at the top of the pitched map, so screen
  /// height depends only on how far a peer is *ahead* along the heading
  /// (sideways offset does not move it up or down). Peers level with or
  /// behind the viewer sit at the bottom and draw at [perspectiveNearScale];
  /// size shrinks linearly to [perspectiveFarScale] at [perspectiveFarMeters]
  /// ahead. Self and the selected bump are not affected.
  static const double perspectiveNearScale = 1.0;
  static const double perspectiveFarScale = 0.45;

  /// Half the Local viewport: the backend places NPCs inside ±80 m, so the
  /// full size range is used by pins that can actually appear.
  static const double perspectiveFarMeters = 80;

  /// Bearing bucket (deg) that republishes Local peer sizes on turn.
  static const double perspectiveBearingBucketDeg = 10;

  /// Viewer position buckets per degree (~12 m) that republish sizes while
  /// walking; distance now matters, so coarser buckets would lag visibly.
  static const double perspectiveViewerBucketsPerDeg = 9000;
  static const double bearingMinDeltaDeg = 0.8;
  static const double bearingFollowAlpha = 0.55;
  static const Duration bearingCameraDuration = Duration(milliseconds: 100);

  /// Map pin stream — `high` not `bestForNavigation` (that mode is jumpy).
  static LocationSettings get mapPinLocationSettings {
    const accuracy = LocationAccuracy.high;
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: accuracy,
        intervalDuration: const Duration(seconds: 1),
        distanceFilter: 0,
      );
    }
    return AppleSettings(
      accuracy: accuracy,
      distanceFilter: 0,
      pauseLocationUpdatesAutomatically: false,
      activityType: ActivityType.fitness,
      allowBackgroundLocationUpdates: false,
      showBackgroundLocationIndicator: false,
    );
  }
}
