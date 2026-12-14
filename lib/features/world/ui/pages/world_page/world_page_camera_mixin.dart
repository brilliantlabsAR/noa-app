part of 'package:noa/features/world/ui/pages/world_page.dart';

/// Map options, heading and bearing, camera flights, sync to the user and camera events.
mixin _WorldPageCameraMixin on ConsumerState<WorldPage>, _WorldPageStateMixin {
  MapOptions _stableMapOptions({
    required Geographic initCenter,
    required double initZoom,
  }) {
    return _cachedMapOptions ??= MapOptions(
      style: const MapStyle.asset(MapStyleConstants.styleUrl),
      initCamera: CameraUpdate.position(
        center: initCenter,
        zoom: initZoom,
        pitch: MapViewportConstants.localPitch,
      ),
      maxPitch: MapViewportConstants.localMaxPitch,
      minZoom: 1,
      maxZoom: 20,
      // Flutter's gesture layer above the map moves the camera.
      movements: const MapMovements.none(),
    );
  }

  // ── Camera (locked to user + discrete zoom level) ──────────────────────────

  /// Ride/drive freezes GPS follow, but the camera must still bring the
  /// player's own pin into view once: opening the app mid-ride seeds the
  /// camera at the last session's spot, the first fix moves the self pin
  /// kilometres away, and with follow frozen it stayed off-screen for the
  /// whole drive (no avatar at all). Local only — Global spans the city.
  bool _selfOutOfViewWhileFrozen() {
    final controller = _controller;
    if (controller == null ||
        ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return false;
    }
    if (ref.read(mapUserLocationNotifierProvider).value == null) {
      return false;
    }
    if (!_syncedToLiveFix) {
      return true;
    }
    final cam = controller.getCamera().center;
    final self = _userCenter();
    return Geolocator.distanceBetween(cam.lat, cam.lon, self.lat, self.lon) >
        MapViewportConstants.localViewportMeters / 2;
  }

  @override
  Geographic _userCenter() {
    final asyncPos = ref.read(mapUserLocationNotifierProvider).value;
    final pos =
        asyncPos ??
        ref.read(mapUserLocationNotifierProvider.notifier).lastWalkFix;
    if (pos != null) {
      return Geographic(lat: pos.latitude, lon: pos.longitude);
    }
    return _initialCenter ?? const Geographic(lat: 0, lon: 0);
  }

  @override
  double _zoomForLevel(MapZoomLevel level, double lat) {
    final size = _mapSizePx > 0 ? _mapSizePx : 400.0;
    switch (level) {
      case MapZoomLevel.local:
        return MapViewportConstants.localZoom(
          latitudeDeg: lat,
          mapSizePx: size,
        );
      case MapZoomLevel.global:
        return MapViewportConstants.worldZoom;
    }
  }

  /// Snap/animate the map to the user.
  ///
  /// [instant] uses [MapController.moveCamera] (layout / cold start).
  /// Pinch rung changes use a short [nativeDuration] animate for smoothness.
  @override
  double _pitchForLevel(MapZoomLevel level) {
    return switch (level) {
      MapZoomLevel.local => MapViewportConstants.localPitch,
      MapZoomLevel.global => MapViewportConstants.globalPitch,
    };
  }

  @override
  double _bearingForLevel(MapZoomLevel level) {
    return level == MapZoomLevel.local ? _mapBearing : 0;
  }

  /// GPS-course fallback while moving (throttled + eased — course is noisy).
  /// Returns true when [_mapBearing] changed.
  bool _applyHeading(double? headingDeg, {double? headingAccuracy}) {
    final profile = ref.read(profileProvider).value;
    if (profile == null || !profile.isUserOnboarded) {
      return false;
    }
    if (headingDeg == null) {
      return false;
    }
    // Geolocator uses negative heading when unavailable.
    if (headingDeg < 0) {
      return false;
    }
    // Persisted seed uses heading:0 — ignore until a live compass sample.
    final accuracy = headingAccuracy ?? 0;
    if (headingDeg == 0 && (accuracy <= 0 || accuracy > 45)) {
      return false;
    }
    if (accuracy > 45) {
      return false;
    }
    final level = ref.read(mapZoomLevelNotifierProvider);
    if (level != MapZoomLevel.local) {
      return false;
    }
    final now = DateTime.now();
    final lastAt = _lastBearingUpdateAt;
    if (lastAt != null &&
        now.difference(lastAt) < MapMotionConstants.bearingThrottle) {
      return false;
    }
    final target = headingDeg % 360;
    var delta = mapCompassShortestDeltaDeg(_mapBearing, target);
    if (delta.abs() < MapMotionConstants.bearingMinDeltaDeg) {
      return false;
    }
    delta = mapCompassClampDeltaDeg(
      delta,
      MapMotionConstants.compassMaxStepDeg,
    );
    // Ease toward target — avoids hard jumps when mag noise spikes.
    final next =
        (_mapBearing + delta * MapMotionConstants.bearingFollowAlpha + 360) %
        360;
    if (next == _mapBearing) {
      return false;
    }
    _lastBearingUpdateAt = now;
    _mapBearing = next;
    return true;
  }

  /// Stabilised OS compass heading — applied as-is, no second easing.
  bool _setCompassBearing(double headingDeg) {
    final next = headingDeg % 360;
    if (next == _mapBearing) {
      return false;
    }
    _lastBearingUpdateAt = DateTime.now();
    _mapBearing = next;
    return true;
  }

  /// Rotate Local camera bearing without recentering (standing-still compass).
  Future<void> _applyLocalBearingCamera() async {
    if (!_canTurnLocalCamera()) {
      return;
    }
    _bearingFollower.follow(
      _mapBearing,
      from: _controller!.getCamera().bearing,
    );
  }

  /// The Local camera may turn now: not mid level change or pinch, not
  /// frozen by motion.
  bool _canTurnLocalCamera() {
    if (_controller == null || _isDisposed || !mounted) {
      return false;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return false;
    }
    if (ref.read(motionFreezesMapProvider)) {
      return false;
    }
    // World→Local sync owns zoom/pitch; a bearing tick that keeps cam.zoom
    // freezes the map halfway and leaves Global clusters painted.
    return !_cameraLevelSyncInFlight && !_pinchPreviewActive;
  }

  /// One frame of a smooth turn. False stops the turn.
  bool _showBearingFrame(double bearing) {
    if (!_canTurnLocalCamera()) {
      return false;
    }
    // A move not finished yet: skip this frame rather than queue them up.
    if (_bearingMoveInFlight) {
      return true;
    }
    final controller = _controller!;
    final cam = controller.getCamera();
    _bearingMoveInFlight = true;
    // Always re-assert Local pitch + Local zoom — never preserve a mid-
    // transition Global zoom from an interrupted rung animate.
    controller
        .moveCamera(
          CameraUpdate.position(
            center: cam.center,
            zoom: _zoomForLevel(MapZoomLevel.local, cam.center.lat),
            pitch: _pitchForLevel(MapZoomLevel.local),
            bearing: bearing,
            padding: _localCameraPadding(),
          ),
        )
        .catchError((Object e) => _log.fine('Bearing camera failed: $e'))
        .whenComplete(() => _bearingMoveInFlight = false);
    _relayoutPinsAfterTurn(bearing, settled: false);
    return true;
  }

  /// The camera turned: lay the pins out for the new view (who overlaps
  /// whom, the "+N", pile line-ups). The page does not rebuild on compass
  /// ticks, so this asks for it.
  void _relayoutPinsAfterTurn(double bearing, {required bool settled}) {
    if (!mounted || _isDisposed) {
      return;
    }
    final laidOut = _pinsLaidOutAtBearing;
    final turned = laidOut == null
        ? double.infinity
        : mapCompassShortestDeltaDeg(laidOut, bearing).abs();
    if (turned >= (settled ? _pinRelayoutTurnDeg : _pinRelayoutMidTurnDeg)) {
      setState(() {});
    }
  }

  /// maplibre_ios 0.3.5 never applies [MapOptions.initPitch] (its map state
  /// has `TODO apply initial pitch`), and a camera fly sent from
  /// `onMapCreated` — before the style and frame size exist — can be dropped.
  /// Local then opened flat until a compass or rung move re-asserted 60°.
  /// Re-assert the rung pitch once the style is up and after each sync.
  /// animateCamera, not moveCamera: iOS moveCamera sets zoom before pitch, so
  /// the pitch change would shift the effective zoom.
  Future<void> _assertLevelPitch() async {
    final controller = _controller;
    if (controller == null || _isDisposed || !mounted) {
      return;
    }
    if (_cameraLevelSyncInFlight || _pinchPreviewActive) {
      return;
    }
    final level = ref.read(mapZoomLevelNotifierProvider);
    final target = _pitchForLevel(level);
    final cam = controller.getCamera();
    if ((cam.pitch - target).abs() < 1) {
      return;
    }
    try {
      await _flyCamera(
        controller,
        CameraUpdate.position(
          center: cam.center,
          zoom: _zoomForLevel(level, cam.center.lat),
          pitch: target,
          bearing: _bearingForLevel(level),
          padding: _localCameraPadding(),
        ),
        const Duration(milliseconds: 200),
      );
    } catch (e) {
      _log.fine('Pitch assert cancelled: $e');
    }
  }

  /// Pads Local so the self sprite is vertically centred (Global unchanged).
  @override
  EdgeInsets _localCameraPadding() {
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return EdgeInsets.zero;
    }
    return const EdgeInsets.only(
      top: MapMotionConstants.localCameraTopPaddingPx,
    );
  }

  /// Flies the camera to [update] over [duration] and waits for the flight.
  /// A flight that a gesture or a camera move stops throws, so the callers
  /// treat it as interrupted and skip what follows a finished flight.
  @override
  Future<void> _flyCamera(
    MapController controller,
    CameraUpdate update,
    Duration duration,
  ) async {
    final result = await controller.animateCamera(
      update,
      animation: CameraAnimation.fly(duration: duration),
    );
    if (result == CameraAnimationResult.cancelled) {
      throw StateError('Map camera movement cancelled.');
    }
  }

  void _onMapOverlayClosed() {
    _log.info('[MAP_MARKERS] overlay closed — republish markers');
    _nativeMarkers.invalidateSyncKey();
    if (mounted && !_isDisposed) {
      setState(() {});
      // The avatar callout is placed from screen centre; an encounter or the
      // challenge prompt can leave the camera off us (callout over the face
      // until the compass or a Global round trip re-centred it). Local only:
      // a World pan stays.
      if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
        unawaited(_syncCameraToUser());
      }
    }
  }

  @override
  Future<void> _syncCameraToUser({
    bool instant = false,
    Duration? nativeDuration,
  }) async {
    if (_controller == null || _isDisposed || !mounted) {
      return;
    }
    // Ride / drive freezes GPS follow only. A rung change must still apply
    // zoom + pitch (Local tilted, Global flat) around the current centre —
    // returning here left Local flat at Global zoom while driving.
    final frozen = ref.read(motionFreezesMapProvider);

    // Coming back from a World map the player dragged away from: return them
    // to their own avatar, even while motion has frozen GPS follow — pinching
    // back to Local is an explicit "take me home".
    final returningFromPan =
        _worldCameraPanned &&
        ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.local;
    if (returningFromPan) {
      _worldCameraPanned = false;
      _log.info('[MAP_PAN] returning to the player after a World pan');
    }
    _cancelWorldPan();

    final Geographic center;
    if (frozen && !returningFromPan && !_selfOutOfViewWhileFrozen()) {
      center = _controller!.getCamera().center;
    } else {
      // Recenter on self → restore GPS-centered presence viewport.
      ref.read(mapExplorationCenterProvider.notifier).clear();
      center = _userCenter();
      _lastSyncedUserCenter = center;
      _syncedToLiveFix =
          ref.read(mapUserLocationNotifierProvider).value != null;
      // Back on self: any earlier fly-to is over, so GPS + compass follow again.
      if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.local) {
        _cameraFollowedSearch = false;
      }
    }
    final level = ref.read(mapZoomLevelNotifierProvider);
    final zoom = _zoomForLevel(level, center.lat);
    final pitch = _pitchForLevel(level);
    final bearing = _bearingForLevel(level);
    if (level == MapZoomLevel.global) {
      _mapBearing = 0;
    }
    final generation = ++_cameraSyncGeneration;
    _cameraLevelSyncInFlight = true;
    // The markers for the new rung are laid out while the camera is still
    // flying: give them the zoom it is flying to. Otherwise Local back from
    // Global is laid out at Global zoom (everyone inside the circle, most of
    // them behind "+N") and stays that way until something else repaints.
    _currentZoom = zoom;

    try {
      final padding = _localCameraPadding();
      if (instant) {
        await _controller!.moveCamera(
          CameraUpdate.position(
            center: center,
            zoom: zoom,
            bearing: bearing,
            pitch: pitch,
            padding: padding,
          ),
        );
      } else {
        final flyDuration = nativeDuration ?? const Duration(milliseconds: 320);
        final flying = Stopwatch()..start();
        await _flyCamera(
          _controller!,
          CameraUpdate.position(
            center: center,
            zoom: zoom,
            bearing: bearing,
            pitch: pitch,
            padding: padding,
          ),
          flyDuration,
        );
        // A flight that a newer one takes over returns early. Keep the rung
        // sync "in flight" until the fly is over, or a pan/pitch move cancels
        // it mid-zoom and strands the camera between Local and Global.
        final remaining = flyDuration - flying.elapsed;
        if (remaining > Duration.zero) {
          await Future<void>.delayed(remaining);
        }
      }
    } catch (e) {
      // Interrupted by a newer camera move / dispose — not an app error.
      final msg = e.toString();
      if (msg.contains('cancelled') ||
          msg.contains('canceled') ||
          msg.contains('Map camera movement cancelled')) {
        _log.fine('Camera sync cancelled: $e');
        return;
      }
      rethrow;
    } finally {
      if (generation == _cameraSyncGeneration) {
        _cameraLevelSyncInFlight = false;
      }
    }
    if (generation != _cameraSyncGeneration || !mounted || _isDisposed) {
      return;
    }
    _currentZoom = zoom;
    ref.read(mapCameraZoomProvider.notifier).setZoom(zoom);
    final pendingPin = _pendingLocalPin;
    if (pendingPin != null && level == MapZoomLevel.local) {
      _pendingLocalPin = null;
      _showPinOnLocal(pendingPin);
      return;
    }
    if (returningFromPan) {
      // A pan write already handed to the platform cannot be recalled, and it
      // lands after this animation — which is why the camera stayed out where
      // the player had dragged. Re-assert the player's own centre last.
      try {
        await _controller!.moveCamera(
          CameraUpdate.position(
            center: center,
            zoom: zoom,
            bearing: bearing,
            pitch: pitch,
            padding: _localCameraPadding(),
          ),
        );
      } catch (e) {
        _log.fine('World return re-assert failed: $e');
      }
    }
    unawaited(_assertLevelPitch());
    // A compass sample that arrived mid-animation (Global → Local restarts
    // the heading stream) was stored in [_mapBearing] but skipped by
    // [_applyLocalBearingCamera] while the rung sync was in flight. The
    // stabiliser then stays quiet while the phone is still, so apply it now —
    // otherwise Local sits on Global's north-up bearing until the next turn.
    if (level == MapZoomLevel.local &&
        !_cameraFollowedSearch &&
        mapCompassShortestDeltaDeg(bearing, _mapBearing).abs() >=
            MapMotionConstants.bearingMinDeltaDeg) {
      unawaited(_applyLocalBearingCamera());
    }
    if (_recenterAfterSync) {
      _recenterAfterSync = false;
      _recenterOnLiveFixIfMoved();
    }
  }

  /// Local only: recentre when the live fix is away from the last synced
  /// centre (or the camera has never synced to a live fix at all).
  void _recenterOnLiveFixIfMoved() {
    if (!mounted || _isDisposed) {
      return;
    }
    if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
      return;
    }
    if (_cameraFollowedSearch || ref.read(motionFreezesMapProvider)) {
      return;
    }
    if (_cameraLevelSyncInFlight || _pinchPreviewActive) {
      _recenterAfterSync = true;
      return;
    }
    final pos = ref.read(mapUserLocationNotifierProvider).value;
    if (pos == null) {
      return;
    }
    final last = _lastSyncedUserCenter;
    final moved =
        last == null ||
        !_syncedToLiveFix ||
        Geolocator.distanceBetween(
              last.lat,
              last.lon,
              pos.latitude,
              pos.longitude,
            ) >=
            MapMotionConstants.cameraRecenterMeters;
    if (moved) {
      _log.info('[MAP_CENTER] recentring on the live fix after a camera sync');
      unawaited(_syncCameraToUser());
    }
  }

  // ── Map events ─────────────────────────────────────────────────────────────

  /// Any camera event: a native click right after one is not a tap.
  void _onMapCameraEvent() {
    _lastCameraMove = DateTime.now();
  }

  void _onMapCameraMove(MapEventCameraMove event) {
    _relayoutCrowdOnZoomOut(event.camera);
    _onMapCameraEvent();
  }

  void _onMapCameraMoveEnd(MapEventCameraMoveEnd event) {
    _schedulePostsArea();
    _relayoutCrowdWhenIdle();
    _onMapCameraEvent();
  }

  void _onMapClick(MapEventClick event) {
    FocusManager.instance.primaryFocus?.unfocus();

    // Friend-proximity check before gesture-suppress — avatar taps must not
    // be dropped after a camera recenter. Nearest hit wins (no legacy list).
    final level = ref.read(mapZoomLevelNotifierProvider);
    final matches = _friendsNearClick(
      event.point.lat,
      event.point.lon,
    ).where((f) => _canTapMarker(f, level)).toList(growable: false);
    if (matches.isNotEmpty) {
      // Marker Flutter onTap may also fire; avoid clearing selection on the
      // synthetic native click that follows.
      return;
    }

    final now = DateTime.now();
    if (_lastCameraMove != null &&
        now.difference(_lastCameraMove!) < _gestureClickSuppressWindow) {
      return;
    }

    _clearSearchHighlight(recenterIfNeeded: true);
  }
}
