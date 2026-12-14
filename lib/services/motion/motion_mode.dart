/// Shared motion classification for walk-gated map + location pushes.
///
/// Android: Google Play services Activity Recognition via
/// activity_recognition_flutter. iOS: CMMotionActivityManager via the same
/// plugin.
enum MotionMode {
  /// Walking or on foot — allow live map follow + backend pushes.
  walking,

  /// Stationary — allow map follow; pushes only on meaningful move.
  still,

  /// Running — treat like walking for map/NPC (on foot).
  running,

  /// Bicycle — freeze map + stop live pushes.
  cycling,

  /// Car / transit — freeze map + stop live pushes.
  vehicle,

  /// Unknown / unavailable — fall back to GPS speed heuristics.
  unknown,
}

extension MotionModeX on MotionMode {
  /// True when live map recenter + walk-gated location pushes are allowed.
  bool get allowsLiveLocation {
    switch (this) {
      case MotionMode.walking:
      case MotionMode.still:
      case MotionMode.running:
        return true;
      case MotionMode.cycling:
      case MotionMode.vehicle:
      case MotionMode.unknown:
        return false;
    }
  }

  /// True when the map should freeze and show the motion banner.
  bool get freezesMap {
    switch (this) {
      case MotionMode.cycling:
      case MotionMode.vehicle:
        return true;
      case MotionMode.walking:
      case MotionMode.still:
      case MotionMode.running:
      case MotionMode.unknown:
        return false;
    }
  }

  String get bannerTitle {
    switch (this) {
      case MotionMode.cycling:
        return 'Riding';
      case MotionMode.vehicle:
        return 'Driving';
      case MotionMode.walking:
      case MotionMode.still:
      case MotionMode.running:
      case MotionMode.unknown:
        return '';
    }
  }

  String get bannerMessage {
    switch (this) {
      case MotionMode.cycling:
        return 'Stop for better accuracy';
      case MotionMode.vehicle:
        return 'Stop to meet nearby friends';
      case MotionMode.walking:
      case MotionMode.still:
      case MotionMode.running:
      case MotionMode.unknown:
        return '';
    }
  }
}
