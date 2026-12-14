import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_camera_zoom_provider.dart';
import 'package:noa/features/world/providers/map_exploration_center_provider.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/services/map_presence_store.dart';
import 'package:noa/features/world/services/map_view_keepalive.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';
import 'package:noa/features/world/utils/local_placements_frame_tracker.dart';
import 'package:noa/features/world/utils/map_challenge_count_carry.dart';
import 'package:noa/features/world/utils/player_npc_pin_placement.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/npc_challenge_payload.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/realtime/map_realtime_transport.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';

final _log = Logger('MapPresence');

/// Cluster representative soft identity — same ids in order and no change in
/// presence identity (challengeCount, relationship, coords); ignores signed
/// avatar URL churn so unchanged Global refetches do not flicker.
bool mapClusterRepsIdentityEqual(
  List<FriendSearchUser> a,
  List<FriendSearchUser> b,
) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (!a[i].presenceIdentityEquals(b[i])) {
      return false;
    }
  }
  return true;
}

/// In-memory view for map markers — one visible bucket at a time.
///
/// Global and local payloads are cached separately in [MapPresenceStore];
/// switching Local ↔ Global (pinch / controls) only swaps which bucket is painted.
class MapPresenceState {
  final MapPresenceBucket visibleBucket;
  final String? globalRequestId;
  final String? localRequestId;
  final bool globalLoading;
  final bool localLoading;
  final int? batchIndex;
  final int? batchCount;

  /// Solo users for the visible bucket (global: `users[]`; local: placements).
  /// Never includes cluster representatives (those live in [clusters]).
  final List<FriendSearchUser> users;

  /// Global viewport clusters only; empty while Local/Home is visible.
  final List<MapPresenceCluster> clusters;

  /// Bumped only when visible markers change — consumers can `select`.
  final int revision;

  const MapPresenceState({
    this.visibleBucket = MapPresenceBucket.local,
    this.globalRequestId,
    this.localRequestId,
    this.globalLoading = false,
    this.localLoading = false,
    this.batchIndex,
    this.batchCount,
    this.users = const [],
    this.clusters = const [],
    this.revision = 0,
  });

  bool get loading =>
      visibleBucket == MapPresenceBucket.global ? globalLoading : localLoading;

  MapPresenceState copyWith({
    MapPresenceBucket? visibleBucket,
    String? globalRequestId,
    String? localRequestId,
    bool? globalLoading,
    bool? localLoading,
    int? batchIndex,
    int? batchCount,
    List<FriendSearchUser>? users,
    List<MapPresenceCluster>? clusters,
    int? revision,
  }) {
    return MapPresenceState(
      visibleBucket: visibleBucket ?? this.visibleBucket,
      globalRequestId: globalRequestId ?? this.globalRequestId,
      localRequestId: localRequestId ?? this.localRequestId,
      globalLoading: globalLoading ?? this.globalLoading,
      localLoading: localLoading ?? this.localLoading,
      batchIndex: batchIndex ?? this.batchIndex,
      batchCount: batchCount ?? this.batchCount,
      users: users ?? this.users,
      clusters: clusters ?? this.clusters,
      revision: revision ?? this.revision,
    );
  }
}

/// Batched global_map_users + local placements → dual MMKV → markers.
///
/// Friend / social / challenge field changes update a **single** MMKV user
/// JSON via [MapPresenceStore.patchRelationship] — never re-request
/// `update.users.list` for those events.
class MapPresenceNotifier extends Notifier<MapPresenceState> {
  Timer? _debounce;
  bool _requestInFlight = false;
  bool _requestPending = false;

  /// Global soft refresh: the bucket is rebuilt when the first batch of this
  /// request arrives — never at request time — so markers stay painted while
  /// the refresh is in flight (no empty flash), and stale off-viewport rows
  /// are still dropped once fresh data lands.
  String? _globalClearPendingForRequestId;

  /// Bbox of the Global request in flight / last answered. A complete reply
  /// only settles pins inside it — pins from other regions the player panned
  /// through stay cached, so panning back paints them at once instead of
  /// blinking them out and refetching.
  ({double n, double e, double w, double s})? _lastGlobalRequestBbox;

  bool _inLastGlobalBbox(double? lat, double? lng) {
    final bbox = _lastGlobalRequestBbox;
    if (bbox == null || lat == null || lng == null) {
      return true;
    }
    return lat <= bbox.n && lat >= bbox.s && lng <= bbox.e && lng >= bbox.w;
  }

  /// User ids upserted for the in-flight global request (multi-batch).
  final Set<String> _globalSeenIdsForRequest = <String>{};

  /// Local soft refresh: first batch for this [clientRequestId] starts
  /// category-scoped replace (NPCs and/or humans) — never a full bucket wipe.
  String? _localClearPendingForRequestId;

  /// Which categories the in-flight local request has delivered; a category
  /// it never delivers is dropped once both frames are in (or on timeout).
  final _localFrames = LocalPlacementsFrameTracker();

  /// Cancels when the local reply completes or times out.
  Timer? _localResponseWatchdog;

  /// Automatic re-asks after an incomplete local reply; reset on a complete
  /// reply or a Local↔Global crossing.
  int _localPresenceRetries = 0;

  /// Last Global request origin/time — repeats inside the refresh window with
  /// the same bbox are skipped unless [_forceNextGlobal].
  DateTime? _lastGlobalRequestAt;
  double? _lastGlobalRequestLat;
  double? _lastGlobalRequestLng;
  bool _forceNextGlobal = false;

  /// Last local NPC fetch position — avoids duplicate WS hits when a re-request
  /// lands at the same GPS fix.
  double? _lastLocalFetchLat;
  double? _lastLocalFetchLng;

  /// In-memory fallback if MMKV local is empty after a Global round-trip.
  /// Reset whenever a fresh local reply removes rows so it never resurrects them.
  List<FriendSearchUser> _lastLocalUsers = const [];

  /// Hold last good Global paint so empty MMKV on enter World does not wipe peers.
  List<FriendSearchUser> _lastGlobalUsers = const [];
  List<MapPresenceCluster> _lastGlobalClusters = const [];

  /// Cancels when `global_map_users` arrives or mode leaves World.
  Timer? _globalResponseWatchdog;

  /// Retries after [MapViewportConstants.globalPresenceResponseTimeout].
  int _globalPresenceRetries = 0;

  /// Set while backgrounded when a request/repaint was suppressed — one fresh
  /// snapshot fires on resume instead of replaying buffered work.
  bool _resumeRefreshPending = false;

  /// Background policy: no `update.users.list` traffic and no marker repaints
  /// for an invisible viewport. WS itself + location pushes keep running.
  bool get _isForeground => ref.read(appStateManagerProvider).isForeground;

  @override
  MapPresenceState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _cancelGlobalResponseWatchdog();
      _cancelLocalResponseWatchdog();
    });

    // Fresh build (first start or the logout sweep): drop the in-memory
    // repaint holds — they back up an empty cache with the last paint, and
    // after a logout that paint is the previous account's people and NPCs.
    _lastLocalUsers = const [];
    _lastGlobalUsers = const [];
    _lastGlobalClusters = const [];

    MapPresenceStore.hydrate();

    final bucket = ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global
        ? MapPresenceBucket.global
        : MapPresenceBucket.local;

    // The open map on the server: live posts and map refreshes while still.
    final viewKeepalive = MapViewKeepalive(
      send: ref.read(mapRealtimeTransportProvider).sendMapView,
    );
    ref.onDispose(viewKeepalive.dispose);
    void syncMapView() => viewKeepalive.update(
      open: ref.read(mapHomeSurfaceActiveProvider) && _isForeground,
      map: resolveRealtimeMapModeFromRef(ref),
    );
    ref.listen(mapHomeSurfaceActiveProvider, (prev, next) {
      syncMapView();
      // Back on the map: the view was closed, and a keepalive cannot reopen
      // it, so ask the list again (it registers the view).
      if (next && prev == false) {
        _forceNextGlobal = true;
        _lastLocalFetchLat = null;
        _lastLocalFetchLng = null;
        _schedulePresenceRequest();
      }
    });

    ref.listen(mapUserLocationNotifierProvider, (_, _) {
      _schedulePresenceRequest();
    });
    ref.listen(mapZoomLevelNotifierProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      syncMapView();
      _onVisibleModeMaybeChanged();
      // Pinch must not wait on the GPS debounce — paint cache + hit WS now.
      // Local↔Global swaps buckets; Global waits for camera settle (see
      // [_isGlobalCameraSettled]) then requests.
      final crossedGlobal =
          (prev == MapZoomLevel.global) != (next == MapZoomLevel.global);
      if (crossedGlobal) {
        _globalPresenceRetries = 0;
        _localPresenceRetries = 0;
        _cancelGlobalResponseWatchdog();
        if (next == MapZoomLevel.global) {
          // Entering Global: drop Local NPCs, paint cached global (may be empty).
          _paintGlobalCache(forceRevision: true);
        } else {
          // Leaving Global: stop global spinner and force Local paint
          // (do not wait for WS — MMKV local already has NPCs/nearby).
          state = state.copyWith(globalLoading: false);
          _paintLocalCache(forceRevision: true);
        }
      } else {
        // Same rung re-emitted: bump paint so markers rebuild.
        _paintLocalCache(forceRevision: true);
      }
      if (next == MapZoomLevel.global) {
        _schedulePresenceRequest();
      } else {
        unawaited(_requestPresenceList());
      }
    });
    // Camera zoom is irrelevant to the Global request (bbox is GPS-centred and
    // the request zoom is the rung's), so no camera listener here.
    ref.listen(mapExplorationCenterProvider, (prev, next) {
      if (resolveRealtimeMapModeFromRef(ref) != RealtimeMapModes.global) {
        return;
      }
      // Search fly-to / clear moves the bbox centre — bypass the dedupe.
      _forceNextGlobal = true;
      unawaited(_requestPresenceList());
    });
    // Unread NPC invites light that NPC's (!) (the rows a tap opens the Y/N
    // prompt from). `container.listen`: the inbox notifier is fed by the
    // message router, which reads this provider.
    final inviteSub = ref.container.listen<List<InboxNotification>>(
      notificationsListProvider.select((s) => s.items),
      (_, items) => unawaited(_applyNpcInviteSlugs(items)),
      fireImmediately: true,
    );
    ref.onDispose(inviteSub.close);
    ref.listen(realtimeConnectionServiceProvider.select((s) => s.isConnected), (
      prev,
      next,
    ) {
      if (next && prev != true) {
        _forceNextGlobal = true;
        // Frames sent before the socket authenticated are lost (cold start
        // enqueues over HTTP), so the same-area skip must not swallow this
        // Local re-ask while cached NPCs exist.
        _lastLocalFetchLat = null;
        _lastLocalFetchLng = null;
        _schedulePresenceRequest();
      }
    });
    // Resume with a single fresh snapshot — covers the socket-never-dropped
    // case (isConnected listener above only fires on reconnect).
    ref.listen(appStateManagerProvider.select((s) => s.isForeground), (
      prev,
      next,
    ) {
      syncMapView();
      if (next && prev == false) {
        final hadSuppressedWork = _resumeRefreshPending;
        _resumeRefreshPending = false;
        if (hadSuppressedWork) {
          // Bypass the same-position skip so the snapshot really fires.
          _lastLocalFetchLat = null;
          _lastLocalFetchLng = null;
          // Placements may have landed in MMKV while backgrounded without a
          // revision bump. WS can reply "unchanged" and skip paint — Global→
          // Local worked only because it forces _paintLocalCache. Paint now.
          if (state.visibleBucket == MapPresenceBucket.global) {
            _paintGlobalCache(forceRevision: true);
          } else {
            _paintLocalCache(forceRevision: true);
          }
        }
        _log.info(
          'App resumed — refreshing map presence snapshot '
          '(suppressed=$hadSuppressedWork)',
        );
        _forceNextGlobal = true;
        // Socket down: the reconnect listener above sends the snapshot once
        // it authenticates (a send now would go over HTTP and its reply be
        // lost, then reconnect would ask again).
        if (!ref.read(realtimeConnectionServiceProvider).isConnected) {
          _lastLocalFetchLat = null;
          _lastLocalFetchLng = null;
          return;
        }
        unawaited(_requestPresenceList());
      }
    });

    syncMapView();
    Future.microtask(_schedulePresenceRequest);

    // Local paints the local MMKV bucket; Global paints the global cache.
    return MapPresenceState(
      visibleBucket: bucket,
      users: _usersForBucket(bucket),
      clusters: bucket == MapPresenceBucket.global
          ? MapPresenceStore.readClusters()
          : const [],
    );
  }

  /// Reload visible users/clusters from MMKV after a local relationship patch.
  void refreshVisibleFromStore() {
    if (!ref.mounted) {
      return;
    }
    final bucket = state.visibleBucket;
    final cached = _usersForBucket(bucket);
    final clusters = bucket == MapPresenceBucket.global
        ? MapPresenceStore.readClusters()
        : const <MapPresenceCluster>[];
    state = state.copyWith(
      users: cached,
      clusters: clusters,
      revision: state.revision + 1,
    );
  }

  /// Map pin portrait of the local NPC [profileSlug] (placements send the
  /// slug as `username` / `avatar_name`). Reads the saved local bucket, so it
  /// works while the map shows Global. Null when the NPC was never placed.
  String? npcAvatarForSlug(String profileSlug) {
    final slug = profileSlug.trim().toLowerCase();
    if (slug.isEmpty) {
      return null;
    }
    for (final u in MapPresenceStore.readList(MapPresenceBucket.local)) {
      if (!u.isNpc) {
        continue;
      }
      final matches =
          u.username.trim().toLowerCase() == slug ||
          (u.avatarName?.trim().toLowerCase() ?? '') == slug ||
          u.userId.trim().toLowerCase() == slug;
      final avatar = u.avatar?.trim() ?? '';
      if (matches && avatar.isNotEmpty) {
        return avatar;
      }
    }
    return null;
  }

  /// Force a fresh presence request for the current rung after a PvP event
  /// (challenge sent/resolved, turn change) so challenge badges update.
  ///
  /// Local drops the same-area skip; Global bypasses the refresh-window skip.
  /// Goes through the normal debounce (deferred while backgrounded).
  Future<void> refreshAfterPvpEvent() async {
    if (!ref.mounted) {
      return;
    }
    if (state.visibleBucket == MapPresenceBucket.local) {
      _lastLocalFetchLat = null;
      _lastLocalFetchLng = null;
    } else {
      _forceNextGlobal = true;
    }
    _schedulePresenceRequest();
  }

  /// After a friend accept / unfriend / block: a new friend is not in the
  /// saved rows, so patching them cannot add the pin — ask the server again.
  /// Both rungs: Local now (or on its next fetch), Global on its next fetch
  /// even when the bbox has not changed.
  void refreshAfterRelationshipChange() {
    if (!ref.mounted) {
      return;
    }
    _lastLocalFetchLat = null;
    _lastLocalFetchLng = null;
    _forceNextGlobal = true;
    _schedulePresenceRequest();
  }

  /// `map.users.changed`: someone on one rung moved, became a friend, was
  /// blocked… With `users` rows / `removed_ids` only those pins change — new
  /// rows included, since the server says they belong on this map (the
  /// generic row patch skips unknown players). With only `map`, nothing says
  /// which pin: that one rung is re-read, now when it is on screen, else on
  /// its next visit; a burst of nudges coalesces in the request debounce.
  /// Drops one NPC from the local map at once (the owner just deleted it),
  /// without waiting for the server's removal push or the next local read.
  Future<void> removeLocalNpc(String npcId) async {
    final removed = await MapPresenceStore.removeWhere(
      MapPresenceBucket.local,
      (u) => u.userId == npcId,
    );
    if (removed > 0 &&
        ref.mounted &&
        state.visibleBucket == MapPresenceBucket.local) {
      refreshVisibleFromStore();
    }
  }

  Future<void> handleMapUsersChanged(AppMessage message) async {
    final flat = message.flat;
    final rung = flat[RealtimePayloadKeys.map]?.toString().trim().toLowerCase();
    final MapPresenceBucket bucket;
    if (rung == 'local') {
      bucket = MapPresenceBucket.local;
    } else if (rung == 'global') {
      bucket = MapPresenceBucket.global;
    } else {
      _log.fine('map.users.changed ignored — unknown map "$rung"');
      return;
    }
    // Global never paints NPCs.
    final single = flat['user'];
    final rows = _parseUsers(flat['users'] ?? (single is Map ? [single] : null))
        .where((u) => bucket == MapPresenceBucket.local || !u.isNpc)
        .toList();
    final removedIds = {
      for (final id in _rowList(flat['removed_ids']) ?? const [])
        if (id.toString().trim().isNotEmpty) id.toString().trim(),
    };

    if (rows.isEmpty && removedIds.isEmpty) {
      _log.info('map.users.changed map=${bucket.name} — re-read that map');
      if (bucket == MapPresenceBucket.local) {
        _lastLocalFetchLat = null;
        _lastLocalFetchLng = null;
      } else {
        _forceNextGlobal = true;
      }
      if (ref.mounted && state.visibleBucket == bucket) {
        _schedulePresenceRequest();
      }
      return;
    }

    var changed = false;
    if (removedIds.isNotEmpty) {
      changed =
          await MapPresenceStore.removeWhere(
            bucket,
            (u) => removedIds.contains(u.userId),
          ) >
          0;
    }
    for (final user in rows) {
      if (await MapPresenceStore.upsert(bucket, user)) {
        changed = true;
      }
    }
    _log.info(
      'map.users.changed map=${bucket.name} rows=${rows.length} '
      'removed=${removedIds.length} changed=$changed',
    );
    if (changed && ref.mounted && state.visibleBucket == bucket) {
      refreshVisibleFromStore();
    }
  }

  /// After a PvP event: Local friend rows are patched by the server's own
  /// row pushes (both players, every change), so only Global re-requests.
  Future<void> refreshGlobalAfterPvpEvent() async {
    if (!ref.mounted || state.visibleBucket == MapPresenceBucket.local) {
      return;
    }
    _forceNextGlobal = true;
    _schedulePresenceRequest();
  }

  /// Upsert a player-created NPC from `player_npc_pin_ready` into the local
  /// bucket. Global never paints NPCs.
  ///
  /// Returns true when the placement was parsed and written (or already present).
  Future<bool> handlePlayerNpcPinReady(AppMessage message) async {
    final user = parsePlayerNpcPinPlacement(message.flat);
    if (user == null) {
      _log.warning('player_npc_pin_ready ignored — missing/invalid placement');
      return false;
    }

    final written = await MapPresenceStore.upsert(
      MapPresenceBucket.local,
      user,
    );
    if (!ref.mounted) {
      return written;
    }

    final painted = _usersForBucket(MapPresenceBucket.local);
    if (painted.isNotEmpty) {
      _lastLocalUsers = painted;
    }

    // Always bump when Home/Local is visible so markers + shell NPCs repaint.
    if (state.visibleBucket == MapPresenceBucket.local) {
      state = state.copyWith(
        users: painted,
        clusters: const [],
        revision: state.revision + 1,
      );
    }

    // Force a fresh local WS fetch so the NPC appears immediately regardless
    // of current zoom level, exactly like npc_data_and_nearby_users_data does.
    //
    // Without this, the location-skip guard (_lastLocalFetchLat/Lng) suppresses
    // the next presence request because GPS hasn't changed — the NPC would only
    // appear after the user moves or something else triggers a re-fetch.
    _lastLocalFetchLat = null;
    _lastLocalFetchLng = null;
    _schedulePresenceRequest();

    _log.info(
      'player_npc_pin_ready upserted id=${user.userId} '
      'name=${user.name ?? user.avatarName ?? user.username} '
      'written=$written visible=${state.visibleBucket.name} '
      '— scheduled local refresh',
    );
    return true;
  }

  void _onVisibleModeMaybeChanged() {
    final bucket = _bucketFromUi();
    if (bucket == state.visibleBucket) {
      // Still refresh painted lists from the correct cache (e.g. after soft
      // clear) without forcing a loading flash.
      if (bucket == MapPresenceBucket.local) {
        _paintLocalCache();
      }
      return;
    }
    final cached = _usersForBucket(bucket);
    final clusters = bucket == MapPresenceBucket.global
        ? MapPresenceStore.readClusters()
        : const <MapPresenceCluster>[];
    state = state.copyWith(
      visibleBucket: bucket,
      users: cached,
      clusters: clusters,
      revision: state.revision + 1,
    );
  }

  MapPresenceBucket _bucketFromUi() {
    final mode = resolveRealtimeMapModeFromRef(ref);
    return mode == RealtimeMapModes.global
        ? MapPresenceBucket.global
        : MapPresenceBucket.local;
  }

  List<FriendSearchUser> _usersForBucket(MapPresenceBucket bucket) {
    final raw = MapPresenceStore.readList(bucket);
    if (bucket == MapPresenceBucket.global) {
      return raw.where((u) => !u.isNpc).toList(growable: false);
    }
    return raw;
  }

  /// Called after map WS `update.user.location` so NPC list can refresh when
  /// the server has re-scoped nearby placements.
  void scheduleAfterLocationPush() {
    _schedulePresenceRequest();
  }

  void _schedulePresenceRequest() {
    if (!_isForeground) {
      _resumeRefreshPending = true;
      _log.fine('Presence request skipped — app backgrounded');
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(MapViewportConstants.viewportUsersDebounce, () {
      unawaited(_requestPresenceList());
    });
  }

  Future<void> _requestPresenceList() async {
    if (!ref.mounted) {
      return;
    }
    if (!_isForeground) {
      _resumeRefreshPending = true;
      _log.fine('Presence list skipped — app backgrounded');
      return;
    }
    // Coalesce instead of dropping: remember that a newer request wanted to
    // run and replay it once the in-flight one finishes.
    if (_requestInFlight) {
      _requestPending = true;
      return;
    }

    final mapMode = resolveRealtimeMapModeFromRef(ref);
    final isLocalMode = mapMode == RealtimeMapModes.local;

    // Do not skip while the socket is connecting. Authenticated WS sends
    // immediately; otherwise HTTP `/api/game/map/users/` enqueues Kafka.

    final locState = ref.read(mapUserLocationNotifierProvider);
    final pos =
        locState.value ??
        ref.read(mapUserLocationNotifierProvider.notifier).lastWalkFix;
    if (pos == null) {
      _log.info('Skip presence list — no location yet');
      if (isLocalMode) {
        _paintLocalCache();
      }
      return;
    }

    if (isLocalMode) {
      _paintLocalCache();
      final cachedLocal = _usersForBucket(MapPresenceBucket.local);
      final hasCachedNpcs = cachedLocal.any((u) => u.isNpc);
      // Never skip while local cache has zero NPCs — a nearby-only refresh can
      // leave humans in MMKV and permanently suppress the next NPC fetch.
      if (_shouldSkipLocalPresenceRequest(pos) &&
          cachedLocal.isNotEmpty &&
          hasCachedNpcs) {
        _log.fine(
          'Skip local presence — same area as last fetch '
          '(${LocationConstants.localPresenceRefetchMeters}m)',
        );
        return;
      }
      // Same area already asked and its reply is still coming (watchdog
      // armed): map open fires the rung, the first fix and the debounce
      // within a second, and an empty cache (first run) would send each.
      // Forced re-asks (reconnect, resume, timeout retry) clear the last
      // fetch position, so they still go out.
      if (_shouldSkipLocalPresenceRequest(pos) &&
          _localResponseWatchdog != null) {
        _log.fine('Skip local presence — same area, reply still pending');
        return;
      }
    }

    final bucket = isLocalMode
        ? MapPresenceBucket.local
        : MapPresenceBucket.global;

    // Paint cached bucket immediately while refresh runs (no empty flash).
    final cached = _usersForBucket(bucket);
    final clusters = bucket == MapPresenceBucket.global
        ? MapPresenceStore.readClusters()
        : const <MapPresenceCluster>[];
    if (bucket != state.visibleBucket || !_sameUsers(state.users, cached)) {
      state = state.copyWith(
        visibleBucket: bucket,
        users: cached,
        clusters: clusters,
        revision: state.revision + 1,
      );
    } else if (bucket != state.visibleBucket) {
      state = state.copyWith(visibleBucket: bucket, clusters: clusters);
    }

    // Same bbox a moment ago → the server would answer the same set. Rung
    // entry, resume and REST pushes all funnel here; reconnect / fly-to /
    // resume force through.
    if (!isLocalMode && !_forceNextGlobal && _canSkipGlobalRefresh(pos)) {
      _log.fine(
        'Skip global presence — same bbox within '
        '${MapViewportConstants.globalPresenceRefreshMinInterval.inSeconds}s',
      );
      return;
    }

    _requestInFlight = true;
    try {
      if (isLocalMode) {
        await _requestLocal(pos.latitude, pos.longitude);
      } else {
        await _requestGlobal(pos.latitude, pos.longitude);
      }
    } finally {
      _requestInFlight = false;
      if (_requestPending && ref.mounted) {
        _requestPending = false;
        // Pinch / mode flip while a request was in flight — run next list
        // immediately (do not add another 350ms GPS debounce).
        unawaited(_requestPresenceList());
      }
    }
  }

  /// Local: paint local MMKV without waiting for WS.
  void _paintLocalCache({bool forceRevision = false}) {
    if (!ref.mounted) {
      return;
    }
    var cached = _usersForBucket(MapPresenceBucket.local);
    if (cached.isNotEmpty) {
      _lastLocalUsers = cached;
    } else if (_lastLocalUsers.isNotEmpty) {
      // MMKV was empty (e.g. soft-clear race) — keep last known Local paint.
      cached = _lastLocalUsers;
    }
    if (!forceRevision &&
        state.visibleBucket == MapPresenceBucket.local &&
        state.clusters.isEmpty &&
        !state.globalLoading &&
        !state.localLoading &&
        _sameUsers(state.users, cached)) {
      return;
    }
    state = state.copyWith(
      visibleBucket: MapPresenceBucket.local,
      users: cached,
      clusters: const [],
      revision: state.revision + 1,
    );
  }

  /// Entering Global: paint MMKV global now (no Local NPCs / WS wait).
  void _paintGlobalCache({bool forceRevision = false}) {
    if (!ref.mounted) {
      return;
    }
    var cached = _usersForBucket(MapPresenceBucket.global);
    var clusters = MapPresenceStore.readClusters();
    // Empty Global MMKV mid-transition: keep last good Global paint.
    if (cached.isEmpty && clusters.isEmpty && _lastGlobalUsers.isNotEmpty) {
      _log.fine(
        '[MapPresence] Holding last Global users=${_lastGlobalUsers.length} '
        '(empty MMKV cache)',
      );
      cached = _lastGlobalUsers;
      clusters = _lastGlobalClusters;
    } else if (cached.isNotEmpty || clusters.isNotEmpty) {
      _lastGlobalUsers = cached;
      _lastGlobalClusters = clusters;
    }
    if (!forceRevision &&
        state.visibleBucket == MapPresenceBucket.global &&
        _sameUsers(state.users, cached) &&
        identical(state.clusters, clusters)) {
      return;
    }
    state = state.copyWith(
      visibleBucket: MapPresenceBucket.global,
      users: cached,
      clusters: clusters,
      revision: state.revision + 1,
    );
  }

  /// Skip duplicate local WS when a re-request lands at the same GPS fix.
  bool _shouldSkipLocalPresenceRequest(Position pos) {
    final lat = _lastLocalFetchLat;
    final lng = _lastLocalFetchLng;
    if (lat == null || lng == null) {
      return false;
    }
    final moved =
        Geolocator.distanceBetween(lat, lng, pos.latitude, pos.longitude) >=
        LocationConstants.localPresenceRefetchMeters;
    return !moved;
  }

  void _markLocalFetchPosition(double latitude, double longitude) {
    _lastLocalFetchLat = latitude;
    _lastLocalFetchLng = longitude;
  }

  /// True when MapLibre zoom is near [MapViewportConstants.worldZoom].
  bool _canSkipGlobalRefresh(Position pos) {
    final at = _lastGlobalRequestAt;
    final lat = _lastGlobalRequestLat;
    final lng = _lastGlobalRequestLng;
    if (at == null || lat == null || lng == null) {
      return false;
    }
    if (DateTime.now().difference(at) >=
        MapViewportConstants.globalPresenceRefreshMinInterval) {
      return false;
    }
    final moved = Geolocator.distanceBetween(
      lat,
      lng,
      pos.latitude,
      pos.longitude,
    );
    return moved < MapViewportConstants.globalPresenceRefreshMinMoveMeters;
  }

  void _cancelGlobalResponseWatchdog() {
    _globalResponseWatchdog?.cancel();
    _globalResponseWatchdog = null;
  }

  void _armGlobalResponseWatchdog(String clientRequestId) {
    _cancelGlobalResponseWatchdog();
    _globalResponseWatchdog = Timer(
      MapViewportConstants.globalPresenceResponseTimeout,
      () => _onGlobalResponseTimeout(clientRequestId),
    );
  }

  void _onGlobalResponseTimeout(String clientRequestId) {
    if (!ref.mounted) {
      return;
    }
    if (resolveRealtimeMapModeFromRef(ref) != RealtimeMapModes.global) {
      return;
    }
    if (state.globalRequestId != clientRequestId || !state.globalLoading) {
      return;
    }

    _cancelGlobalResponseWatchdog();
    if (_globalPresenceRetries <
        MapViewportConstants.globalPresenceMaxRetries) {
      _globalPresenceRetries += 1;
      _log.warning(
        'Global presence timeout — no global_map_users for '
        'id=$clientRequestId; retry $_globalPresenceRetries/'
        '${MapViewportConstants.globalPresenceMaxRetries}',
      );
      state = state.copyWith(globalLoading: false);
      unawaited(_requestPresenceList());
      return;
    }

    _log.warning(
      'Global presence stuck — game.event.queued without global_map_users '
      'for id=$clientRequestId (backend likely never delivered payload)',
    );
    state = state.copyWith(globalLoading: false);
  }

  void _cancelLocalResponseWatchdog() {
    _localResponseWatchdog?.cancel();
    _localResponseWatchdog = null;
  }

  void _armLocalResponseWatchdog(String clientRequestId) {
    _cancelLocalResponseWatchdog();
    _localResponseWatchdog = Timer(
      MapViewportConstants.localPresenceResponseTimeout,
      () => unawaited(_onLocalResponseTimeout(clientRequestId)),
    );
  }

  /// Reply window closed without both frames: clear the spinner and ask
  /// again. Never drops rows — a missing frame may simply have been lost
  /// (e.g. sent before the socket authenticated), not an empty category.
  Future<void> _onLocalResponseTimeout(String clientRequestId) async {
    if (!ref.mounted) {
      return;
    }
    _cancelLocalResponseWatchdog();
    if (state.localRequestId != clientRequestId) {
      return;
    }
    final incomplete = _localFrames.finalize(clientRequestId);
    _settleLocalRequest(clientRequestId, removedStale: false);
    if (!incomplete ||
        resolveRealtimeMapModeFromRef(ref) != RealtimeMapModes.local) {
      return;
    }
    if (_localPresenceRetries >= MapViewportConstants.localPresenceMaxRetries) {
      _log.warning(
        'Local presence stuck — incomplete placements for id=$clientRequestId; '
        'keeping cached rows',
      );
      return;
    }
    _localPresenceRetries += 1;
    _log.warning(
      'Local presence timeout — incomplete placements for id=$clientRequestId; '
      'retry $_localPresenceRetries/${MapViewportConstants.localPresenceMaxRetries}',
    );
    // Bypass the same-area skip so the retry really goes out.
    _lastLocalFetchLat = null;
    _lastLocalFetchLng = null;
    unawaited(_requestPresenceList());
  }

  /// Drop local rows in categories a completed reply never delivered.
  Future<bool> _removeStaleLocalCategories(LocalStaleCategories stale) async {
    var removedAny = false;
    if (stale.npcs) {
      final removed = await MapPresenceStore.removeWhere(
        MapPresenceBucket.local,
        (u) => u.isNpc,
      );
      removedAny = removedAny || removed > 0;
    }
    if (stale.humans) {
      final removed = await MapPresenceStore.removeWhere(
        MapPresenceBucket.local,
        (u) => !u.isNpc,
      );
      removedAny = removedAny || removed > 0;
    }
    if (removedAny) {
      _lastLocalUsers = const [];
      _log.info(
        'local placements stale categories removed '
        '(npcs=${stale.npcs} humans=${stale.humans})',
      );
    }
    return removedAny;
  }

  /// Finish a local request that delivered no rows to upsert: clear the
  /// spinner and repaint when stale rows were dropped.
  void _settleLocalRequest(String? requestId, {required bool removedStale}) {
    var next = state.copyWith(
      localLoading: false,
      localRequestId: requestId ?? state.localRequestId,
    );
    if (removedStale) {
      if (!_isForeground) {
        _resumeRefreshPending = true;
      } else if (state.visibleBucket == MapPresenceBucket.local) {
        next = next.copyWith(
          users: _usersForBucket(MapPresenceBucket.local),
          revision: state.revision + 1,
        );
      }
    }
    if (!_samePresenceState(state, next)) {
      state = next;
    }
  }

  Future<void> _requestGlobal(double lat, double lng) async {
    final clientRequestId = newMapClientRequestId();
    _lastGlobalRequestAt = DateTime.now();
    _lastGlobalRequestLat = lat;
    _lastGlobalRequestLng = lng;
    _forceNextGlobal = false;

    // Soft refresh — keep current markers painted; the bucket is replaced
    // when the first batch of this request arrives (see
    // [handleGlobalMapUsers]), mirroring the Local no-flicker behavior.
    state = state.copyWith(
      globalRequestId: clientRequestId,
      globalLoading: true,
    );

    final payload = _globalPayload(lat, lng, clientRequestId);
    _globalClearPendingForRequestId = clientRequestId;
    ref.read(mapRealtimeTransportProvider).sendUsersList(payload);
    _armGlobalResponseWatchdog(clientRequestId);
    _log.info('Requested global update.users.list id=$clientRequestId');
  }

  Future<void> _requestLocal(double lat, double lng) async {
    // The map outlives the session for a frame or two after logout; every
    // request from here would only be a 401.
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    final clientRequestId = newMapClientRequestId();
    // Soft refresh — keep markers painted; first placements batch for this
    // request category-replaces NPCs and/or humans (see handleLocalPlacements).
    state = state.copyWith(localRequestId: clientRequestId, localLoading: true);
    _localClearPendingForRequestId = clientRequestId;
    _localFrames.begin(clientRequestId);

    final payload = MapWsRequests.updateUsersListLocal(
      viewport: _localViewport(lat, lng),
      latitude: lat,
      longitude: lng,
      clientRequestId: clientRequestId,
    );
    ref.read(mapRealtimeTransportProvider).sendUsersList(payload);
    _armLocalResponseWatchdog(clientRequestId);
    _log.info('Requested local update.users.list id=$clientRequestId');
    _markLocalFetchPosition(lat, lng);
  }

  /// Local NPC placement box around the requested fix plus the live camera
  /// zoom. Wider than the 160 m Local camera on purpose — see
  /// [MapViewportConstants.localNpcPresenceHalfSpanMeters].
  Map<String, double> _localViewport(double lat, double lng) {
    final bbox = MapViewportConstants.bboxAround(
      lat: lat,
      lng: lng,
      halfSpanMeters: MapViewportConstants.localNpcPresenceHalfSpanMeters,
    );
    final viewport = MapWsRequests.viewportFromNewsBbox(
      n: bbox.n,
      e: bbox.e,
      w: bbox.w,
      s: bbox.s,
      zoom: ref.read(mapCameraZoomProvider),
    );
    _log.info(
      'Local viewport minLat=${viewport['minLat']?.toStringAsFixed(4)} '
      'minLng=${viewport['minLng']?.toStringAsFixed(4)} '
      'maxLat=${viewport['maxLat']?.toStringAsFixed(4)} '
      'maxLng=${viewport['maxLng']?.toStringAsFixed(4)} '
      'zoom=${viewport['zoom']?.toStringAsFixed(2)}',
    );
    return viewport;
  }

  Map<String, dynamic> _globalPayload(
    double lat,
    double lng,
    String clientRequestId,
  ) {
    final loc = ref.read(mapUserLocationNotifierProvider.notifier);
    final exploration = ref.read(mapExplorationCenterProvider);
    final bbox = exploration != null
        ? MapViewportConstants.bboxAround(
            lat: exploration.lat,
            lng: exploration.lng,
            halfSpanMeters: MapViewportConstants.worldPresenceHalfSpanMeters,
          )
        : (loc.currentBbox() ?? loc.bboxFor(lat, lng));
    _lastGlobalRequestBbox = bbox;
    // Always the rung zoom: the server sizes grid cells from it, so a camera
    // zoom drifting past 4 (friend focus, settle noise) would re-key every
    // cellId and strand the search inject.
    final viewport = MapWsRequests.viewportFromNewsBbox(
      n: bbox.n,
      e: bbox.e,
      w: bbox.w,
      s: bbox.s,
      zoom: MapViewportConstants.worldZoom,
    );
    _log.info(
      'Global viewport minLat=${viewport['minLat']?.toStringAsFixed(4)} '
      'minLng=${viewport['minLng']?.toStringAsFixed(4)} '
      'maxLat=${viewport['maxLat']?.toStringAsFixed(4)} '
      'maxLng=${viewport['maxLng']?.toStringAsFixed(4)} '
      'zoom=${viewport['zoom']?.toStringAsFixed(2)} '
      'halfSpan=${MapViewportConstants.worldPresenceHalfSpanMeters}m',
    );
    return MapWsRequests.updateUsersListGlobal(
      viewport: viewport,
      latitude: lat,
      longitude: lng,
      clientRequestId: clientRequestId,
    );
  }

  /// Ingest `global_map_users` (ignore stale clientRequestId; drop NPCs).
  Future<void> handleGlobalMapUsers(AppMessage message) async {
    final flat = message.flat;
    final requestId =
        (flat[RealtimePayloadKeys.clientRequestId] ?? flat['client_request_id'])
            ?.toString();
    if (requestId == null ||
        requestId.isEmpty ||
        requestId != state.globalRequestId) {
      _log.info(
        'Ignoring stale/unknown global_map_users id=$requestId '
        '(active=${state.globalRequestId})',
      );
      return;
    }

    // Payload arrived — stop timeout retry loop for this request.
    _cancelGlobalResponseWatchdog();
    _globalPresenceRetries = 0;

    // Solos in users[]; clusters keep their own reps.
    var users = _parseUsers(flat['users'])
        .where((u) => !u.isNpc)
        .toList(growable: false);
    var clusters = _parseClusters(flat['clusters']);
    // A friend's face without `challengeCount` keeps its last "!".
    final noCount = MapChallengeCountCarry.missingIn(
      users: _rowList(flat['users']),
      clusters: flat['clusters'] is List ? flat['clusters'] as List : null,
    );
    if (noCount.isNotEmpty) {
      final last = MapChallengeCountCarry.known(
        MapPresenceStore.readList(MapPresenceBucket.global),
        MapPresenceStore.readClusters(),
      );
      users = MapChallengeCountCarry.users(users, noCount, last);
      clusters = MapChallengeCountCarry.clusters(clusters, noCount, last);
    }
    final complete = flat['complete'] == true || flat['complete'] == 'true';
    final batchIndex = _asInt(flat['batchIndex']);
    final batchCount = _asInt(flat['batchCount']);

    var forceRepaint = false;
    var usersWritten = 0;
    final isFreshGlobalBatch = _globalClearPendingForRequestId == requestId;
    if (isFreshGlobalBatch) {
      _globalClearPendingForRequestId = null;
      _globalSeenIdsForRequest
        ..clear()
        ..addAll({
          for (final u in users)
            if (u.userId.trim().isNotEmpty) u.userId.trim(),
        });
      // Complete single-shot: keep cache if identity matches (ignore signed URLs).
      if (complete &&
          _globalSnapshotMatches(users: users, clusters: clusters)) {
        await MapPresenceStore.upsertMany(MapPresenceBucket.global, users);
        await MapPresenceStore.upsertClusters(clusters);
        final next = state.copyWith(
          globalLoading: false,
          batchIndex: batchIndex,
          batchCount: batchCount,
        );
        if (!_samePresenceState(state, next)) {
          state = next;
        }
        _log.info(
          'global_map_users unchanged — keep cache '
          '(users=${users.length} clusters=${clusters.length})',
        );
        return;
      }
    } else {
      _globalSeenIdsForRequest.addAll({
        for (final u in users)
          if (u.userId.trim().isNotEmpty) u.userId.trim(),
      });
    }

    // Upsert this batch without emptying the bucket (no empty flash).
    usersWritten = await MapPresenceStore.upsertMany(
      MapPresenceBucket.global,
      users,
    );
    final clustersWritten = await MapPresenceStore.upsertClusters(clusters);
    if (clustersWritten > 0) {
      forceRepaint = true;
    }

    // Drop stale pins only after the full multi-batch set is known — and only
    // inside the bbox this request covered; other regions keep their cache.
    if (complete) {
      final removed = await MapPresenceStore.removeWhere(
        MapPresenceBucket.global,
        (u) =>
            !_globalSeenIdsForRequest.contains(u.userId.trim()) &&
            _inLastGlobalBbox(u.latitude, u.longitude),
      );
      if (removed > 0) {
        forceRepaint = true;
      }
      // Single-shot payloads include the full cluster set for the bbox.
      // Multi-batch already merged via upsertClusters — do not wipe with the
      // last slice only.
      final bc = batchCount;
      if (bc == null || bc <= 1) {
        final incomingIds = {for (final c in clusters) c.cellId};
        final outside = MapPresenceStore.readClusters().where(
          (c) =>
              !incomingIds.contains(c.cellId) &&
              !_inLastGlobalBbox(c.latitude, c.longitude),
        );
        await MapPresenceStore.replaceClusters([...clusters, ...outside]);
      }
      forceRepaint = true;
      _globalSeenIdsForRequest.clear();
    }

    // Backgrounded: MMKV is warm (writes above) — skip marker repaint /
    // revision bumps for an invisible map; resume snapshot repaints.
    if (!_isForeground) {
      _resumeRefreshPending = true;
      final quiet = state.copyWith(
        globalLoading: !complete,
        batchIndex: batchIndex,
        batchCount: batchCount,
      );
      if (!_samePresenceState(state, quiet)) {
        state = quiet;
      }
      return;
    }

    final changed = usersWritten > 0 || forceRepaint;

    var next = state.copyWith(
      globalLoading: !complete,
      batchIndex: batchIndex,
      batchCount: batchCount,
    );

    if (state.visibleBucket == MapPresenceBucket.global && changed) {
      next = next.copyWith(
        users: _usersForBucket(MapPresenceBucket.global),
        clusters: MapPresenceStore.readClusters(),
        revision: state.revision + 1,
      );
    } else if (state.visibleBucket == MapPresenceBucket.global && complete) {
      next = next.copyWith(
        users: _usersForBucket(MapPresenceBucket.global),
        clusters: MapPresenceStore.readClusters(),
      );
    }

    if (!_samePresenceState(state, next)) {
      state = next;
    }
    final paintedUsers = _usersForBucket(MapPresenceBucket.global);
    final paintedClusters = MapPresenceStore.readClusters();
    if (paintedUsers.isNotEmpty || paintedClusters.isNotEmpty) {
      _lastGlobalUsers = paintedUsers;
      _lastGlobalClusters = paintedClusters;
    }
    _log.info(
      'global_map_users users+$usersWritten '
      'complete=$complete batch=$batchIndex/$batchCount '
      'forceRepaint=$forceRepaint',
    );
  }

  /// True when Global payload matches current MMKV paint.
  bool _globalSnapshotMatches({
    required List<FriendSearchUser> users,
    required List<MapPresenceCluster> clusters,
  }) {
    // Only the requested bbox: pins kept from other regions are not in the
    // reply and must not defeat the "unchanged — keep cache" fast path.
    final cachedUsers = _usersForBucket(MapPresenceBucket.global)
        .where((u) => _inLastGlobalBbox(u.latitude, u.longitude))
        .toList();
    final cachedClusters = MapPresenceStore.readClusters()
        .where((c) => _inLastGlobalBbox(c.latitude, c.longitude))
        .toList();
    if (cachedUsers.length != users.length ||
        cachedClusters.length != clusters.length) {
      return false;
    }
    final byId = {for (final u in cachedUsers) u.userId: u};
    for (final u in users) {
      final prev = byId[u.userId];
      // Ignore signed avatar URL churn — identity + pin coords matter.
      if (prev == null || !prev.presenceIdentityEquals(u)) {
        return false;
      }
    }
    final clusterById = {for (final c in cachedClusters) c.cellId: c};
    for (final c in clusters) {
      final prev = clusterById[c.cellId];
      if (prev == null ||
          prev.count != c.count ||
          prev.latitude != c.latitude ||
          prev.longitude != c.longitude ||
          !mapClusterRepsIdentityEqual(
            prev.representatives,
            c.representatives,
          )) {
        return false;
      }
    }
    return true;
  }

  /// Ingest local placements into the local bucket only.
  Future<void> handleLocalPlacements(AppMessage message) async {
    final flat = message.flat;
    final requestId =
        (flat[RealtimePayloadKeys.clientRequestId] ?? flat['client_request_id'])
            ?.toString();
    if (_isServerPushId(requestId)) {
      await _applyServerRows(message, requestId!);
      return;
    }
    if (requestId != null &&
        requestId.isNotEmpty &&
        state.localRequestId != null &&
        requestId != state.localRequestId) {
      _log.info(
        'Ignoring stale local placements id=$requestId (active=${state.localRequestId})',
      );
      return;
    }

    final placements = flat['placements'] ?? flat['users'];
    final users = _parseUsers(placements);
    final npcCount = users.where((u) => u.isNpc).length;
    final humanCount = users.length - npcCount;

    // An empty frame carries no category marker, so a category this request
    // never delivers is only dropped once both frames are in (or on timeout).
    final stale = _localFrames.record(
      requestId,
      npcCount: npcCount,
      humanCount: humanCount,
    );
    if (_localFrames.isComplete) {
      _cancelLocalResponseWatchdog();
      _localPresenceRetries = 0;
    }
    var forceRepaint = await _removeStaleLocalCategories(stale);
    if (!ref.mounted) {
      return;
    }

    if (users.isEmpty) {
      _settleLocalRequest(requestId, removedStale: forceRepaint);
      return;
    }

    // Category-scoped replace for this request's batches.
    //
    // Local list arrives as two WS messages with the same clientRequestId
    // (NPCs, then nearby humans) — order is not guaranteed. A full
    // clearBucket on the first batch wiped NPCs when nearby arrived first,
    // and skip-refetch then kept the map empty forever.
    final isFreshRequestBatch =
        requestId != null &&
        requestId.isNotEmpty &&
        _localClearPendingForRequestId == requestId;
    if (isFreshRequestBatch) {
      _localClearPendingForRequestId = null;
    }

    final replaceCategories =
        isFreshRequestBatch ||
        (requestId != null &&
            requestId.isNotEmpty &&
            requestId == state.localRequestId);

    if (replaceCategories) {
      if (npcCount > 0) {
        final removed = await MapPresenceStore.removeWhere(
          MapPresenceBucket.local,
          (u) => u.isNpc,
        );
        if (removed > 0) {
          forceRepaint = true;
        }
      }
      if (humanCount > 0) {
        final removed = await MapPresenceStore.removeWhere(
          MapPresenceBucket.local,
          (u) => !u.isNpc,
        );
        if (removed > 0) {
          forceRepaint = true;
        }
      }
    } else if (!_anyPlacementChanged(users)) {
      _log.fine(
        'local placements unchanged — skip cache revalidation '
        '(npc=$npcCount nearby=$humanCount)',
      );
      // MMKV already warm but visible paint empty (bg ingest / race) —
      // force Local markers without waiting for a data delta.
      if (state.visibleBucket == MapPresenceBucket.local &&
          state.users.isEmpty &&
          _usersForBucket(MapPresenceBucket.local).isNotEmpty) {
        _paintLocalCache(forceRevision: true);
      }
      final next = state.copyWith(
        localLoading: false,
        localRequestId: requestId ?? state.localRequestId,
      );
      if (!_samePresenceState(state, next)) {
        state = next;
      }
      return;
    }

    if (forceRepaint) {
      _lastLocalUsers = const [];
    }
    final written = await MapPresenceStore.upsertMany(
      MapPresenceBucket.local,
      users,
    );

    // Re-read foreground after awaits — BT/location sheets often background
    // the app for the NPC batch and resume before this returns.
    final foreground = _isForeground;
    if (!foreground) {
      _resumeRefreshPending = true;
      final painted = _usersForBucket(MapPresenceBucket.local);
      if (painted.isNotEmpty) {
        _lastLocalUsers = painted;
      }
      final quiet = state.copyWith(
        localLoading: false,
        localRequestId: requestId ?? state.localRequestId,
      );
      if (!_samePresenceState(state, quiet)) {
        state = quiet;
      }
      return;
    }

    var next = state.copyWith(
      localLoading: false,
      localRequestId: requestId ?? state.localRequestId,
    );

    if (state.visibleBucket == MapPresenceBucket.local &&
        (written > 0 || forceRepaint)) {
      final painted = _usersForBucket(MapPresenceBucket.local);
      if (painted.isNotEmpty) {
        _lastLocalUsers = painted;
      }
      next = next.copyWith(users: painted, revision: state.revision + 1);
    } else if (state.visibleBucket == MapPresenceBucket.local) {
      final painted = _usersForBucket(MapPresenceBucket.local);
      if (painted.isNotEmpty) {
        _lastLocalUsers = painted;
      }
      next = next.copyWith(users: painted);
    }

    if (!_samePresenceState(state, next)) {
      state = next;
    }
    _log.info(
      'local placements upserted=$written (npc=$npcCount nearby=$humanCount '
      'total=${users.length} replace=$forceRepaint)',
    );
  }

  Future<void> _applyNpcInviteSlugs(List<InboxNotification> items) async {
    final slugs = <String>{};
    for (final n in items) {
      if (!n.isActive || withNpcChallengeExpiry(n).isExpired) {
        continue;
      }
      final variant = NotificationVariant.parse(n);
      if (variant is EncounterVariant &&
          variant.isNpcInvite &&
          variant.profileSlug.trim().isNotEmpty) {
        slugs.add(variant.profileSlug);
      }
    }
    final changed = await MapPresenceStore.setNpcInviteSlugs(slugs);
    // An invite whose NPC is not a Local pin has nowhere to show its (!):
    // the server picks the nearest NPC from the stored location, not from
    // the pins the map holds (tester 2026-10-10: push, no badge).
    final unpinned = [
      for (final s in slugs)
        if (MapPresenceStore.readLocalNpc(s) == null) s,
    ];
    if (unpinned.isNotEmpty) {
      _log.info(
        'NPC invite (!) has no local pin for ${unpinned.join(', ')} '
        '(${slugs.length} unread invite(s))',
      );
    }
    if (changed && ref.mounted) {
      _log.fine('NPC invite (!) re-badged: ${slugs.length} unread invite(s)');
      refreshVisibleFromStore();
    }
  }

  /// Our own list requests use `<micros>_<random>` ([newMapClientRequestId]);
  /// anything else (`invite:…`, `job:…`, `pvp_accept:…`, `expired:…`,
  /// `npc_pins_replaced`, …) is the game service pushing rows on its own.
  static final RegExp _ownRequestId = RegExp(r'^\d+_\d+$');

  static bool _isServerPushId(String? requestId) {
    if (requestId == null || requestId.isEmpty) {
      return false;
    }
    return !_ownRequestId.hasMatch(requestId);
  }

  /// A row push from the server, not a reply to one of our list requests.
  /// `snapshot: true` (a reshuffle) replaces that row type; anything else is
  /// a patch of whole rows by id, newest `updated_at` wins (the store drops
  /// older ones). A pushed NPC the map does not have yet is added (the server
  /// sends the full pin); a friend row only updates a friend already on the
  /// map — friends enter and leave through the list reply. Leaves list
  /// request bookkeeping alone, so the next real reply is not taken as stale.
  Future<void> _applyServerRows(AppMessage message, String requestId) async {
    final flat = message.flat;
    final rawRows = flat['placements'] ?? flat['users'];
    final users = _parseUsers(rawRows);
    final rowType = flat['row_type']?.toString();
    // A snapshot replaces the row type only when its rows could be read; an
    // unreadable list must not clear the map.
    final snapshot = _isTruthy(flat['snapshot']) && _rowList(rawRows) != null;
    var changed = false;
    if (snapshot && (rowType == 'npc' || rowType == 'friend')) {
      final npcs = rowType == 'npc';
      final removed = await MapPresenceStore.removeWhere(
        MapPresenceBucket.local,
        (u) => u.isNpc == npcs,
      );
      changed = removed > 0;
      final written = await MapPresenceStore.upsertMany(
        MapPresenceBucket.local,
        users.where((u) => u.isNpc == npcs),
      );
      changed = changed || written > 0;
    } else {
      for (final user in users) {
        if (!user.isNpc &&
            MapPresenceStore.readOne(MapPresenceBucket.local, user.userId) ==
                null) {
          continue;
        }
        if (await MapPresenceStore.upsert(MapPresenceBucket.local, user)) {
          changed = true;
        }
      }
    }
    _log.info(
      'server rows id=$requestId type=${rowType ?? '-'} snapshot=$snapshot '
      'rows=${users.length} changed=$changed',
    );
    if (!ref.mounted) {
      return;
    }
    // An `expired:<slug>` push (or any row change) is when an invite's (!)
    // must drop: the slug set is otherwise only rebuilt on inbox changes.
    await _applyNpcInviteSlugs(
      ref.container.read(notificationsListProvider).items,
    );
    if (changed) {
      refreshVisibleFromStore();
    }
  }

  /// Socket sends a bool; the FCM data copy sends every value as a string.
  static bool _isTruthy(Object? value) {
    if (value is bool) {
      return value;
    }
    final text = value?.toString().trim().toLowerCase() ?? '';
    return text == 'true' || text == '1';
  }

  static bool _samePresenceState(MapPresenceState a, MapPresenceState b) {
    return a.visibleBucket == b.visibleBucket &&
        a.globalRequestId == b.globalRequestId &&
        a.localRequestId == b.localRequestId &&
        a.globalLoading == b.globalLoading &&
        a.localLoading == b.localLoading &&
        a.batchIndex == b.batchIndex &&
        a.batchCount == b.batchCount &&
        a.revision == b.revision &&
        identical(a.users, b.users) &&
        identical(a.clusters, b.clusters);
  }

  static bool _sameUsers(List<FriendSearchUser> a, List<FriendSearchUser> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (!a[i].presenceEquals(b[i])) {
        return false;
      }
    }
    return true;
  }

  /// True when every incoming row already matches MMKV (skip revalidation).
  bool _anyPlacementChanged(List<FriendSearchUser> incoming) {
    for (final user in incoming) {
      final existing = MapPresenceStore.readOne(
        MapPresenceBucket.local,
        user.userId,
      );
      if (existing == null || !existing.presenceEquals(user)) {
        return true;
      }
    }
    return false;
  }

  static int? _asInt(dynamic v) => v is num ? v.toInt() : null;

  /// The FCM copy of a row push sends every value as a string, `placements`
  /// as JSON text; null when the value is neither a list nor such text.
  static List? _rowList(dynamic raw) {
    if (raw is List) {
      return raw;
    }
    if (raw is String && raw.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(raw);
        return decoded is List ? decoded : null;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static List<FriendSearchUser> _parseUsers(dynamic raw) {
    final list = _rowList(raw);
    if (list == null) {
      return const [];
    }
    return list
        .whereType<Map>()
        .map((row) => FriendSearchUser.fromJson(row.cast<String, dynamic>()))
        .where((u) => u.userId.isNotEmpty)
        .toList(growable: false);
  }

  static List<MapPresenceCluster> _parseClusters(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    final out = <MapPresenceCluster>[];
    for (final row in raw) {
      if (row is! Map) {
        continue;
      }
      final cluster = MapPresenceCluster.fromJson(row.cast<String, dynamic>());
      if (cluster.cellId.isEmpty) {
        continue;
      }
      // Skip empty / invalid centers.
      if (cluster.latitude == 0 &&
          cluster.longitude == 0 &&
          cluster.count == 0) {
        continue;
      }
      out.add(cluster);
    }
    return out;
  }
}

final mapPresenceProvider =
    NotifierProvider<MapPresenceNotifier, MapPresenceState>(
      MapPresenceNotifier.new,
    );
