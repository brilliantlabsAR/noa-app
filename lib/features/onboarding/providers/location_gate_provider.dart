import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/onboarding/services/location_gate_os_prompt.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/services/location_update_coordinator.dart';
import 'package:noa/services/permission_service.dart';

final _log = Logger('LocationGate');

/// Escalation stage for the location ask. Location is never required: the
/// player can choose "Not now" and keep using everything that does not need
/// it (chat, Halo, mini-apps, Story).
enum LocationGateStatus {
  /// Not yet checked — the gate stays hidden until the first refresh.
  unknown,

  /// Location permission granted and services on — app runs normally.
  granted,

  /// Denied but the OS can still show the dialog — soft in-app rationale
  /// with a single re-request (policy: no dialog spam).
  softAsk,

  /// Denied forever / re-denied / services off — hard blocker; the only way
  /// out is granting via system Settings (or enabling location services).
  hardBlocked,
}

class LocationGateState {
  final LocationGateStatus status;
  final bool serviceEnabled;
  final bool requesting;

  /// True after this session tried the OS When-In-Use dialog (grant or deny).
  final bool osPromptAttempted;

  /// Player chose "Not now": no card, the app runs without location.
  final bool dismissed;

  const LocationGateState({
    this.status = LocationGateStatus.unknown,
    this.serviceEnabled = true,
    this.requesting = false,
    this.osPromptAttempted = false,
    this.dismissed = false,
  });

  bool get isGranted => status == LocationGateStatus.granted;

  /// Granted, or the player chose "Not now": onboarding steps that wait on
  /// the location card may go ahead.
  bool get isAnswered => isGranted || dismissed;

  /// Known to be off (denied or services off) — the map shows its
  /// turn-on prompt instead of the map.
  bool get isOff =>
      status == LocationGateStatus.softAsk ||
      status == LocationGateStatus.hardBlocked;

  /// The location card is on screen (asking, or waiting for the first OS
  /// prompt), unless the player chose "Not now".
  bool get showsGateUi =>
      !dismissed &&
      (blocksApp ||
          requesting ||
          (status == LocationGateStatus.softAsk && !osPromptAttempted));

  /// In-app blocker: after the user rejects the OS prompt, or Settings is
  /// the only path (denied forever / location services off).
  ///
  /// First launch still shows the location card while the OS dialog is
  /// requested so a dropped Android prompt cannot leave a blank map.
  bool get blocksApp {
    if (dismissed) {
      return false;
    }
    if (status == LocationGateStatus.hardBlocked) {
      return true;
    }
    if (status == LocationGateStatus.softAsk &&
        osPromptAttempted &&
        !requesting) {
      return true;
    }
    return false;
  }

  LocationGateState copyWith({
    LocationGateStatus? status,
    bool? serviceEnabled,
    bool? requesting,
    bool? osPromptAttempted,
    bool? dismissed,
  }) {
    return LocationGateState(
      status: status ?? this.status,
      serviceEnabled: serviceEnabled ?? this.serviceEnabled,
      requesting: requesting ?? this.requesting,
      osPromptAttempted: osPromptAttempted ?? this.osPromptAttempted,
      dismissed: dismissed ?? this.dismissed,
    );
  }
}

/// Soft → hard location permission ask.
///
/// Policy rules encoded here:
/// - when-in-use turns location features on (a leftover Always grant counts);
/// - "Not now" hides the card for good until location is granted;
/// - a denial or location services off hides the card the same way: no
///   in-app message asks the user to reconsider; only the map's turn-on
///   prompt links to Settings;
/// - at most one OS re-request from the gate while still `denied`;
/// - `deniedForever` or a re-denial goes to Settings — the OS dialog is never
///   spammed;
/// - status is re-checked on app resume so a Settings grant unlocks
///   immediately.
class LocationGateNotifier extends Notifier<LocationGateState> {
  static const _maxSoftDenials = 1;
  int _droppedPromptRetries = 0;

  @override
  LocationGateState build() {
    Future.microtask(refresh);
    return LocationGateState(
      dismissed: AppStorage.instance.getBoolOrDefault(
        StorageKeys.locationGateDismissed,
        fallback: false,
      ),
    );
  }

  /// "Not now": hide the card; features that need location ask again.
  Future<void> dismiss() async {
    state = state.copyWith(dismissed: true);
    await AppStorage.instance.setBool(StorageKeys.locationGateDismissed, true);
  }

  /// Map prompt: the OS dialog while it may still show, else Settings.
  Future<void> turnOn() async {
    if (state.status == LocationGateStatus.softAsk &&
        !state.osPromptAttempted) {
      await requestPermission();
      return;
    }
    await openSystemSettings();
  }

  /// [LocationGateState.dismissed] after a status check. A grant clears it.
  /// A denial (or location services off) is the user's answer, like
  /// "Not now": the card hides and never asks them to reconsider; the map
  /// keeps its own small turn-on prompt that links to Settings. Anything
  /// else (`null`) keeps the current value.
  static bool? dismissedAfterCheck(
    LocationGateStatus next, {
    required bool osPromptAttempted,
  }) {
    if (next == LocationGateStatus.granted) {
      return false;
    }
    if (next == LocationGateStatus.hardBlocked) {
      return true;
    }
    if (next == LocationGateStatus.softAsk && osPromptAttempted) {
      return true;
    }
    return null;
  }

  int get _denyCount => AppStorage.instance.getIntOrDefault(
    StorageKeys.locationGateDenyCount,
    fallback: 0,
  );

  /// Re-evaluate permission + services (called on mount and app resume).
  Future<void> refresh() async {
    if (!ref.mounted) {
      return;
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      if (!ref.mounted) {
        return;
      }
      final next = _resolve(permission, serviceEnabled: serviceEnabled);
      if (next == LocationGateStatus.granted &&
          state.status != LocationGateStatus.granted) {
        await AppStorage.instance.delete(StorageKeys.locationGateDenyCount);
        await AppStorage.instance.delete(StorageKeys.locationGateDismissed);
        // Fresh grant — push location immediately so map/presence recover.
        unawaited(
          ref.read(locationUpdateCoordinatorProvider.notifier).pushNow(),
        );
        unawaited(
          ref.read(mapUserLocationNotifierProvider.notifier).ensureListening(),
        );
      }
      if (next != state.status || serviceEnabled != state.serviceEnabled) {
        _log.info(
          'Location gate: $next (service=$serviceEnabled denials=$_denyCount)',
        );
      }
      state = state.copyWith(
        status: next,
        serviceEnabled: serviceEnabled,
        dismissed: dismissedAfterCheck(
          next,
          osPromptAttempted: state.osPromptAttempted,
        ),
      );
    } catch (e) {
      // Status check failure must never brick the app — stay permissive.
      _log.warning('Location gate refresh failed: $e');
    }
  }

  /// Soft re-request: shows the OS dialog once; a denial escalates to hard.
  Future<void> requestPermission() async {
    if (state.requesting || state.status != LocationGateStatus.softAsk) {
      return;
    }
    // Do not mark [osPromptAttempted] until a real dialog ran. Android can
    // return denied instantly with no UI if the Activity is still paused.
    state = state.copyWith(requesting: true);
    var dropped = false;
    try {
      await LocationGateOsPrompt.waitUntilResumed();
      if (!ref.mounted || state.status != LocationGateStatus.softAsk) {
        return;
      }
      // Serialized on the app-wide permission chain — a concurrent
      // permission_handler dialog (mic, BT, FCM) would otherwise cancel this
      // one. Timeout keeps the UI recoverable if the OS dialog still hangs.
      final started = DateTime.now();
      final result = await PermissionService.runExclusiveOsPrompt(
        LocationGateOsPrompt.requestWhenInUse,
      ).timeout(const Duration(seconds: 45));
      if (!ref.mounted) {
        return;
      }
      final elapsed = DateTime.now().difference(started);
      dropped = LocationGateOsPrompt.isLikelyDroppedAndroidPrompt(
        result: result,
        elapsed: elapsed,
      );
      if (dropped) {
        _droppedPromptRetries++;
        _log.warning(
          'Location OS prompt dropped '
          '(elapsed=${elapsed.inMilliseconds}ms retry=$_droppedPromptRetries)',
        );
        if (_droppedPromptRetries >=
            LocationGateOsPrompt.maxDroppedPromptRetries) {
          state = state.copyWith(osPromptAttempted: true);
        }
        return;
      }
      _droppedPromptRetries = 0;
      state = state.copyWith(osPromptAttempted: true);
      if (result == LocationPermission.denied) {
        await AppStorage.instance.setInt(
          StorageKeys.locationGateDenyCount,
          _denyCount + 1,
        );
      }
    } on TimeoutException {
      _log.warning(
        'Location gate request timed out — likely concurrent permission dialog',
      );
      state = state.copyWith(osPromptAttempted: true);
    } catch (e) {
      _log.warning('Location gate request failed: $e');
      state = state.copyWith(osPromptAttempted: true);
    } finally {
      if (ref.mounted) {
        state = state.copyWith(requesting: false);
        await refresh();
      }
    }
    if (dropped &&
        ref.mounted &&
        _droppedPromptRetries < LocationGateOsPrompt.maxDroppedPromptRetries &&
        state.status == LocationGateStatus.softAsk &&
        !state.osPromptAttempted) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (ref.mounted) {
        await requestPermission();
      }
    }
  }

  /// Opens system location services (service off) or app settings (denied).
  Future<void> openSystemSettings() async {
    try {
      if (!state.serviceEnabled) {
        await Geolocator.openLocationSettings();
        return;
      }
      await Geolocator.openAppSettings();
    } catch (e) {
      _log.warning('Location gate open settings failed: $e');
    }
  }

  LocationGateStatus _resolve(
    LocationPermission permission, {
    required bool serviceEnabled,
  }) {
    final permitted =
        permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
    if (permitted && serviceEnabled) {
      return LocationGateStatus.granted;
    }
    if (permitted && !serviceEnabled) {
      // Permission fine but system services off — Settings is the only fix.
      return LocationGateStatus.hardBlocked;
    }
    if (permission == LocationPermission.deniedForever) {
      return LocationGateStatus.hardBlocked;
    }
    // `denied` (or unableToDetermine): soft while we may still show the OS
    // dialog; hard once the gate's re-ask was already denied.
    return _denyCount > _maxSoftDenials - 1
        ? LocationGateStatus.hardBlocked
        : LocationGateStatus.softAsk;
  }
}

final locationGateProvider =
    NotifierProvider<LocationGateNotifier, LocationGateState>(
      LocationGateNotifier.new,
    );
