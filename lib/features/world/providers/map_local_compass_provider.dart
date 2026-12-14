import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/services/device_heading_channel.dart';
import 'package:noa/features/world/utils/map_compass_stabilizer.dart';

final _log = Logger('MapLocalCompass');

/// Home map surface is on-screen (not MiniApp / offstage shared map).
///
/// [WorldPage] updates this from the shell PageController. Default false so
/// sensors never start until Home is confirmed visible.
class MapHomeSurfaceActiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool active) {
    if (state == active) {
      return;
    }
    state = active;
  }
}

final mapHomeSurfaceActiveProvider =
    NotifierProvider<MapHomeSurfaceActiveNotifier, bool>(
      MapHomeSurfaceActiveNotifier.new,
    );

/// Live device heading for the Local map bearing — always on.
///
/// Source is the OS-fused compass from [DeviceHeadingChannel] (iOS
/// `CLHeading`, Android `ROTATION_VECTOR` corrected to true north), stabilised by [MapCompassStabilizer]. Null until the
/// first accepted sample, or after a sensor fault, so GPS course can serve as
/// the fallback while moving.
///
/// The stream runs only when every gate passes: app foreground, Home map
/// surface active, Local zoom, onboarding finished. A missing sensor or a
/// stream error backs off and retries instead of disabling the compass for
/// the session.
class MapLocalCompassNotifier extends Notifier<double?> {
  StreamSubscription<DeviceHeadingSample>? _sub;
  Timer? _noSampleWatchdog;
  Timer? _retryTimer;
  bool _sampleSeen = false;
  bool _loggedFirstHeading = false;
  DateTime? _lastInfoLogAt;

  final _stabilizer = MapCompassStabilizer(
    maxAccuracyDeg: MapMotionConstants.compassMaxAccuracyDeg,
    alphaMin: MapMotionConstants.compassAlphaMin,
    alphaTracking: MapMotionConstants.compassAlphaTracking,
    alphaMax: MapMotionConstants.compassAlphaMax,
    alphaFullDeltaDeg: MapMotionConstants.compassAlphaFullDeltaDeg,
    enterDeadbandDeg: MapMotionConstants.compassDeadbandEnterDeg,
    exitDeadbandDeg: MapMotionConstants.compassDeadbandExitDeg,
    emitInterval: MapMotionConstants.compassEmitInterval,
  );

  static const _infoLogInterval = Duration(seconds: 5);

  @override
  double? build() {
    ref.listen<MapZoomLevel>(mapZoomLevelNotifierProvider, (prev, next) {
      _syncSubscription();
    });
    ref.listen<bool>(mapHomeSurfaceActiveProvider, (prev, next) {
      _syncSubscription();
    });
    ref.listen<bool>(appStateManagerProvider.select((s) => s.isForeground), (
      prev,
      next,
    ) {
      _syncSubscription();
    });
    ref.listen(profileProvider, (prev, next) {
      _syncSubscription();
    });
    ref.onDispose(() {
      _retryTimer?.cancel();
      _stop();
    });
    _syncSubscription();
    return null;
  }

  bool get _shouldRun {
    if (_retryTimer != null) {
      return false;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null || !profile.isUserOnboarded) {
      return false;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return false;
    }
    if (!ref.read(mapHomeSurfaceActiveProvider)) {
      return false;
    }
    if (!ref.read(appStateManagerProvider).isForeground) {
      return false;
    }
    return true;
  }

  void _syncSubscription() {
    if (!ref.mounted) {
      return;
    }
    if (_shouldRun) {
      _start();
    } else {
      _stop();
    }
  }

  void _start() {
    if (_sub != null) {
      return;
    }
    final events = DeviceHeadingChannel.events();
    if (events == null) {
      _scheduleRetry('compass stream unavailable');
      return;
    }
    _sampleSeen = false;
    _sub = events.listen(
      _onEvent,
      onError: (Object e, StackTrace st) {
        _log.warning('[MAP_COMPASS] stream error: $e', e, st);
        _scheduleRetry('stream error');
      },
      cancelOnError: true,
    );
    _noSampleWatchdog?.cancel();
    _noSampleWatchdog = Timer(MapMotionConstants.compassNoSampleTimeout, () {
      if (_sampleSeen) {
        return;
      }
      _scheduleRetry('no samples — device may lack a magnetometer');
    });
    _log.info('[MAP_COMPASS] Heading stream started');
  }

  void _stop() {
    final hadSub = _sub != null;
    _noSampleWatchdog?.cancel();
    _noSampleWatchdog = null;
    unawaited(_sub?.cancel());
    _sub = null;
    // Start fresh after a gap so a stale bearing is never eased toward.
    _stabilizer.reset();
    _loggedFirstHeading = false;
    _lastInfoLogAt = null;
    if (hadSub) {
      _log.info('[MAP_COMPASS] Heading stream stopped');
    }
  }

  void _scheduleRetry(String reason) {
    _stop();
    if (!ref.mounted) {
      return;
    }
    state = null;
    _log.warning(
      '[MAP_COMPASS] $reason — north-up / GPS course for '
      '${MapMotionConstants.compassRetryAfterFault.inSeconds}s',
    );
    _retryTimer?.cancel();
    _retryTimer = Timer(MapMotionConstants.compassRetryAfterFault, () {
      _retryTimer = null;
      _syncSubscription();
    });
  }

  void _onEvent(DeviceHeadingSample event) {
    if (!ref.mounted || !_shouldRun) {
      return;
    }
    final heading = event.heading;
    _sampleSeen = true;
    final now = DateTime.now();
    final next = _stabilizer.update(
      headingDeg: heading,
      accuracyDeg: event.accuracy,
      now: now,
    );
    if (next == null) {
      return;
    }
    state = next;

    if (!_loggedFirstHeading) {
      _loggedFirstHeading = true;
      _lastInfoLogAt = now;
      _log.info(
        '[MAP_COMPASS] Heading live deg=${next.toStringAsFixed(1)} '
        'accuracy=${event.accuracy?.toStringAsFixed(0) ?? "?"}',
      );
      return;
    }
    final lastLog = _lastInfoLogAt;
    if (lastLog == null || now.difference(lastLog) >= _infoLogInterval) {
      _lastInfoLogAt = now;
      _log.fine('[MAP_COMPASS] heading=${next.toStringAsFixed(1)}°');
    }
  }
}

final mapLocalCompassProvider =
    NotifierProvider<MapLocalCompassNotifier, double?>(
      MapLocalCompassNotifier.new,
    );
