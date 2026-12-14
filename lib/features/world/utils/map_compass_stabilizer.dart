import 'package:noa/features/world/utils/map_compass_heading.dart';

/// Turns raw OS compass samples into a camera-ready bearing.
///
/// Three stages, all on the shortest arc:
/// 1. Accuracy gate — samples the platform flags as unreliable are dropped.
/// 2. Adaptive EMA — at rest small deltas (hand jitter) are smoothed hard
///    ([alphaMin]); while tracking a turn the floor rises to [alphaTracking]
///    so the bearing converges in well under a second; large deltas use
///    [alphaMax] immediately.
/// 3. Deadband with hysteresis — the camera does not move until the smoothed
///    heading drifts [enterDeadbandDeg] from what is painted, then tracks
///    until it has converged on the raw heading within [exitDeadbandDeg] and
///    emits that final value, so a turn lands on target instead of stopping
///    short. A noisy sensor's raw heading may never sit inside that band;
///    staying within [settleBandDeg] of it for [settleAfter] also settles,
///    so the camera does not chase noise forever. Emits are rate-limited to
///    [emitInterval].
class MapCompassStabilizer {
  MapCompassStabilizer({
    required this.maxAccuracyDeg,
    required this.alphaMin,
    required this.alphaTracking,
    required this.alphaMax,
    required this.alphaFullDeltaDeg,
    required this.enterDeadbandDeg,
    required this.exitDeadbandDeg,
    required this.emitInterval,
    this.settleBandDeg = 6,
    this.settleAfter = const Duration(seconds: 1),
  });

  final double maxAccuracyDeg;
  final double alphaMin;
  final double alphaTracking;
  final double alphaMax;
  final double alphaFullDeltaDeg;
  final double enterDeadbandDeg;
  final double exitDeadbandDeg;
  final Duration emitInterval;
  final double settleBandDeg;
  final Duration settleAfter;

  double? _smoothed;
  DateTime? _nearSince;
  double? _emitted;
  DateTime? _lastEmitAt;
  bool _tracking = false;

  /// Smoothed heading, whether or not it has been emitted yet.
  double? get smoothed => _smoothed;

  /// Bearing to publish, or null to hold the current one.
  double? update({
    required double headingDeg,
    required double? accuracyDeg,
    required DateTime now,
  }) {
    if (headingDeg.isNaN) {
      return null;
    }
    if (accuracyDeg != null &&
        (accuracyDeg.isNaN ||
            accuracyDeg < 0 ||
            accuracyDeg > maxAccuracyDeg)) {
      return null;
    }

    final sample = ((headingDeg % 360) + 360) % 360;
    final prev = _smoothed;
    if (prev == null) {
      _smoothed = sample;
      _emitted = sample;
      _lastEmitAt = now;
      return sample;
    }

    final delta = mapCompassShortestDeltaDeg(prev, sample);
    final alphaFloor = _tracking ? alphaTracking : alphaMin;
    final alpha = (delta.abs() / alphaFullDeltaDeg).clamp(alphaFloor, alphaMax);
    final next = (prev + alpha * delta + 360) % 360;
    _smoothed = next;

    final pending = mapCompassShortestDeltaDeg(_emitted!, next).abs();
    if (!_tracking) {
      if (pending < enterDeadbandDeg) {
        return null;
      }
      _tracking = true;
      _nearSince = null;
    } else {
      final residual = mapCompassShortestDeltaDeg(next, sample).abs();
      if (pending < exitDeadbandDeg && residual < exitDeadbandDeg) {
        // Converged — land exactly where the sensor says and go quiet.
        return _settle(next, now);
      }
      // A noisy sensor (Android often reports ±15°) keeps the raw heading
      // jumping a few degrees, so it never gets inside the exit band: near
      // enough for long enough counts as settled.
      if (residual < settleBandDeg) {
        final since = _nearSince ??= now;
        if (now.difference(since) >= settleAfter) {
          return _settle(next, now);
        }
      } else {
        _nearSince = null;
      }
    }

    final lastAt = _lastEmitAt;
    if (lastAt != null && now.difference(lastAt) < emitInterval) {
      return null;
    }
    _emitted = next;
    _lastEmitAt = now;
    return next;
  }

  double _settle(double heading, DateTime now) {
    _tracking = false;
    _nearSince = null;
    _emitted = heading;
    _lastEmitAt = now;
    return heading;
  }

  void reset() {
    _nearSince = null;
    _smoothed = null;
    _emitted = null;
    _lastEmitAt = null;
    _tracking = false;
  }
}
