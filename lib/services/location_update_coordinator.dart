import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/location_consent.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';
import 'package:noa/services/motion/motion_mode.dart';
import 'package:noa/services/motion/motion_mode_provider.dart';
import 'package:noa/services/realtime/map_realtime_transport.dart';

final _log = Logger('LocationUpdateCoordinator');

/// Central location loop while logged in:
/// - LiveKit `user_location` every [LocationConstants.updateInterval] when Noa
///   is connected (plus movement / retry rules). Continues during ride/drive.
/// - REST `PUT /api/user/location/` on a slower [LocationConstants.restUpdateInterval]
///   — paused while [motionFreezesMapProvider] (ride/drive).
/// - Map `update.user.location` on [LocationConstants.mapWsThresholdMeters]
///   (WS when authenticated, else HTTP `/api/game/map/location/`) — paused
///   while map is motion-frozen; LiveKit unchanged.
///
/// Nothing is sent unless [LocationConsent.granted]. The consent itself is
/// the LiveKit participant attribute `location_consent`, set on room join
/// and whenever it changes (tick, resume, location services toggle).
///
/// Friend visibility is controlled separately by profile `locationEnabled`
/// (backend).
class LocationUpdateCoordinator extends Notifier<void>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _tickInFlight = false;
  bool _backgrounded = false;

  Position? _lastRestPosition;
  DateTime? _lastRestPushedAt;
  bool _restOk = false;

  Position? _lastLiveKitPosition;
  bool _liveKitOk = false;

  Position? _lastMapWsPosition;
  bool _mapWsOk = false;

  /// Last value set on the current LiveKit room; null = not set in this room.
  LocationConsent? _publishedConsent;
  StreamSubscription<ServiceStatus>? _serviceStatusSub;

  @override
  void build() {
    ref.keepAlive();

    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _timer?.cancel();
      _timer = null;
      unawaited(_serviceStatusSub?.cancel());
      _serviceStatusSub = null;
    });

    // Location services toggled from the quick settings / control centre
    // without leaving the app: update the agent right away.
    try {
      _serviceStatusSub = Geolocator.getServiceStatusStream().listen(
        (_) => unawaited(_refreshConsent()),
        onError: (Object e) {
          _log.fine('[LOCATION] Service status stream error: $e');
        },
      );
    } catch (e) {
      _log.fine('[LOCATION] Service status stream unavailable: $e');
    }

    ref.listen(appStateManagerProvider.select((s) => s.isLoggedIn), (
      previous,
      loggedIn,
    ) {
      if (loggedIn) {
        _ensureTimerRunning();
      } else {
        _stopTimer();
        _resetPushState();
      }
    }, fireImmediately: true);

    ref.listen(liveKitControllerProvider.select((s) => s.roomStatus), (
      previous,
      next,
    ) {
      if (next == RoomConnectionStatus.connected &&
          previous != RoomConnectionStatus.connected) {
        _publishedConsent = null;
        // A new room has had no location yet: what the last room got must
        // not make a tick skip this one as "stationary since last push".
        _lastLiveKitPosition = null;
        _liveKitOk = false;
        unawaited(_onNoaConnected());
      } else if (next != RoomConnectionStatus.connected) {
        _publishedConsent = null;
      }
    });

    // The agent joins after the room connects (and again on a rejoin): a
    // location sent before it was there may never reach it, so send again
    // once it is in.
    ref.listen(liveKitControllerProvider.select((s) => s.agent?.participant), (
      previous,
      next,
    ) {
      if (next == null || identical(previous, next)) {
        return;
      }
      _publishedConsent = null;
      _lastLiveKitPosition = null;
      _liveKitOk = false;
      unawaited(_onNoaConnected());
    });

    ref.listen(motionModeNotifierProvider, (previous, next) {
      if (previous == null) {
        return;
      }
      // After ride/drive ends, push location + refresh nearby NPC scope.
      if (previous.freezesMap && !next.freezesMap) {
        _lastMapWsPosition = null;
        _lastRestPosition = null;
        unawaited(_runTick(force: true));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _backgrounded =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (!ref.read(appStateManagerProvider).isLoggedIn) {
      return;
    }
    // Keep the periodic timer while logged in; ticks use the cached fix only
    // while backgrounded (When-In-Use GPS cannot refresh there).
    _ensureTimerRunning();
    if (state == AppLifecycleState.resumed) {
      unawaited(_runTick(force: true));
    }
  }

  void _ensureTimerRunning() {
    if (_timer != null) {
      return;
    }
    _log.info(
      '[LOCATION] Starting coordinator '
      '(liveKit=${LocationConstants.updateInterval.inSeconds}s, '
      'rest=${LocationConstants.restUpdateInterval.inMinutes}m, '
      'mapWs=${LocationConstants.mapWsThresholdMeters}m)',
    );
    unawaited(_runTick(force: true));
    _timer = Timer.periodic(LocationConstants.updateInterval, (_) {
      unawaited(_runTick(force: false));
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _resetPushState() {
    _lastRestPosition = null;
    _lastRestPushedAt = null;
    _restOk = false;
    _lastLiveKitPosition = null;
    _liveKitOk = false;
    _lastMapWsPosition = null;
    _mapWsOk = false;
  }

  /// Immediate push — e.g. right after the user grants location permission.
  Future<void> pushNow() => _runTick(force: true);

  Future<void> _runTick({required bool force}) async {
    if (!ref.read(appStateManagerProvider).isLoggedIn) {
      return;
    }

    final consent = await _refreshConsent();
    if (_tickInFlight) {
      return;
    }
    if (!consent.isGranted) {
      _log.fine('[LOCATION] Consent ${consent.wireValue} — skipping tick');
      return;
    }

    _tickInFlight = true;
    try {
      final position = await _readPosition(force: force);
      if (position == null) {
        _log.fine('[LOCATION] Tick skip — nothing to publish');
        return;
      }

      // Keep map GPS in sync even when the map stream started before
      // permission was granted (first login → empty Global until reload).
      ref
          .read(mapUserLocationNotifierProvider.notifier)
          .applyExternalFix(position);

      // Speed fallback always; ride/drive freezes REST + map WS only.
      // LiveKit / RPC location continues unchanged.
      ref
          .read(motionModeNotifierProvider.notifier)
          .applySpeedFallback(position.speed);
      final freezesMap = ref.read(motionFreezesMapProvider);

      if (!freezesMap && _shouldPushRest(position, force: force)) {
        if (await _pushRest(position)) {
          _lastRestPosition = position;
          _lastRestPushedAt = DateTime.now();
          _restOk = true;
        } else {
          _restOk = false;
        }
      } else if (freezesMap) {
        _log.fine('[LOCATION] REST skip — motion freeze (ride/drive)');
      } else {
        _logRestSkip(position, force: force);
      }

      if (_isNoaConnected && _shouldPushLiveKit(position, force: force)) {
        if (await _pushLiveKit(position)) {
          _lastLiveKitPosition = position;
          _liveKitOk = true;
        } else {
          _liveKitOk = false;
        }
      } else if (_isNoaConnected) {
        _log.fine('[LOCATION] LiveKit skip — stationary since last push');
      }

      if (!freezesMap && _shouldPushMapWs(position, force: force)) {
        if (_pushMapWs(position)) {
          _lastMapWsPosition = position;
          _mapWsOk = true;
        } else {
          _mapWsOk = false;
        }
      } else if (freezesMap) {
        _log.fine('[LOCATION] Map WS skip — motion freeze (ride/drive)');
      }
    } catch (e, st) {
      // Info, not fine: a GPS read that times out here is why nobody (agent,
      // noaapi, map) gets a location until the next tick.
      _log.info('[LOCATION] Tick failed (non-fatal): $e', e, st);
    } finally {
      _tickInFlight = false;
    }
  }

  bool get _isNoaConnected =>
      ref.read(liveKitControllerProvider).roomStatus ==
      RoomConnectionStatus.connected;

  bool _restIntervalElapsed() {
    final last = _lastRestPushedAt;
    if (last == null) {
      return true;
    }
    return DateTime.now().difference(last) >=
        LocationConstants.restUpdateInterval;
  }

  bool _shouldPushRest(Position position, {required bool force}) {
    if (force) {
      return true;
    }
    if (!_restOk) {
      return true;
    }
    if (!_restIntervalElapsed()) {
      return false;
    }
    return _hasMoved(
      position,
      _lastRestPosition,
      LocationConstants.stationaryThresholdMeters,
    );
  }

  bool _shouldPushLiveKit(Position position, {required bool force}) {
    if (force) {
      return true;
    }
    if (!_liveKitOk) {
      return true;
    }
    return _hasMoved(
      position,
      _lastLiveKitPosition,
      LocationConstants.stationaryThresholdMeters,
    );
  }

  bool _shouldPushMapWs(Position position, {required bool force}) {
    if (force) {
      return true;
    }
    if (!_mapWsOk) {
      return true;
    }
    return _hasMoved(position, _lastMapWsPosition, _mapWsThresholdMeters());
  }

  double _mapWsThresholdMeters() {
    final mode = ref.read(motionModeNotifierProvider);
    switch (mode) {
      case MotionMode.walking:
      case MotionMode.running:
        return LocationConstants.mapWsWalkingThresholdMeters;
      case MotionMode.still:
      case MotionMode.cycling:
      case MotionMode.vehicle:
      case MotionMode.unknown:
        return LocationConstants.mapWsThresholdMeters;
    }
  }

  void _logRestSkip(Position position, {required bool force}) {
    if (force) {
      return;
    }
    if (!_restOk) {
      return;
    }
    if (!_restIntervalElapsed()) {
      _log.fine(
        '[LOCATION] REST skip — interval '
        '(${LocationConstants.restUpdateInterval.inMinutes}m)',
      );
      return;
    }
    if (!_hasMoved(
      position,
      _lastRestPosition,
      LocationConstants.stationaryThresholdMeters,
    )) {
      _log.fine('[LOCATION] REST skip — stationary since last push');
    }
  }

  /// Returns `null` when the whole tick can be skipped (no GPS wake, no network).
  Future<Position?> _readPosition({required bool force}) async {
    if (_backgrounded) {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown == null || _canSkipEntireTick(lastKnown)) {
        return null;
      }
      return lastKnown;
    }
    if (!force) {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && _canSkipEntireTick(lastKnown)) {
        return null;
      }
      if (lastKnown != null && !_needsFreshFix(lastKnown, force: false)) {
        return lastKnown;
      }
    }

    return Geolocator.getCurrentPosition(
      locationSettings: force
          ? LocationConstants.freshGpsSettings()
          : LocationConstants.periodicGpsSettings(),
    );
  }

  bool _canSkipEntireTick(Position fix) {
    if (!_isFixFresh(fix)) {
      return false;
    }
    final freezes = ref.read(motionFreezesMapProvider);
    if (!freezes && _shouldPushRest(fix, force: false)) {
      return false;
    }
    if (_isNoaConnected && _shouldPushLiveKit(fix, force: false)) {
      return false;
    }
    if (!freezes && _shouldPushMapWs(fix, force: false)) {
      return false;
    }
    return true;
  }

  bool _needsFreshFix(Position fix, {required bool force}) {
    if (force) {
      return true;
    }
    if (!_isFixFresh(fix)) {
      return true;
    }
    final freezes = ref.read(motionFreezesMapProvider);
    if (!freezes && _shouldPushRest(fix, force: false)) {
      return true;
    }
    if (_isNoaConnected && _shouldPushLiveKit(fix, force: false)) {
      return true;
    }
    if (!freezes && _shouldPushMapWs(fix, force: false)) {
      return true;
    }
    return false;
  }

  bool _isFixFresh(Position fix) {
    return DateTime.now().difference(fix.timestamp) <=
        LocationConstants.lastKnownMaxAge;
  }

  /// Reads the OS consent and sets the LiveKit attribute when it changed for
  /// the current room.
  Future<LocationConsent> _refreshConsent() async {
    final LocationConsent consent;
    try {
      consent = await LocationConsent.current();
    } catch (e, st) {
      _log.fine('[LOCATION] Consent check failed: $e', e, st);
      return LocationConsent.denied;
    }
    if (_isNoaConnected && consent != _publishedConsent) {
      final ok = await ref
          .read(liveKitControllerProvider.notifier)
          .publishLocationConsent(consent);
      if (ok) {
        _publishedConsent = consent;
      }
    }
    return consent;
  }

  Future<void> _onNoaConnected() async {
    final consent = await _refreshConsent();
    if (!consent.isGranted) {
      _log.info(
        '[LOCATION] Noa connected — consent ${consent.wireValue}, '
        'no location sent',
      );
      return;
    }
    final cached = _lastRestPosition;
    if (cached != null && _restOk) {
      // At once, so "where am I" right after connect has an answer — but it
      // can be hours old (noaapi only gets a new one after a move), so a
      // fresh read follows either way.
      if (await _pushLiveKit(cached)) {
        _lastLiveKitPosition = cached;
        _liveKitOk = true;
      }
      await _runTick(force: true);
      return;
    }
    // No fix of ours yet (fresh launch, or noaapi failed): the phone's own
    // last fix goes now, so "where am I" right after connect has an answer
    // instead of waiting on a GPS read. A fresh read follows; a tick already
    // reading GPS sends to this room when it lands (reset on connect).
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && _isFixFresh(last) && _isNoaConnected) {
        if (await _pushLiveKit(last)) {
          _lastLiveKitPosition = last;
          _liveKitOk = true;
        }
      }
    } catch (e) {
      _log.fine('[LOCATION] Last known fix unavailable on connect: $e');
    }
    await _runTick(force: true);
  }

  /// Same accuracy-aware hold as [MapGpsStabilizer]: a fix cannot count as
  /// movement inside its own error radius, so indoor jitter does not push.
  bool _hasMoved(Position current, Position? last, double thresholdMeters) {
    if (last == null) {
      return true;
    }
    final gate = math.max(
      thresholdMeters,
      math.min(current.accuracy, MapMotionConstants.maxUsefulAccuracyMeters),
    );
    return Geolocator.distanceBetween(
          last.latitude,
          last.longitude,
          current.latitude,
          current.longitude,
        ) >=
        gate;
  }

  Future<bool> _pushRest(Position position) async {
    try {
      await ref
          .read(friendServiceProvider)
          .updateLocation(position.latitude, position.longitude);
      _log.info(
        '[LOCATION] REST updated '
        '(${position.latitude.toStringAsFixed(6)}, '
        '${position.longitude.toStringAsFixed(6)})',
      );
      return true;
    } catch (e, st) {
      _log.fine('[LOCATION] REST update failed: $e', e, st);
      return false;
    }
  }

  Future<bool> _pushLiveKit(Position position) async {
    try {
      // False when nothing went out (another send in flight, room down):
      // not counted as delivered, so the next tick sends it.
      return await ref
          .read(liveKitControllerProvider.notifier)
          .publishUserLocationFix(position);
    } catch (e, st) {
      _log.fine('[LOCATION] LiveKit publish failed: $e', e, st);
      return false;
    }
  }

  /// Fire-and-forget map location dual-write (HTTP when WS is not authenticated).
  bool _pushMapWs(Position position) {
    try {
      final mapMode = resolveRealtimeMapModeFromRef(ref);
      final payload = MapWsRequests.updateUserLocation(
        mapMode: mapMode,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      ref.read(mapRealtimeTransportProvider).sendUserLocation(payload);
      _log.fine(
        '[LOCATION] Map location map=$mapMode '
        '(${position.latitude.toStringAsFixed(6)}, '
        '${position.longitude.toStringAsFixed(6)})',
      );
      ref.read(mapPresenceProvider.notifier).scheduleAfterLocationPush();
      return true;
    } catch (e, st) {
      _log.fine('[LOCATION] Map location failed: $e', e, st);
      return false;
    }
  }
}

final locationUpdateCoordinatorProvider =
    NotifierProvider<LocationUpdateCoordinator, void>(
      LocationUpdateCoordinator.new,
    );
