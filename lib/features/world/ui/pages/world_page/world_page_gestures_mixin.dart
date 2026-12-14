part of 'package:noa/features/world/ui/pages/world_page.dart';

/// Map pointer tracking, idle recenter, world pan and fling, and pinch preview.
mixin _WorldPageGesturesMixin
    on ConsumerState<WorldPage>, _WorldPageStateMixin {
  void _onMapPointerDown(PointerDownEvent event) {
    _mapPointersDown++;
    // A touch on the map closes the keyboard. The shell's tap-outside and
    // the map tap both lose the arena to the map's scale recognizer on a
    // quick tap, so "Talk to Noa" could leave the keyboard stuck (10-10).
    // The friend list sits in its own TextFieldTapRegion above the map, so
    // scrolling it is untouched (78eeafb8).
    FocusManager.instance.primaryFocus?.unfocus();
    _cancelIdleRecenter();
    // A touch catches the glide, like a native map.
    _stopWorldFling();
    _gestures.onPointerDown(event);
  }

  void _onMapPointerUp(PointerUpEvent event) {
    _gestures.onPointerUp(event);
    _onMapPointerReleased();
  }

  void _onMapPointerCancel(PointerCancelEvent event) {
    _gestures.onPointerCancel(event);
    _onMapPointerReleased();
  }

  void _onMapPointerReleased() {
    if (_mapPointersDown > 0) {
      _mapPointersDown--;
    }
    if (_mapPointersDown == 0) {
      _scheduleIdleRecenter();
    }
  }

  void _cancelIdleRecenter() {
    _idleRecenterTimer?.cancel();
    _idleRecenterTimer = null;
  }

  void _scheduleIdleRecenter() {
    _cancelIdleRecenter();
    if (_isDisposed ||
        ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return;
    }
    _idleRecenterTimer = Timer(_idleRecenterDelay, () {
      _idleRecenterTimer = null;
      _recenterLocalIfIdle(reason: 'idle', idleTimer: true);
    });
  }

  /// Local only: back on the player when nothing on the map holds focus
  /// (open profile, selection / "walk closer" label, overlay, Attributes).
  /// [idleTimer] adds the idle-only gates (tour, coach spotlight, motion).
  void _recenterLocalIfIdle({required String reason, bool idleTimer = false}) {
    final controller = _controller;
    if (!mounted || _isDisposed || controller == null) {
      return;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return;
    }
    if (_cameraLevelSyncInFlight || _pinchPreviewActive) {
      return;
    }
    final ui = ref.read(mapMarkerUiProvider);
    if (ui.openProfile != null || ui.selectedUserId != null) {
      return;
    }
    if (ref.read(appOverlayManagerProvider) ||
        ref.read(challengeWizardProvider).isActive ||
        ref.read(growthHudOpenProvider)) {
      return;
    }
    if (idleTimer) {
      if (_mapPointersDown > 0 ||
          _hideMapMarkersForMiniApp ||
          ref.read(motionFreezesMapProvider) ||
          ref.read(shellInteractionLockProvider) ||
          tourFlowBlocksMapMarkerTaps(
            ref.read(postTabWalkthroughProvider).flow,
          )) {
        return;
      }
    }
    if (_cameraFollowedSearch || ref.read(mapPinSelfOnMapProvider)) {
      _log.info('[MAP_CENTER] $reason — dropping a stale focus, back on me');
      _clearSearchHighlight(recenterIfNeeded: true);
      return;
    }
    final Geographic cameraCenter;
    try {
      cameraCenter = controller.getCamera().center;
    } catch (_) {
      return;
    }
    final me = _userCenter();
    final offMeters = Geolocator.distanceBetween(
      cameraCenter.lat,
      cameraCenter.lon,
      me.lat,
      me.lon,
    );
    if (offMeters < MapMotionConstants.cameraRecenterMeters) {
      return;
    }
    _log.info(
      '[MAP_CENTER] $reason — camera ${offMeters.toStringAsFixed(0)} m off me, '
      'recentring',
    );
    unawaited(_syncCameraToUser());
  }

  /// World pan lifted: glide on with momentum like a native map. When a
  /// cluster / pin sits near where the glide would stop, the same glide is
  /// aimed to end on it — no hand-off to a separate animation.
  @override
  void _onWorldPanEnd(Velocity velocity) {
    final controller = _controller;
    if (controller == null || _isDisposed || !mounted) {
      return;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
      return;
    }
    if (_cameraLevelSyncInFlight || _pinchPreviewActive) {
      return;
    }
    final fingerVelocity = velocity.pixelsPerSecond;
    if (fingerVelocity.distance < WorldPanSnapTarget.flingMinSpeedPxPerSec) {
      return;
    }
    _startWorldFling(
      _worldFlingLandingVelocity(controller, fingerVelocity) ?? fingerVelocity,
    );
  }

  /// Velocity that ends the glide on a nearby cluster / pin, or null.
  Offset? _worldFlingLandingVelocity(
    MapController controller,
    Offset fingerVelocity,
  ) {
    if (fingerVelocity.distance < WorldPanSnapTarget.snapMinSpeedPxPerSec) {
      return null;
    }
    final size = _mapKey.currentContext?.size;
    if (size == null || size.isEmpty) {
      return null;
    }
    final presence = ref.read(mapPresenceProvider);
    final me = ref.read(userIdProvider)?.trim() ?? '';
    final targets = <Geographic>[
      if (presence.visibleBucket == MapPresenceBucket.global)
        for (final c in presence.clusters)
          Geographic(lat: c.latitude, lon: c.longitude),
      for (final f in _nativeMarkers.lastPaintedFriends)
        if (f.userId.trim() != me)
          Geographic(lat: f.latitude, lon: f.longitude),
    ];
    if (targets.isEmpty) {
      return null;
    }
    final List<Offset> screens;
    try {
      screens = controller.toScreenLocations(targets);
    } catch (e) {
      _log.fine('World snap projection failed: $e');
      return null;
    }
    final centre = size.center(Offset.zero);
    final index = WorldPanSnapTarget.pick(
      centre: centre,
      fingerVelocity: fingerVelocity,
      candidates: screens,
      snapRadiusPx: size.shortestSide * 0.3,
    );
    if (index == null) {
      return null;
    }
    _log.info(
      '[MAP_PAN] glide aimed at ${targets[index].lat.toStringAsFixed(3)},'
      '${targets[index].lon.toStringAsFixed(3)}',
    );
    return WorldPanSnapTarget.landingVelocity(
      centre: centre,
      candidate: screens[index],
    );
  }

  /// Momentum glide: frame by frame through the same pan path as the finger.
  Ticker? _worldFlingTicker;

  void _startWorldFling(Offset fingerVelocity) {
    _stopWorldFling();
    var velocity = fingerVelocity;
    var last = Duration.zero;
    final ticker = Ticker((elapsed) {
      final dtMs = (elapsed - last).inMicroseconds / 1000.0;
      last = elapsed;
      if (dtMs <= 0) {
        return;
      }
      velocity = WorldPanSnapTarget.decay(velocity, dtMs);
      if (velocity.distance < WorldPanSnapTarget.flingStopSpeedPxPerSec ||
          _isDisposed ||
          !mounted ||
          ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
        _stopWorldFling();
        return;
      }
      _panWorldCamera(velocity * (dtMs / 1000));
    });
    _worldFlingTicker = ticker;
    ticker.start();
  }

  void _stopWorldFling() {
    final ticker = _worldFlingTicker;
    _worldFlingTicker = null;
    ticker?.dispose();
  }

  // ── World pan (one finger, Global only) ────────────────────────────────
  //
  // The camera target is tracked here rather than read back from the map each
  // frame: moveCamera is async, so several updates would compute their delta
  // from the same stale centre and the map would stutter and drift. Degrees
  // per pixel are calibrated once per gesture through the projection, so the
  // point under the finger stays under the finger. Latitude is not linear on
  // the Mercator map (a pixel covers fewer degrees towards the poles), so the
  // vertical pan runs in Mercator y — in degrees it outran the finger and hit
  // the pole in one drag.

  /// Pan stops short of the poles, where Mercator stretches without bound.
  static const double _panMaxLat = 80.0;

  /// Panning asks the server who is in the new view — but only once the
  /// finger settles. A request per frame would hammer the socket for a view
  /// the player is still dragging past.
  static const Duration _panSettleDelay = Duration(milliseconds: 450);

  double? _panLonPerPx;

  double? _panMercYPerPx;

  /// Camera zoom when the drag began: every pan write keeps it.
  double? _panZoom;

  Geographic? _panTarget;

  bool _panWriteInFlight = false;

  bool _panWritePending = false;

  /// Drops any pan in flight so a late write cannot land after a recentre.
  @override
  void _cancelWorldPan() {
    _stopWorldFling();
    _panSettleTimer?.cancel();
    _panSettleTimer = null;
    _panLonPerPx = null;
    _panMercYPerPx = null;
    _panTarget = null;
    _panZoom = null;
    _panWritePending = false;
  }

  bool _calibrateWorldPan(MapController controller) {
    try {
      const probePx = 100.0;
      final camera = controller.getCamera();
      final size = _gestureListenerKey.currentContext?.size;
      if (size == null || size.isEmpty) {
        return false;
      }
      final centre = Offset(size.width / 2, size.height / 2);
      final here = controller.toLngLat(centre);
      final there = controller.toLngLat(
        centre + const Offset(probePx, probePx),
      );
      final lonPerPx = (there.lon - here.lon) / probePx;
      final mercYPerPx =
          (_mercatorY(there.lat) - _mercatorY(here.lat)) / probePx;
      if (lonPerPx == 0 || mercYPerPx == 0) {
        return false;
      }
      _panLonPerPx = lonPerPx;
      _panMercYPerPx = mercYPerPx;
      _panTarget = camera.center;
      _panZoom = camera.zoom;
      return true;
    } catch (e) {
      _log.fine('World pan calibration failed: $e');
      return false;
    }
  }

  static double _mercatorY(double lat) {
    final clamped = lat.clamp(-89.0, 89.0);
    return math.log(math.tan(math.pi / 4 + clamped * math.pi / 360));
  }

  static double _latFromMercatorY(double y) {
    return (2 * math.atan(math.exp(y)) - math.pi / 2) * 180 / math.pi;
  }

  /// World level only: drag the camera by a screen delta.
  @override
  void _panWorldCamera(Offset delta) {
    final controller = _controller;
    if (controller == null || _isDisposed || !mounted) {
      return;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
      return;
    }
    // A rung change owns the camera; a pan must not fight it.
    if (_cameraLevelSyncInFlight || _pinchPreviewActive) {
      return;
    }
    if (_panTarget == null && !_calibrateWorldPan(controller)) {
      return;
    }
    final lonPerPx = _panLonPerPx!;
    final mercYPerPx = _panMercYPerPx!;
    final from = _panTarget!;
    // Drag right → the world moves right → the camera moves west.
    final lat = _latFromMercatorY(_mercatorY(from.lat) - delta.dy * mercYPerPx)
        .clamp(-_panMaxLat, _panMaxLat);
    // Wrap: a long glide can cross the antimeridian, and an unwrapped
    // longitude collapses the presence bbox to zero width.
    final lon = ((from.lon - delta.dx * lonPerPx + 540) % 360) - 180;
    _panTarget = Geographic(lat: lat, lon: lon);
    _worldCameraPanned = true;
    unawaited(_flushWorldPan(controller));
    _scheduleWorldViewportRefresh();
  }

  Rect? _measureSelfPin() {
    final controller = _controller;
    if (_isDisposed || controller == null) {
      return null;
    }
    final rect = _nativeMarkers.selfFaceRect(controller);
    _log.info('[ATTR_TOUR] self pin rect=${rect ?? 'none'}');
    return rect;
  }

  /// One presence request per settle, for wherever the player stopped.
  void _scheduleWorldViewportRefresh() {
    _panSettleTimer?.cancel();
    _panSettleTimer = Timer(_panSettleDelay, () {
      _panSettleTimer = null;
      final target = _panTarget;
      if (target == null || _isDisposed || !mounted) {
        return;
      }
      if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
        return;
      }
      // Camera zoom too: a pan must never change it (tester saw "zoom out").
      double? zoom;
      try {
        zoom = _controller?.getCamera().zoom;
      } catch (_) {
        zoom = null;
      }
      _log.info(
        '[MAP_PAN] settled — asking who is at '
        '${target.lat.toStringAsFixed(3)},${target.lon.toStringAsFixed(3)} '
        'cameraZoom=${zoom?.toStringAsFixed(2) ?? '-'}',
      );
      ref
          .read(mapExplorationCenterProvider.notifier)
          .setCenter(target.lat, target.lon);
    });
  }

  /// One write at a time, always to the newest target.
  Future<void> _flushWorldPan(MapController controller) async {
    if (_panWriteInFlight) {
      _panWritePending = true;
      return;
    }
    _panWriteInFlight = true;
    try {
      while (true) {
        final target = _panTarget;
        if (target == null || _isDisposed || !mounted) {
          return;
        }
        _panWritePending = false;
        await controller.moveCamera(CameraUpdate.position(center: target));
        // iOS moveCamera keeps the camera's altitude, and MapLibre turns
        // altitude into zoom by latitude: a centre-only move north zoomed
        // World out (3.5 → 1.0 at 75°). Put the rung zoom back at the new
        // latitude (a no-op on Android, which keeps zoom). The zoom the drag
        // started at: Global zoomed in (a city after "+N") stays there.
        final zoom = _panZoom ?? MapViewportConstants.worldZoom;
        await controller.moveCamera(CameraUpdate.position(zoom: zoom));
        _settleGlobalZoom(zoom);
        if (!_panWritePending) {
          return;
        }
      }
    } catch (e) {
      _log.fine('World pan failed: $e');
    } finally {
      _panWriteInFlight = false;
    }
  }

  double? _pinchBaseZoom;

  /// Zoom the last pinch started from — a Global pinch that does not commit
  /// eases back here, not to the rung, so a friend focus is not thrown away.
  double? _lastPinchBaseZoom;

  double? _pinchPendingZoom;

  bool _pinchMoveInFlight = false;

  @override
  void _onPinchPreview(double scale) {
    if (_controller == null || _isDisposed || !mounted) {
      return;
    }
    // A pinch changes zoom, so the pan's degrees-per-pixel no longer hold.
    _cancelWorldPan();
    if (ref.read(motionFreezesMapProvider) || scale <= 0) {
      return;
    }
    final cam = _controller!.getCamera();
    final base = _pinchBaseZoom ??= cam.zoom;
    final localZoom = _zoomForLevel(MapZoomLevel.local, cam.center.lat);
    const worldZoom = MapViewportConstants.worldZoom;
    // Finger scale → zoom delta (2× spread = +1 zoom), bounded by the rungs.
    final zoom = (base + math.log(scale) / math.ln2).clamp(
      worldZoom,
      localZoom,
    );
    _pinchPreviewActive = true;
    _pinchPendingZoom = zoom;
    unawaited(_drainPinchPreview(localZoom: localZoom, worldZoom: worldZoom));
  }

  /// Coalesces preview frames: one native move in flight, newest zoom wins.
  Future<void> _drainPinchPreview({
    required double localZoom,
    required double worldZoom,
  }) async {
    if (_pinchMoveInFlight) {
      return;
    }
    _pinchMoveInFlight = true;
    try {
      while (_pinchPendingZoom != null &&
          _controller != null &&
          mounted &&
          !_isDisposed) {
        final zoom = _pinchPendingZoom!;
        _pinchPendingZoom = null;
        // Flatten pitch and unwind bearing as the camera nears Global.
        final span = localZoom - worldZoom;
        final t = span <= 0 ? 0.0 : ((localZoom - zoom) / span).clamp(0.0, 1.0);
        final pitch =
            MapViewportConstants.localPitch +
            (MapViewportConstants.globalPitch -
                    MapViewportConstants.localPitch) *
                t;
        final bearing =
            (_mapBearing +
                mapCompassShortestDeltaDeg(_mapBearing, 0) * t +
                360) %
            360;
        await _controller!.moveCamera(
          CameraUpdate.position(
            zoom: zoom,
            pitch: pitch,
            bearing: bearing,
            padding: _localCameraPadding(),
          ),
        );
      }
    } catch (e) {
      _log.fine('Pinch preview move failed: $e');
    } finally {
      _pinchMoveInFlight = false;
    }
  }

  @override
  void _onPinchPreviewEnd() {
    _pinchPendingZoom = null;
    _lastPinchBaseZoom = _pinchBaseZoom;
    _pinchBaseZoom = null;
    _pinchPreviewActive = false;
  }

  /// Pinch ended below threshold — ease back to the current rung, keeping the
  /// camera centre (search fly-to stays on the friend).
  @override
  Future<void> _snapBackToRung() async {
    if (_controller == null || _isDisposed || !mounted) {
      return;
    }
    final level = ref.read(mapZoomLevelNotifierProvider);
    final cam = _controller!.getCamera();
    final rungZoom = _zoomForLevel(level, cam.center.lat);
    // Global: a brushed second finger during a pan must not zoom the player
    // out of a friend focus — go back to where the pinch started.
    final baseZoom = _lastPinchBaseZoom;
    final zoom = level == MapZoomLevel.global && baseZoom != null
        ? baseZoom.clamp(
            rungZoom,
            _zoomForLevel(MapZoomLevel.local, cam.center.lat),
          )
        : rungZoom;
    try {
      await _flyCamera(
        _controller!,
        CameraUpdate.position(
          center: cam.center,
          zoom: zoom,
          pitch: _pitchForLevel(level),
          bearing: _bearingForLevel(level),
          padding: _localCameraPadding(),
        ),
        const Duration(milliseconds: 200),
      );
    } catch (e) {
      _log.fine('Pinch snap-back cancelled: $e');
    }
  }
}
