import 'package:activity_recognition_flutter/activity_recognition_flutter.dart';
import 'package:noa/services/motion/motion_mode.dart';

/// Our [MotionMode] for one detected activity, or null when the activity
/// says nothing about how the user is moving.
///
/// `ON_FOOT` (Android, walking or running not yet told apart) counts as
/// walking. `TILTING` (Android: the phone's angle changed, for example it was
/// picked up) is ignored so it cannot unfreeze the map in a car.
MotionMode? motionModeForActivityType(ActivityType type) {
  switch (type) {
    case ActivityType.WALKING:
    case ActivityType.ON_FOOT:
      return MotionMode.walking;
    case ActivityType.RUNNING:
      return MotionMode.running;
    case ActivityType.STILL:
      return MotionMode.still;
    case ActivityType.ON_BICYCLE:
      return MotionMode.cycling;
    case ActivityType.IN_VEHICLE:
      return MotionMode.vehicle;
    case ActivityType.UNKNOWN:
      return MotionMode.unknown;
    case ActivityType.TILTING:
      return null;
  }
}

/// Debounces activity detections before the mode changes.
///
/// A new mode is published after [confidentHits] detections in a row spanning
/// at least [confidentDwell]; dropping from a confident mode to unknown needs
/// [unknownHits] over [unknownDwell], so a brief UNKNOWN is ignored.
///
/// Android delivers one detection about every 5 s, so there the hit counts
/// set the pace: about 5 s to change mode and 10 s to drop to unknown. iOS
/// delivers on each change, so the dwell times matter there.
class MotionActivityGate {
  MotionActivityGate({
    this.confidentDwell = const Duration(milliseconds: 800),
    this.confidentHits = 2,
    this.unknownDwell = const Duration(seconds: 3),
    this.unknownHits = 3,
  });

  final Duration confidentDwell;
  final int confidentHits;
  final Duration unknownDwell;
  final int unknownHits;

  MotionMode? _pendingMode;
  DateTime? _pendingSince;
  int _pendingHits = 0;

  /// Mode to publish now, or null to hold [current].
  MotionMode? update({
    required MotionMode current,
    required MotionMode next,
    required DateTime now,
  }) {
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

    final leavingUnknown = current == MotionMode.unknown;
    final enteringUnknown = next == MotionMode.unknown;
    final slow = enteringUnknown && !leavingUnknown;
    final dwell = slow ? unknownDwell : confidentDwell;
    final hitsNeeded = slow ? unknownHits : confidentHits;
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
