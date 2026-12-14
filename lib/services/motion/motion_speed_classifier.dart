import 'package:noa/services/motion/motion_mode.dart';

/// GPS-speed motion classification with dwell so jitter cannot flip the mode.
///
/// Used when Activity Recognition is unavailable; mirrors the activity-stream
/// hysteresis in [MotionModeNotifier].
class MotionSpeedClassifier {
  MotionSpeedClassifier({
    this.dwell = const Duration(milliseconds: 800),
    this.hitsNeeded = 2,
  });

  final Duration dwell;
  final int hitsNeeded;

  MotionMode? _pendingMode;
  DateTime? _pendingSince;
  int _pendingHits = 0;

  /// Walking / still typically < ~2.5 m/s; cycling ~3–8; vehicle higher.
  static MotionMode classify(double speedMps) {
    if (speedMps < 2.5) {
      return speedMps < 0.4 ? MotionMode.still : MotionMode.walking;
    }
    if (speedMps < 8.0) {
      return MotionMode.cycling;
    }
    return MotionMode.vehicle;
  }

  /// Mode to publish after sustained evidence, or `null` to hold [current].
  MotionMode? update({
    required MotionMode current,
    required double speedMps,
    required DateTime now,
  }) {
    if (speedMps < 0) {
      return null;
    }
    final next = classify(speedMps);
    if (next == current) {
      reset();
      return null;
    }
    if (_pendingMode != next) {
      _pendingMode = next;
      _pendingSince = now;
      _pendingHits = 1;
    } else {
      _pendingHits++;
    }
    final elapsed = now.difference(_pendingSince ?? now);
    if (_pendingHits < hitsNeeded || elapsed < dwell) {
      return null;
    }
    reset();
    return next;
  }

  void reset() {
    _pendingMode = null;
    _pendingSince = null;
    _pendingHits = 0;
  }
}
