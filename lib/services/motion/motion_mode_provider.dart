import 'dart:async';
import 'dart:io';

import 'package:activity_recognition_flutter/activity_recognition_flutter.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/services/motion/motion_activity_gate.dart';
import 'package:noa/services/motion/motion_mode.dart';
import 'package:noa/services/motion/motion_speed_classifier.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'motion_mode_provider.g.dart';

final _log = Logger('MotionModeNotifier');

/// Walk-gate from Google Play services Activity Recognition (Android) /
/// `CMMotionActivityManager` (iOS) through activity_recognition_flutter.
@Riverpod(keepAlive: true)
class MotionModeNotifier extends _$MotionModeNotifier {
  StreamSubscription<ActivityEvent>? _sub;
  final _recognition = ActivityRecognition();
  final _gate = MotionActivityGate(
    confidentDwell: _confidentDwell,
    confidentHits: _confidentHits,
  );
  final _speedClassifier = MotionSpeedClassifier(
    dwell: _confidentDwell,
    hitsNeeded: _confidentHits,
  );

  static const Duration _confidentDwell = Duration(milliseconds: 800);
  static const int _confidentHits = 2;

  /// At most one OS motion prompt per session (in-context, from the map).
  bool _permissionRequested = false;

  /// Android: Physical activity (`ACTIVITY_RECOGNITION`; granted below
  /// Android 10). iOS: Motion & Fitness (`CMMotionActivityManager`).
  static Permission get _permission =>
      Platform.isIOS ? Permission.sensors : Permission.activityRecognition;

  /// Pending re-attach after the foreground service stopped (Android).
  Timer? _reattachTimer;

  /// The service engine is destroyed shortly after the service reports
  /// stopped; re-register only after its plugin detach has run.
  static const Duration _reattachDelay = Duration(seconds: 2);

  @override
  MotionMode build() {
    StreamSubscription<void>? serviceStopSub;
    if (Platform.isAndroid) {
      serviceStopSub = foregroundServiceStopped.listen(
        (_) => _scheduleReattach(),
      );
    }
    ref.onDispose(() {
      _reattachTimer?.cancel();
      _reattachTimer = null;
      unawaited(serviceStopSub?.cancel());
      unawaited(_sub?.cancel());
      _sub = null;
    });
    unawaited(_startIfAlreadyPermitted());
    return MotionMode.unknown;
  }

  /// Attach the activity stream only when permission is already granted —
  /// never prompts at boot. In-context prompting happens via
  /// [ensurePermissionAndStart] when the map first needs classification.
  Future<void> _startIfAlreadyPermitted() async {
    try {
      final status = await _permission.status;
      if (!status.isGranted) {
        _log.fine('[MOTION] Permission not granted yet — deferring to map');
        return;
      }
      await _attachStream();
    } catch (e, st) {
      _log.fine('[MOTION] Start failed: $e', e, st);
    }
  }

  /// In-context activation: call when the map first needs motion
  /// classification (location already granted). Requests the OS permission at
  /// most once per session; no-op when already streaming or denied forever.
  Future<void> ensurePermissionAndStart() async {
    if (_sub != null) {
      return;
    }
    try {
      var status = await _permission.status;
      if (status.isPermanentlyDenied || status.isRestricted) {
        _log.info('[MOTION] Activity permission permanently denied');
        return;
      }
      if (!status.isGranted) {
        if (_permissionRequested) {
          return;
        }
        _permissionRequested = true;
        status = await _permission.request();
      }
      if (!status.isGranted) {
        _log.info('[MOTION] Activity permission not granted');
        return;
      }
      await _attachStream();
    } catch (e, st) {
      _log.fine('[MOTION] Start failed: $e', e, st);
    }
  }

  /// Android: the foreground service's own Flutter engine detaches
  /// activity_recognition_flutter when it is destroyed, and that detach
  /// removes the activity updates this engine registered (one shared
  /// PendingIntent). The Dart stream stays open but goes quiet, and the GPS
  /// speed fallback only runs with no stream, so re-attach to register again.
  void _scheduleReattach() {
    if (_sub == null) {
      return;
    }
    _reattachTimer?.cancel();
    _reattachTimer = Timer(_reattachDelay, () {
      _reattachTimer = null;
      if (_sub == null) {
        return;
      }
      _log.info('[MOTION] Foreground service stopped — re-attaching stream');
      unawaited(
        _attachStream().catchError((Object e, StackTrace st) {
          _log.fine('[MOTION] Re-attach failed: $e', e, st);
        }),
      );
    });
  }

  Future<void> _attachStream() async {
    await _sub?.cancel();
    _sub = null;
    _gate.reset();
    _speedClassifier.reset();
    late final StreamSubscription<ActivityEvent> sub;
    sub = _recognition
        // Our own foreground service already keeps the app alive with Halo.
        .activityStream(runForegroundService: false)
        .listen(
          _onActivity,
          onError: (Object e, StackTrace st) {
            _log.fine('[MOTION] Stream error: $e', e, st);
          },
          // iOS ends the stream on phones without motion activity: hand
          // classification back to the GPS speed fallback.
          onDone: () {
            if (identical(_sub, sub)) {
              _sub = null;
              _log.info('[MOTION] Activity stream ended — GPS speed fallback');
            }
          },
        );
    _sub = sub;
  }

  void _onActivity(ActivityEvent activity) {
    final next = motionModeForActivityType(activity.type);
    if (next == null) {
      return;
    }
    final publish = _gate.update(
      current: state,
      next: next,
      now: DateTime.now(),
    );
    if (publish == null) {
      return;
    }
    _log.info('[MOTION] ${state.name} → ${publish.name} (${activity.type})');
    state = publish;
  }

  /// GPS speed fallback (m/s). Leaves `unknown` immediately; once the mode is
  /// confident it only re-evaluates while no activity stream is attached,
  /// with dwell so a single GPS spike cannot flip it.
  void applySpeedFallback(double speedMps) {
    if (speedMps < 0) {
      return;
    }
    final MotionMode? next;
    if (state == MotionMode.unknown) {
      next = MotionSpeedClassifier.classify(speedMps);
    } else if (_sub == null) {
      next = _speedClassifier.update(
        current: state,
        speedMps: speedMps,
        now: DateTime.now(),
      );
    } else {
      return;
    }
    if (next == null || next == state) {
      return;
    }
    _log.info('[MOTION] ${state.name} → ${next.name} (speed fallback)');
    state = next;
    _gate.reset();
  }
}

@riverpod
bool motionAllowsLiveLocation(Ref ref) {
  final mode = ref.watch(motionModeNotifierProvider);
  // Unknown: allow live location so map still works before first activity event.
  if (mode == MotionMode.unknown) {
    return true;
  }
  return mode.allowsLiveLocation;
}

@riverpod
bool motionFreezesMap(Ref ref) {
  return ref.watch(motionModeNotifierProvider).freezesMap;
}
