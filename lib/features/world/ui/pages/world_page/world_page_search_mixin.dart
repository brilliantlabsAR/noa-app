part of 'package:noa/features/world/ui/pages/world_page.dart';

/// Back to world view, crowd relayout, search highlight and focus on a friend.
mixin _WorldPageSearchMixin on ConsumerState<WorldPage>, _WorldPageStateMixin {
  /// Global zoomed in (a pinch or a face tap): a tap on the empty map goes
  /// back to the world view over the same place ([_settleGlobalInPlace]).
  @override
  void _backToWorldView(MapZoomLevel level) {
    final controller = _controller;
    if (level != MapZoomLevel.global || controller == null || _cameraFlying) {
      return;
    }
    final CameraPosition camera;
    try {
      camera = controller.getCamera();
    } catch (_) {
      return;
    }
    if (camera.zoom <
        _zoomForLevel(MapZoomLevel.global, camera.center.lat) + 1) {
      return;
    }
    unawaited(_settleGlobalInPlace());
  }

  /// Local: users + NPCs. Global: all non-NPC markers + cluster avatars.
  @override
  bool _canTapMarker(FriendLocation friend, MapZoomLevel level) {
    return WorldMarkerTapPolicy.canTap(friend, level);
  }

  @override
  void _clearSearchHighlight({required bool recenterIfNeeded}) {
    final markerUi = ref.read(mapMarkerUiProvider);
    // NPC/friend focus pinned self as a native marker and panned the camera —
    // deselect must restore the hero avatar and recenter on me.
    final pinnedSelf = ref.read(mapPinSelfOnMapProvider);
    final shouldRecenter =
        recenterIfNeeded && (_cameraFollowedSearch || pinnedSelf);
    if (markerUi.selectedUserId == null &&
        markerUi.openProfile == null &&
        _searchPin == null &&
        _clusterInjectUser == null &&
        !shouldRecenter) {
      return;
    }
    ref.read(mapMarkerUiProvider.notifier).clearHighlight();
    ref.read(mapPinSelfOnMapProvider.notifier).setEnabled(false);
    if (pinnedSelf) {
      // Hero avatar owns me again — drop the native twin and repaint pins.
      _nativeMarkers.invalidateSyncKey();
      final me = ref.read(userIdProvider)?.trim() ?? '';
      if (me.isNotEmpty) {
        unawaited(_nativeMarkers.stripSelfPin(me));
      }
    }
    setState(() {
      _searchPin = null;
      _clusterInjectUser = null;
      _clusterInjectCellId = null;
      _cameraFollowedSearch = false;
    });
    if (shouldRecenter) {
      _releaseCameraFocus();
    }
  }

  /// A focus on someone is over (their card closed, or they were
  /// deselected). Local goes back to the player, who stands at the centre
  /// there. Global stays over the place being looked at: flying home to our
  /// own avatar after every card threw away where the player had browsed to.
  void _releaseCameraFocus() {
    if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
      unawaited(_settleGlobalInPlace());
      return;
    }
    ref.read(mapExplorationCenterProvider.notifier).clear();
    unawaited(_syncCameraToUser());
  }

  /// The zoom the pins are laid out for. On Global the crowd keeps the
  /// layout it has while the camera zooms in (faces are drawn as screen
  /// steps beside their people, so they stay beside them while the map
  /// grows under them; within a half step faces may touch) and is laid out
  /// again once the camera rests
  /// ([_relayoutCrowdWhenIdle]); zooming out it follows the camera
  /// ([_relayoutCrowdOnZoomOut]), so faces never pile up.
  double _syncZoomFor(MapZoomLevel level) {
    final controller = _controller;
    if (level != MapZoomLevel.global || controller == null) {
      return _currentZoom;
    }
    if (_cameraLevelSyncInFlight) {
      // Flying in from another rung: [_currentZoom] is where it lands. The
      // crowd is laid out once for that, not at every half step on the way.
      _crowdLayoutZoom = _currentZoom;
      return _currentZoom;
    }
    final double camera;
    try {
      camera = controller.getCamera().zoom;
    } catch (_) {
      return _currentZoom;
    }
    final held = _crowdLayoutZoom;
    // Our own camera moves (centring on a tapped face) dip the zoom on the
    // way: the crowd keeps its layout through them instead of blinking.
    if (held != null && _cameraFlying) {
      return held;
    }
    if (held == null || camera < held) {
      _crowdLayoutZoom = camera;
      return camera;
    }
    return held;
  }

  /// The zoom the Global crowd is laid out for (see [_syncZoomFor]).
  double? _crowdLayoutZoom;

  /// Zooming out past the crowd's half zoom step: lay it out again now, or
  /// faces from different places would slide into each other.
  @override
  void _relayoutCrowdOnZoomOut(CameraPosition camera) {
    final held = _crowdLayoutZoom;
    if (_isDisposed ||
        !mounted ||
        held == null ||
        _cameraFlying ||
        _cameraLevelSyncInFlight ||
        ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
      return;
    }
    if (MapCrowdLayout.layoutZoom(camera.zoom) <
        MapCrowdLayout.layoutZoom(held)) {
      setState(() {});
    }
  }

  /// The camera came to rest on Global at another half zoom step: lay the
  /// crowd out for it once (more room zoomed in: people waiting in a "+N"
  /// get a face).
  @override
  void _relayoutCrowdWhenIdle() {
    final controller = _controller;
    final held = _crowdLayoutZoom;
    if (_isDisposed ||
        !mounted ||
        controller == null ||
        held == null ||
        ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
      return;
    }
    final double camera;
    try {
      camera = controller.getCamera().zoom;
    } catch (_) {
      return;
    }
    if (MapCrowdLayout.layoutZoom(camera) == MapCrowdLayout.layoutZoom(held)) {
      // Zoomed in, faces that came on screen are checked against the water
      // the map draws (they were laid out while off screen).
      if (camera >= WorldNativeMarkerCrowd.drawnWaterMinZoom) {
        _nativeMarkers.recheckDrawnWater();
        setState(() {});
      }
      return;
    }
    setState(() => _crowdLayoutZoom = camera);
  }

  /// The camera is going back to the Global rung [zoom]: lay the pins out
  /// for it from now on (a lower zoom stays clear on the way there).
  @override
  void _settleGlobalZoom(double zoom) {
    if (_isDisposed || !mounted || _currentZoom == zoom) {
      return;
    }
    setState(() => _currentZoom = zoom);
    ref.read(mapCameraZoomProvider.notifier).setZoom(zoom);
  }

  /// Global: same centre, zoom eased back to the Global rung (a focus zooms
  /// in). The spot becomes the presence viewport, as after a pan.
  Future<void> _settleGlobalInPlace() async {
    final controller = _controller;
    if (controller == null || _isDisposed || !mounted) {
      return;
    }
    _cancelWorldPan();
    final Geographic center;
    try {
      center = controller.getCamera().center;
    } catch (e, st) {
      _log.fine('settleGlobalInPlace: no camera', e, st);
      return;
    }
    // Pinching back to Local still takes the player home.
    _worldCameraPanned = true;
    ref
        .read(mapExplorationCenterProvider.notifier)
        .setCenter(center.lat, center.lon);
    final globalZoom = _zoomForLevel(MapZoomLevel.global, center.lat);
    // The crowd is laid out for where the camera is going at once, so it
    // closes up as the camera flies out instead of piling up.
    if (mounted && (_crowdLayoutZoom ?? 0) > globalZoom) {
      setState(() => _crowdLayoutZoom = globalZoom);
    }
    _settleGlobalZoom(globalZoom);
    final fromZoom = _cameraZoomOr(globalZoom);
    _cameraFlights++;
    try {
      await _flyCamera(
        controller,
        CameraUpdate.position(
          center: center,
          zoom: globalZoom,
          bearing: 0,
          pitch: _pitchForLevel(MapZoomLevel.global),
        ),
        _flyDuration(fromZoom, globalZoom),
      );
    } catch (e, st) {
      _log.fine('settleGlobalInPlace failed', e, st);
    }
    _cameraFlights--;
  }

  FriendLocation _friendLocationFromSearch(FriendSearchUser user) {
    return friendLocationFromSearchUser(user);
  }

  @override
  List<FriendLocation> _friendsNearClick(double lat, double lon) {
    // A Global crowd draws everyone but its pins away from their real point.
    final crowdPins =
        ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global
        ? _nativeMarkers.crowdPinnedIds
        : null;
    final painted = crowdPins == null
        ? _nativeMarkers.lastPaintedFriends
        : [
            for (final f in _nativeMarkers.lastPaintedFriends)
              if (crowdPins.contains(f.userId)) f,
          ];
    if (painted.isEmpty) {
      return const [];
    }

    final tapRadiusSq = WorldMarkerMetrics.tapRadiusSqForZoom(_currentZoom);
    final matches = <FriendLocation>[];
    for (final f in painted) {
      if (WorldMarkerMetrics.distSqFromClick(f, lat, lon) < tapRadiusSq) {
        matches.add(f);
      }
    }
    matches.sort(
      (a, b) => WorldMarkerMetrics.distSqFromClick(
        a,
        lat,
        lon,
      ).compareTo(WorldMarkerMetrics.distSqFromClick(b, lat, lon)),
    );
    return matches;
  }

  /// Nearest presence cluster to [lat]/[lng], or null if none within range.
  MapPresenceCluster? _nearestClusterForSearch({
    required double lat,
    required double lng,
    required List<MapPresenceCluster> clusters,
  }) {
    MapPresenceCluster? best;
    var bestMeters = double.infinity;
    for (final c in clusters) {
      final meters = Geolocator.distanceBetween(
        lat,
        lng,
        c.latitude,
        c.longitude,
      );
      if (meters < bestMeters) {
        bestMeters = meters;
        best = c;
      }
    }
    if (best == null) {
      return null;
    }
    if (bestMeters > MapClusterConstants.searchInjectMaxMeters) {
      return null;
    }
    return best;
  }

  @override
  Future<void> _focusOnFriend({
    required double lat,
    required double lng,
    double? zoom,
  }) async {
    if (_controller == null || _isDisposed || !mounted) {
      return;
    }
    // The fly-to moves the camera and zoom — a stale pan target / px scale
    // would snap the next one-finger drag back to the old spot.
    _cancelWorldPan();
    final level = ref.read(mapZoomLevelNotifierProvider);
    final isGlobal = level == MapZoomLevel.global;
    // Local/Home: pan only; keep rung zoom for NPC scale.
    // World: optional focus zoom + exploration center.
    // Global: never zoom out on a tap (a tap in a city already shown at
    // city level stays there).
    final targetZoom = isGlobal
        ? math.max(
            zoom ?? MapClusterConstants.selectedFriendFocusZoom,
            _cameraZoomOr(_currentZoom),
          )
        : _currentZoom;

    if (!isGlobal) {
      // Pin self at GPS so PersistentAvatar doesn't follow the camera.
      ref.read(mapPinSelfOnMapProvider.notifier).setEnabled(true);
    }

    _cameraFlights++;
    try {
      await _flyCamera(
        _controller!,
        CameraUpdate.position(
          center: Geographic(lat: lat, lon: lng),
          zoom: targetZoom,
          bearing: isGlobal ? 0 : _mapBearing,
          pitch: _pitchForLevel(level),
        ),
        _flyDuration(_cameraZoomOr(_currentZoom), targetZoom),
      );
    } catch (e) {
      final msg = e.toString();
      if (e is TimeoutException ||
          msg.contains('cancelled') ||
          msg.contains('canceled') ||
          msg.contains('Map camera movement cancelled') ||
          msg.contains('Future not completed')) {
        _log.fine('Friend focus camera cancelled: $e');
        _cameraFlights--;
        return;
      }
      _cameraFlights--;
      rethrow;
    }
    _cameraFlights--;
    if (mounted) {
      // A rebuild after the fly: Local lays its pins out for the new zoom
      // now; the Global crowd keeps its layout until the camera rests.
      setState(() => _currentZoom = targetZoom);
      ref.read(mapCameraZoomProvider.notifier).setZoom(targetZoom);
      // Keep presence / scale relative to focused subject.
      ref.read(mapExplorationCenterProvider.notifier).setCenter(lat, lng);
    }
  }

  /// A focus fly or the ease back is running: the crowd keeps its layout
  /// (see [_syncZoomFor]), so nothing changes under the moving camera.
  /// A count, so one fly cancelled by the next does not clear it early.
  bool get _cameraFlying => _cameraFlights > 0;

  int _cameraFlights = 0;

  /// Longer the further the zoom goes (world → city ≈ 1.1 s), so the move
  /// reads as one smooth fly and the city's map tiles start loading on the
  /// way in; a short hop stays quick.
  Duration _flyDuration(double fromZoom, double toZoom) {
    final steps = (toZoom - fromZoom).abs();
    final ms = (320 + steps * 115).clamp(320, 1200).round();
    return Duration(milliseconds: ms);
  }

  /// The camera's zoom now, or [fallback] when there is no camera yet.
  @override
  double _cameraZoomOr(double fallback) {
    final controller = _controller;
    if (controller == null) {
      return fallback;
    }
    try {
      return controller.getCamera().zoom;
    } catch (_) {
      return fallback;
    }
  }

  /// Search row: enlarge avatar only. Second tap on marker opens sheet.
  /// Prefer boosting inside a nearby cluster (no ghost pin). Empty-map tap
  /// clears inject / selection and recenters on me.
  void _highlightFromSearch(
    FriendSearchUser user,
    List<FriendLocation> friends,
  ) {
    if (user.isNpc) {
      return;
    }
    final match = friends.where((f) => f.userId == user.userId).firstOrNull;
    final clusters = ref.read(mapPresenceProvider).clusters;
    final clusterHit = clusters
        .where((c) => c.containsUser(user.userId))
        .firstOrNull;
    final lat = match?.latitude ?? user.latitude ?? clusterHit?.latitude;
    final lng = match?.longitude ?? user.longitude ?? clusterHit?.longitude;
    final inViewportSolo = match != null;

    FriendSearchUser? injectUser;
    String? injectCellId;
    FriendLocation? pin;
    double? focusLat;
    double? focusLng;

    if (clusterHit != null) {
      // Already a representative — show largest inside that cluster.
      focusLat = clusterHit.latitude;
      focusLng = clusterHit.longitude;
    } else if (!inViewportSolo && lat != null && lng != null) {
      final nearest = _nearestClusterForSearch(
        lat: lat,
        lng: lng,
        clusters: clusters,
      );
      if (nearest != null) {
        // Not among the N representatives — temporarily add as largest.
        injectUser = user;
        injectCellId = nearest.cellId;
        focusLat = nearest.latitude;
        focusLng = nearest.longitude;
      } else {
        // No nearby cluster — fall back to a solo search pin.
        final base = _friendLocationFromSearch(user);
        pin = FriendLocation(
          userId: base.userId,
          name: base.name,
          avatar: base.avatar,
          avatarId: base.avatarId,
          avatarVersion: base.avatarVersion,
          avatarThumb: base.avatarThumb,
          avatarThumbId: base.avatarThumbId,
          pendingShadowId: base.pendingShadowId,
          latitude: lat,
          longitude: lng,
          isActive: true,
          relationship: base.relationship,
          challengeCount: base.challengeCount,
          isGenesisCompleted: base.isGenesisCompleted,
          genesisOnboardingStep: base.genesisOnboardingStep,
          friendRequestId: base.friendRequestId,
          growth: base.growth,
          rank: base.rank,
          wins: base.wins,
          losses: base.losses,
          isNpc: base.isNpc,
          isUserCreatedNpc: base.isUserCreatedNpc,
          npcCreatorId: base.npcCreatorId,
        );
        focusLat = lat;
        focusLng = lng;
      }
    }

    final flyLat = focusLat;
    final flyLng = focusLng;
    final shouldFly = !inViewportSolo && flyLat != null && flyLng != null;

    setState(() {
      ref.read(mapMarkerUiProvider.notifier)
        ..recordTapDown(Alignment.center)
        ..selectUser(user.userId);
      _searchPin = pin;
      _clusterInjectUser = injectUser;
      _clusterInjectCellId = injectCellId;
      _cameraFollowedSearch = shouldFly;
    });

    if (flyLat != null && flyLng != null && shouldFly) {
      unawaited(_focusOnFriend(lat: flyLat, lng: flyLng));
    }
  }

  /// Flies Local to [pin] and draws it there (My NPCs → location). Global
  /// first switches to Local; the fly runs once that rung animation ends so
  /// the two camera moves do not fight. A tap away clears the pin and
  /// recentres on the player ([_clearSearchHighlight]).
  @override
  void _showPinOnLocal(FriendLocation pin) {
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      _pendingLocalPin = pin;
      ref
          .read(mapZoomLevelNotifierProvider.notifier)
          .setLevel(MapZoomLevel.local);
      return;
    }
    ref.read(mapMarkerUiProvider.notifier).clearHighlight();
    setState(() {
      _searchPin = pin;
      _clusterInjectUser = null;
      _clusterInjectCellId = null;
      _cameraFollowedSearch = true;
    });
    unawaited(_focusOnFriend(lat: pin.latitude, lng: pin.longitude));
  }
}
