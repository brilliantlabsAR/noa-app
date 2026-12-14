part of 'package:noa/features/world/ui/pages/world_page.dart';

final _log = Logger('WorldPage');

/// Lay the pins out again once a turn settles this far from their layout,
/// or mid-turn once it is this far ([_pinRelayoutMidTurnDeg]). Their sizes
/// depend on the view, so laying out at every small step made them pop.
const double _pinRelayoutTurnDeg = 2;

const double _pinRelayoutMidTurnDeg = 30;

const _gestureClickSuppressWindow = Duration(milliseconds: 600);

// ── Idle recentre (Local only) ─────────────────────────────────────────
//
// Nothing else brings a parked Local camera back while the player stands
// still (GPS follow needs a real move), so ~10 s after the last touch the
// map eases back onto them when nothing on it holds focus.
const Duration _idleRecenterDelay = Duration(seconds: 10);

/// Fields shared by [_WorldPageState] and its part mixins.
mixin _WorldPageStateMixin on ConsumerState<WorldPage> {
  MapController? _controller;

  bool _isDisposed = false;

  /// Bumps on each camera sync so superseded animateCamera cancels are ignored.
  int _cameraSyncGeneration = 0;

  /// True while [_syncCameraToUser] is animating a rung change.
  /// Compass bearing must not interrupt with stale [cam.zoom] mid-transition.
  bool _cameraLevelSyncInFlight = false;

  /// Local compass bearing (degrees). Global forces 0.
  double _mapBearing = 0;

  /// Camera bearing the map pins were last laid out for. Who stands in
  /// front of whom, the "+N" and the pile line-ups depend on it, so a turn
  /// this far from it lays them out again ([_pinRelayoutTurnDeg]).
  double? _pinsLaidOutAtBearing;

  bool _bearingMoveInFlight = false;

  /// Last camera-followed user center (meters gate for bearing-only updates).
  Geographic? _lastSyncedUserCenter;

  /// A live fix landed while a rung / sync animation owned the camera. It is
  /// re-applied once that animation settles — a stationary player gets no
  /// further fix, so the map would otherwise open on the saved last-walk fix
  /// with the pin drawn somewhere else.
  bool _recenterAfterSync = false;

  /// False until a camera sync used a live GPS fix rather than the saved
  /// last-walk fix; the first live fix always recentres, whatever the gap.
  bool _syncedToLiveFix = false;

  DateTime? _lastBearingUpdateAt;

  /// Seeded from last-known / persisted GPS — never hardcode a country.
  Geographic? _initialCenter;

  double _currentZoom = MapViewportConstants.localZoomFallback;

  double _mapSizePx = 0;

  /// Stable instance — MapLibre Android rewrites native prefs on new options.
  MapOptions? _cachedMapOptions;

  /// Temporary pin for a search hit outside current presence markers.
  FriendLocation? _searchPin;

  /// Search hit injected into a cluster (not among backend representatives).
  FriendSearchUser? _clusterInjectUser;

  String? _clusterInjectCellId;

  /// Camera was flown to a search hit — empty-map tap recenters on me.
  bool _cameraFollowedSearch = false;

  /// MiniApp tab: clear native SymbolLayer pins (map stays mounted).
  bool _hideMapMarkersForMiniApp = false;

  /// Native SymbolLayer pins (solos + clusters).
  final WorldNativeMarkerController _nativeMarkers =
      WorldNativeMarkerController();

  /// Posts & Chat speech bubbles (their own source + layers above pins).
  final WorldPostBubbleLayer _postBubbles = WorldPostBubbleLayer();

  /// Suppresses the synthetic click emitted at the end of every camera move.
  DateTime? _lastCameraMove;

  // ── Profile overlay scale-origin tracking ─────────────────────────────
  final _mapKey = GlobalKey();

  final _gestureListenerKey = GlobalKey();

  // ── Two-finger pinch snap (does not claim 1-finger PageView swipes) ───
  late final WorldMapGestureHandler _gestures = WorldMapGestureHandler(
    ref: ref,
    isProfileOpen: () => ref.read(mapMarkerUiProvider).openProfile != null,
    onMapTap: _onFlutterMapTap,
    onPinchPreview: _onPinchPreview,
    onPinchPreviewEnd: _onPinchPreviewEnd,
    onPinchSnapBack: _snapBackToRung,
    onMapPan: _panWorldCamera,
    onMapPanEnd: _onWorldPanEnd,
    isMapOff: () => ref.read(locationGateProvider).isOff,
    onMapOffTap: () => ref.read(mapLocationOffTapProvider.notifier).tapped(),
  );

  Timer? _idleRecenterTimer;

  int _mapPointersDown = 0;

  /// True once the player has dragged the World map away from their avatar.
  /// Pinching back to Local returns them to it.
  bool _worldCameraPanned = false;

  Timer? _panSettleTimer;

  // ── Live pinch preview (camera follows fingers, rung snaps on release) ──
  bool _pinchPreviewActive = false;

  /// Pin waiting for the switch to Local to settle (see [_showPinOnLocal]).
  FriendLocation? _pendingLocalPin;

  // Implemented in this class or its other part mixins.
  MapBearingFollower get _bearingFollower;
  void _onWorldPanEnd(Velocity velocity);
  void _cancelWorldPan();
  void _panWorldCamera(Offset delta);
  void _onPinchPreview(double scale);
  void _onPinchPreviewEnd();
  Future<void> _snapBackToRung();
  Future<void> _onFlutterMapTap(Offset gestureLocal);
  Geographic _userCenter();
  double _zoomForLevel(MapZoomLevel level, double lat);
  double _pitchForLevel(MapZoomLevel level);
  double _bearingForLevel(MapZoomLevel level);
  EdgeInsets _localCameraPadding();
  Future<void> _flyCamera(
    MapController controller,
    CameraUpdate update,
    Duration duration,
  );
  Future<void> _syncCameraToUser({
    // ignore: unused_element_parameter
    bool instant = false,
    // ignore: unused_element_parameter
    Duration? nativeDuration,
  });
  void _backToWorldView(MapZoomLevel level);
  bool _canTapMarker(FriendLocation friend, MapZoomLevel level);
  void _clearSearchHighlight({required bool recenterIfNeeded});
  void _relayoutCrowdOnZoomOut(CameraPosition camera);
  void _relayoutCrowdWhenIdle();
  void _settleGlobalZoom(double zoom);
  List<FriendLocation> _friendsNearClick(double lat, double lon);
  Future<void> _focusOnFriend({
    required double lat,
    required double lng,
    double? zoom,
  });
  double _cameraZoomOr(double fallback);
  void _showPinOnLocal(FriendLocation pin);
  void _schedulePostsArea();
}
