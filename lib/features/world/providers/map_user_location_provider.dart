import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/utils/map_gps_stabilizer.dart';
import 'package:noa/services/motion/motion_mode_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'map_user_location_provider.g.dart';

final _log = Logger('MapUserLocation');

/// Whether the live map position stream may run.
///
/// It only feeds the Home map (Global and Local), so it runs while the app is
/// in the foreground and the Home map surface is on screen, and not while
/// motion (riding / driving) freezes the map. `LocationUpdateCoordinator`
/// keeps presence and the motion speed fallback fed while it is off.
@visibleForTesting
bool mapLocationStreamAllowed({
  required bool foreground,
  required bool mapSurfaceActive,
  required bool motionFreezesMap,
}) {
  return foreground && mapSurfaceActive && !motionFreezesMap;
}

/// Live user position for map recenter (Home/Local follow-user).
@Riverpod(keepAlive: true)
class MapUserLocationNotifier extends _$MapUserLocationNotifier {
  StreamSubscription<Position>? _sub;
  Position? _lastWalkFix;

  @override
  AsyncValue<Position?> build() {
    ref.listen(motionFreezesMapProvider, (prev, next) {
      _syncStream();
    });
    ref.listen<bool>(mapHomeSurfaceActiveProvider, (prev, next) {
      _syncStream();
    });
    ref.listen<bool>(appStateManagerProvider.select((s) => s.isForeground), (
      prev,
      next,
    ) {
      _syncStream();
    });

    ref.onDispose(() {
      unawaited(_stopStream());
    });

    final seeded = _readPersistedFix();
    unawaited(_seedFromLastKnownThenListen());
    if (seeded != null) {
      _lastWalkFix = seeded;
      return AsyncData(seeded);
    }
    return const AsyncData(null);
  }

  Position? _readPersistedFix() {
    try {
      final storage = AppStorage.instance;
      final lat = storage.getDouble(StorageKeys.mapLastKnownLat);
      final lng = storage.getDouble(StorageKeys.mapLastKnownLng);
      if (lat == null || lng == null) {
        return null;
      }
      return Position(
        latitude: lat,
        longitude: lng,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistFix(Position pos) async {
    try {
      final storage = AppStorage.instance;
      await storage.setDouble(StorageKeys.mapLastKnownLat, pos.latitude);
      await storage.setDouble(StorageKeys.mapLastKnownLng, pos.longitude);
    } catch (e, st) {
      _log.fine('[MAP_LOC] Persist fix failed: $e', e, st);
    }
  }

  Future<void> _seedFromLastKnownThenListen() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && ref.mounted) {
        _publish(last);
      }
    } catch (e, st) {
      _log.fine('[MAP_LOC] Last-known failed: $e', e, st);
    }
    await ensureListening();
  }

  Position? get lastWalkFix => _lastWalkFix;

  /// Seed / refresh from another GPS path (e.g. [LocationUpdateCoordinator]).
  ///
  /// First-login: this notifier often starts before location permission is
  /// granted, so the stream bails and never retries. Coordinator still gets a
  /// fix — publish it here so Global self + presence list can run.
  void applyExternalFix(Position pos) {
    if (!ref.mounted) {
      return;
    }
    if (ref.read(motionFreezesMapProvider)) {
      return;
    }
    _publish(pos);
    unawaited(ensureListening());
  }

  /// Re-check permission and start the position stream if possible.
  ///
  /// No-op while [mapLocationStreamAllowed] is false; the stream starts on its
  /// own when the map comes back on screen.
  Future<void> ensureListening() => _ensureStream();

  bool get _streamAllowed => mapLocationStreamAllowed(
    foreground: ref.read(appStateManagerProvider).isForeground,
    mapSurfaceActive: ref.read(mapHomeSurfaceActiveProvider),
    motionFreezesMap: ref.read(motionFreezesMapProvider),
  );

  void _syncStream() {
    if (!ref.mounted) {
      return;
    }
    if (_streamAllowed) {
      unawaited(ensureListening());
    } else {
      unawaited(_stopStream());
    }
  }

  Future<void> _stopStream() async {
    await _sub?.cancel();
    _sub = null;
  }

  Future<void> _ensureStream() async {
    if (!_streamAllowed) {
      return;
    }

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }

    // Map now needs motion classification — in-context activity permission
    // ask (at most one OS prompt per session; no-op when granted/denied).
    unawaited(
      ref.read(motionModeNotifierProvider.notifier).ensurePermissionAndStart(),
    );

    if (_sub != null) {
      return;
    }

    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        _publish(last);
      }
      final current = await Geolocator.getCurrentPosition(
        locationSettings: MapMotionConstants.mapPinLocationSettings,
      );
      _publish(current);
    } catch (e, st) {
      _log.fine('[MAP_LOC] Initial fix failed: $e', e, st);
    }

    // The map may have gone off screen while the first fix was pending.
    if (!ref.mounted || _sub != null || !_streamAllowed) {
      return;
    }

    // distanceFilter 0 so walking still updates; [_publish] holds urban jitter.
    _sub =
        Geolocator.getPositionStream(
          locationSettings: MapMotionConstants.mapPinLocationSettings,
        ).listen(
          (pos) {
            if (!ref.mounted) {
              return;
            }
            ref
                .read(motionModeNotifierProvider.notifier)
                .applySpeedFallback(pos.speed);
            if (ref.read(motionFreezesMapProvider)) {
              return;
            }
            if (!ref.read(motionAllowsLiveLocationProvider)) {
              return;
            }
            _publish(pos);
          },
          onError: (Object e, StackTrace st) {
            // Drop the dead subscription so ensureListening can restart it
            // once permission is granted again.
            _log.warning('[MAP_LOC] Stream error: $e', e, st);
            unawaited(_stopStream());
          },
        );
  }

  void _publish(Position pos) {
    final last = _lastWalkFix;
    final accept = MapGpsStabilizer.shouldAcceptFix(
      lastLat: last?.latitude,
      lastLng: last?.longitude,
      lastAccuracyMeters: last?.accuracy ?? 0,
      lat: pos.latitude,
      lng: pos.longitude,
      accuracyMeters: pos.accuracy,
      speedMps: pos.speed,
    );
    if (!accept) {
      return;
    }

    var next = pos;
    if (last != null) {
      final distance = Geolocator.distanceBetween(
        last.latitude,
        last.longitude,
        pos.latitude,
        pos.longitude,
      );
      final blended = MapGpsStabilizer.blendToward(
        lastLat: last.latitude,
        lastLng: last.longitude,
        lat: pos.latitude,
        lng: pos.longitude,
        distanceMeters: distance,
      );
      next = _copyPosition(pos, lat: blended.lat, lng: blended.lng);
    }

    _lastWalkFix = next;
    state = AsyncData(next);
    unawaited(_persistFix(next));
  }

  static Position _copyPosition(
    Position pos, {
    required double lat,
    required double lng,
  }) {
    return Position(
      latitude: lat,
      longitude: lng,
      timestamp: pos.timestamp,
      accuracy: pos.accuracy,
      altitude: pos.altitude,
      altitudeAccuracy: pos.altitudeAccuracy,
      heading: pos.heading,
      headingAccuracy: pos.headingAccuracy,
      speed: pos.speed,
      speedAccuracy: pos.speedAccuracy,
    );
  }

  /// Viewport bbox for current zoom level
  /// (Local ≈ 1 km; Global presence ≈ country-scale).
  ({double n, double e, double w, double s})? currentBbox() {
    final pos = state.value ?? _lastWalkFix;
    if (pos == null) {
      return null;
    }
    return bboxFor(pos.latitude, pos.longitude);
  }

  /// Bbox around an explicit fix (used when stream has not published yet).
  ({double n, double e, double w, double s}) bboxFor(double lat, double lng) {
    final level = ref.read(mapZoomLevelNotifierProvider);
    final half = switch (level) {
      MapZoomLevel.local => MapViewportConstants.localViewportMeters / 2,
      MapZoomLevel.global => MapViewportConstants.worldPresenceHalfSpanMeters,
    };
    return MapViewportConstants.bboxAround(
      lat: lat,
      lng: lng,
      halfSpanMeters: half,
    );
  }
}
