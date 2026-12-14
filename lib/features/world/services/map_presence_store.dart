import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('MapPresenceStore');

/// Separate MMKV buckets for global viewport users vs local nearby + NPCs.
enum MapPresenceBucket { global, local }

/// Production-grade map presence cache.
///
/// - Global and local are isolated (NPCs live only in [MapPresenceBucket.local]).
/// - Per-user MMKV keys so a single update does not rewrite the whole map.
/// - In-memory mirrors avoid decoding every frame.
/// - [upsert] is a no-op when watched fields are identical (no notify noise).
abstract final class MapPresenceStore {
  static AppStorage get _storage => AppStorage.instance;

  /// Soft MMKV caps — prune oldest / lowest-count entries when exceeded.
  static const int _maxCachedGlobalUsers = 250;
  static const int _maxCachedLocalUsers = 120;
  static const int _maxCachedGlobalClusters = 80;

  static final Map<String, FriendSearchUser> _globalMem = {};
  static final Map<String, FriendSearchUser> _localMem = {};
  static bool _hydrated = false;

  /// NPC profile slugs (lowercase) with an unread invite in the inbox — the
  /// same rows a tap opens the Y/N prompt from. Mirrors the server's inbox
  /// list in memory; never saved.
  static Set<String> _npcInviteSlugs = const {};

  static bool _npcHasInvite(FriendSearchUser user) {
    if (_npcInviteSlugs.isEmpty) {
      return false;
    }
    return _npcInviteSlugs.contains(user.username.trim().toLowerCase()) ||
        _npcInviteSlugs.contains(user.avatarName?.trim().toLowerCase()) ||
        _npcInviteSlugs.contains(user.userId.trim().toLowerCase());
  }

  /// The (!) on a local NPC: an unread invite from it, an open challenge to
  /// the player or a live encounter (the last two from the server's pin).
  static bool npcShowsNudge(FriendSearchUser user, DateTime now) =>
      user.npcHasNudgeAt(now) || _npcHasInvite(user);

  /// Replaces the unread-invite slugs and re-badges cached local NPCs.
  /// Returns true when any marker changed.
  static Future<bool> setNpcInviteSlugs(Set<String> slugs) async {
    final next = {for (final s in slugs) s.trim().toLowerCase()}
      ..removeWhere((s) => s.isEmpty);
    if (setEquals(next, _npcInviteSlugs)) {
      return false;
    }
    _npcInviteSlugs = next;
    hydrate();
    var changed = false;
    final now = DateTime.now();
    final mem = _mem(MapPresenceBucket.local);
    for (final id in mem.keys.toList()) {
      // Re-read per row: a server row written during an earlier await must
      // not be overwritten by a stale snapshot.
      final user = mem[id];
      if (user == null || !user.isNpc) {
        continue;
      }
      final badge = npcShowsNudge(user, now) ? 1 : 0;
      if (badge != user.challengeCount &&
          await upsert(MapPresenceBucket.local, user, force: true)) {
        changed = true;
      }
    }
    return changed;
  }

  static Map<String, FriendSearchUser> _mem(MapPresenceBucket bucket) {
    return bucket == MapPresenceBucket.global ? _globalMem : _localMem;
  }

  static String _idsKey(MapPresenceBucket bucket) {
    return bucket == MapPresenceBucket.global
        ? StorageKeys.mapPresenceGlobalIds
        : StorageKeys.mapPresenceLocalIds;
  }

  static String _userPrefix(MapPresenceBucket bucket) {
    return bucket == MapPresenceBucket.global
        ? StorageKeys.mapPresenceGlobalUserPrefix
        : StorageKeys.mapPresenceLocalUserPrefix;
  }

  static String _userKey(MapPresenceBucket bucket, String userId) {
    return '${_userPrefix(bucket)}$userId';
  }

  /// Load both buckets from MMKV once (idempotent).
  static void hydrate() {
    if (_hydrated) {
      return;
    }
    _clearLegacyBlob();
    _hydrateBucket(MapPresenceBucket.global);
    _hydrateBucket(MapPresenceBucket.local);
    // Only after a successful load, so a failed first try can run again.
    _hydrated = true;
  }

  static void _clearLegacyBlob() {
    if (_storage.containsKey(StorageKeys.mapPresenceUsers)) {
      unawaited(_storage.delete(StorageKeys.mapPresenceUsers));
    }
    // The app's own NPC invite set (before the server sent pin state).
    if (_storage.containsKey(StorageKeys.mapPresenceNpcInviteIds)) {
      unawaited(_storage.delete(StorageKeys.mapPresenceNpcInviteIds));
    }
  }

  static void _hydrateBucket(MapPresenceBucket bucket) {
    final mem = _mem(bucket);
    mem.clear();
    final ids = _readIdIndex(bucket);
    for (final id in ids) {
      final json = _storage.getJson(_userKey(bucket, id));
      if (json == null) {
        continue;
      }
      try {
        var user = FriendSearchUser.fromJson(json);
        if (user.userId.isEmpty) {
          continue;
        }
        // A saved NPC (!) is never trusted: it is derived from pin state and
        // the unread invites, which are loaded after this.
        if (bucket == MapPresenceBucket.local && user.isNpc) {
          user = user.withChallengeCount(
            npcShowsNudge(user, DateTime.now()) ? 1 : 0,
          );
        }
        mem[user.userId] = user;
      } catch (e) {
        _log.fine('Skip bad ${bucket.name} presence row $id: $e');
      }
    }
  }

  static List<String> _readIdIndex(MapPresenceBucket bucket) {
    final raw = _storage.getJsonList(_idsKey(bucket));
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    return raw
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  static Future<void> _writeIdIndex(
    MapPresenceBucket bucket,
    Iterable<String> ids,
  ) async {
    await _storage.setJsonList(_idsKey(bucket), ids.toList(growable: false));
  }

  /// Snapshot of all users in [bucket] (memory after hydrate).
  static Map<String, FriendSearchUser> readAll(MapPresenceBucket bucket) {
    hydrate();
    return Map<String, FriendSearchUser>.unmodifiable(_mem(bucket));
  }

  static List<FriendSearchUser> readList(MapPresenceBucket bucket) {
    return readAll(bucket).values.toList(growable: false);
  }

  static FriendSearchUser? readOne(MapPresenceBucket bucket, String userId) {
    hydrate();
    return _mem(bucket)[userId];
  }

  /// Insert / update one user. Returns `true` only when fields actually changed.
  /// [force]: a local patch of a row we already hold (relationship, badge)
  /// carries the held version — skip the version check for it.
  static Future<bool> upsert(
    MapPresenceBucket bucket,
    FriendSearchUser user, {
    bool force = false,
  }) async {
    if (user.userId.isEmpty) {
      return false;
    }
    // NPCs must never enter the global bucket.
    if (bucket == MapPresenceBucket.global && user.isNpc) {
      return false;
    }

    hydrate();
    final mem = _mem(bucket);
    final existing = mem[user.userId];
    // Server rows carry `updated_at`: keep the newest, drop an equal or older
    // one (out-of-order socket / push copies, a split snapshot).
    final held = existing?.updatedAt;
    final incoming = user.updatedAt;
    if (!force && held != null && incoming != null && incoming <= held) {
      return false;
    }
    // NPC (!) = an unread invite, an open challenge or a live encounter
    // ([npcShowsNudge]). The pin's own challengeCount also lights NPCs merely
    // placed and not met yet, which the map does not show.
    if (bucket == MapPresenceBucket.local && user.isNpc) {
      user = user.withChallengeCount(
        npcShowsNudge(user, DateTime.now()) ? 1 : 0,
      );
    }
    if (existing != null && existing.presenceEquals(user)) {
      return false;
    }

    mem[user.userId] = user;
    await _storage.setJson(
      _userKey(bucket, user.userId),
      user.toPresenceJson(),
    );

    final ids = _readIdIndex(bucket);
    if (!ids.contains(user.userId)) {
      await _writeIdIndex(bucket, [...ids, user.userId]);
    }
    await _enforceUserCap(bucket);
    return true;
  }

  /// Bulk upsert. Returns count of rows that actually changed.
  static Future<int> upsertMany(
    MapPresenceBucket bucket,
    Iterable<FriendSearchUser> users,
  ) async {
    var written = 0;
    for (final user in users) {
      if (await upsert(bucket, user)) {
        written++;
      }
    }
    return written;
  }

  /// Remove users matching [test] from one bucket (MMKV + memory).
  ///
  /// Used for category-scoped local refresh (NPCs vs nearby humans) so a
  /// nearby-only batch never wipes map NPCs.
  static Future<int> removeWhere(
    MapPresenceBucket bucket,
    bool Function(FriendSearchUser user) test,
  ) async {
    hydrate();
    final mem = _mem(bucket);
    final drop = <String>[];
    for (final entry in mem.entries) {
      if (test(entry.value)) {
        drop.add(entry.key);
      }
    }
    if (drop.isEmpty) {
      return 0;
    }
    for (final id in drop) {
      mem.remove(id);
      final key = _userKey(bucket, id);
      if (_storage.containsKey(key)) {
        await _storage.delete(key);
      }
    }
    final keep = _readIdIndex(bucket)
        .where((id) => !drop.contains(id))
        .toList();
    await _writeIdIndex(bucket, keep);
    _log.fine('Removed ${drop.length} from presence bucket=${bucket.name}');
    return drop.length;
  }

  /// Clear one bucket (used when starting a new clientRequestId for that mode).
  static Future<void> clearBucket(MapPresenceBucket bucket) async {
    hydrate();
    if (bucket == MapPresenceBucket.global) {
      await clearClusters();
    }
    final mem = _mem(bucket);
    final ids = List<String>.from(mem.keys);
    mem.clear();
    for (final id in ids) {
      final key = _userKey(bucket, id);
      if (_storage.containsKey(key)) {
        await _storage.delete(key);
      }
    }
    // Also clear any orphan index entries.
    for (final id in _readIdIndex(bucket)) {
      final key = _userKey(bucket, id);
      if (_storage.containsKey(key)) {
        await _storage.delete(key);
      }
    }
    await _writeIdIndex(bucket, const []);
    _log.fine('Cleared map presence bucket=${bucket.name}');
    _storage.logDebugStats(reason: 'presence_clear_${bucket.name}');
  }

  /// Soft-replace a bucket: upsert [users] then drop ids not in the new set.
  ///
  /// Never empties memory mid-flight (avoids Global empty→loader flash).
  static Future<({int written, int removed})> replaceUsersSoft(
    MapPresenceBucket bucket,
    Iterable<FriendSearchUser> users,
  ) async {
    hydrate();
    final list = users.toList(growable: false);
    final keep = <String>{
      for (final u in list)
        if (u.userId.trim().isNotEmpty) u.userId.trim(),
    };
    final written = await upsertMany(bucket, list);
    final removed = await removeWhere(
      bucket,
      (u) => !keep.contains(u.userId.trim()),
    );
    return (written: written, removed: removed);
  }

  // ── Global clusters (separate from solo users) ───────────────────────────

  static List<MapPresenceCluster> _clusterMem = [];
  static bool _clustersHydrated = false;

  static void _hydrateClusters() {
    if (_clustersHydrated) {
      return;
    }
    _clustersHydrated = true;
    final raw = _storage.getJsonList(StorageKeys.mapPresenceGlobalClusters);
    if (raw == null || raw.isEmpty) {
      _clusterMem = [];
      return;
    }
    final out = <MapPresenceCluster>[];
    for (final row in raw) {
      if (row is! Map) {
        continue;
      }
      try {
        final cluster = MapPresenceCluster.fromJson(
          row.cast<String, dynamic>(),
        );
        if (cluster.cellId.isEmpty) {
          continue;
        }
        out.add(cluster);
      } catch (_) {}
    }
    _clusterMem = out;
  }

  static List<MapPresenceCluster> readClusters() {
    hydrate();
    _hydrateClusters();
    return List<MapPresenceCluster>.unmodifiable(_clusterMem);
  }

  /// Replace whole cluster set for a new global request / merge by cellId.
  static Future<void> replaceClusters(List<MapPresenceCluster> clusters) async {
    hydrate();
    _hydrateClusters();
    var next = List<MapPresenceCluster>.from(clusters);
    const maxC = _maxCachedGlobalClusters;
    if (next.length > maxC) {
      next.sort((a, b) => b.count.compareTo(a.count));
      final dropped = next.length - maxC;
      next = next.take(maxC).toList(growable: false);
      _log.fine('MMKV prune global clusters dropped=$dropped keep=$maxC');
    }
    _clusterMem = next;
    await _storage.setJsonList(StorageKeys.mapPresenceGlobalClusters, [
      for (final c in _clusterMem) c.toJson(),
    ]);
  }

  /// Upsert clusters by cellId. Returns number of cells that changed.
  static Future<int> upsertClusters(
    Iterable<MapPresenceCluster> incoming,
  ) async {
    hydrate();
    _hydrateClusters();
    final byId = {for (final c in _clusterMem) c.cellId: c};
    var written = 0;
    for (final next in incoming) {
      if (next.cellId.isEmpty) {
        continue;
      }
      final prev = byId[next.cellId];
      if (prev != null &&
          prev.count == next.count &&
          prev.latitude == next.latitude &&
          prev.longitude == next.longitude &&
          prev.representatives.length == next.representatives.length &&
          _repsEqual(prev.representatives, next.representatives)) {
        continue;
      }
      byId[next.cellId] = next;
      written++;
    }
    if (written > 0) {
      await replaceClusters(byId.values.toList(growable: false));
    }
    return written;
  }

  static bool _repsEqual(List<FriendSearchUser> a, List<FriendSearchUser> b) {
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

  static Future<void> clearClusters() async {
    hydrate();
    _clusterMem = [];
    _clustersHydrated = true;
    if (_storage.containsKey(StorageKeys.mapPresenceGlobalClusters)) {
      await _storage.delete(StorageKeys.mapPresenceGlobalClusters);
    }
  }

  /// Merge authoritative `GET /api/users/{id}/` fields into existing MMKV rows.
  ///
  /// Preserves cached map coordinates when the detail payload omits location.
  /// Keeps map thumbnail [FriendSearchUser.avatar] — detail returns full-res
  /// which is wrong for MapLibre markers and caused Global soft-refresh clears.
  /// Never creates a new map marker — profile open is soft-refresh only.
  static Future<bool> mergeUserProfile(FriendSearchUser detail) async {
    final id = detail.userId.trim();
    if (id.isEmpty || detail.isNpc) {
      return false;
    }
    hydrate();
    var changed = false;
    for (final bucket in MapPresenceBucket.values) {
      final existing = _mem(bucket)[id];
      if (existing == null) {
        continue;
      }
      final next = FriendSearchUser(
        userId: id,
        username: detail.username.isNotEmpty
            ? detail.username
            : existing.username,
        name: detail.name ?? existing.name,
        // Keep map thumb URL (WS/global low-res). Overlay loads hi-res itself.
        avatar: existing.avatar,
        avatarId: existing.avatarId ?? detail.avatarId,
        avatarVersion: existing.avatarVersion ?? detail.avatarVersion,
        avatarName: detail.avatarName ?? existing.avatarName,
        requestStatus: detail.requestStatus ?? existing.requestStatus,
        friendRequestId: detail.friendRequestId ?? existing.friendRequestId,
        latitude: detail.latitude ?? existing.latitude,
        longitude: detail.longitude ?? existing.longitude,
        growth: detail.growth ?? existing.growth,
        isGenesisCompleted: detail.isGenesisCompleted,
        genesisOnboardingStep: detail.genesisOnboardingStep,
        challengeCount: detail.challengeCount > 0
            ? detail.challengeCount
            : existing.challengeCount,
        rank: detail.rank ?? existing.rank,
        wins: detail.wins ?? existing.wins,
        losses: detail.losses ?? existing.losses,
        isNpc: existing.isNpc,
        npcChallengeExpiresAt: existing.npcChallengeExpiresAt,
        npcEncounterActive: existing.npcEncounterActive,
        npcActiveSessionId: existing.npcActiveSessionId,
        updatedAt: existing.updatedAt,
      );
      if (await upsert(bucket, next, force: true)) {
        changed = true;
      }
    }
    return changed;
  }

  /// The local NPC pin for [profileSlug] (placements send the slug as
  /// `username` / `avatarName`; `userId` is the NPC id), or null.
  static FriendSearchUser? readLocalNpc(String profileSlug) {
    final slug = profileSlug.trim().toLowerCase();
    if (slug.isEmpty) {
      return null;
    }
    hydrate();
    for (final user in _mem(MapPresenceBucket.local).values) {
      if (!user.isNpc) {
        continue;
      }
      if (user.userId.toLowerCase() == slug ||
          user.username.toLowerCase() == slug ||
          user.avatarName?.trim().toLowerCase() == slug) {
        return user;
      }
    }
    return null;
  }

  /// Patch relationship fields on one presence user in MMKV (global + local).
  ///
  /// Updates solo rows and any global cluster representative with the same id.
  /// Does **not** request `update.users.list` — next WS list refresh should match.
  static Future<bool> patchRelationship({
    required String userId,
    required FriendRequestStatus status,
    String? displayName,
    String? friendRequestId,
    bool clearRequestId = false,
    String? avatar,
    String? avatarId,
    int? avatarVersion,
  }) async {
    final id = userId.trim();
    if (id.isEmpty) {
      return false;
    }
    hydrate();
    var changed = false;
    for (final bucket in MapPresenceBucket.values) {
      final existing = _mem(bucket)[id];
      if (existing == null) {
        continue;
      }
      final next = existing.withRelationship(
        status,
        friendRequestId: clearRequestId ? null : friendRequestId,
        clearFriendRequestId: clearRequestId,
        name: displayName,
        avatar: avatar,
        avatarId: avatarId,
        avatarVersion: avatarVersion,
      );
      if (await upsert(bucket, next, force: true)) {
        changed = true;
      }
    }

    // Cluster representatives share the same user JSON shape.
    final clusters = List<MapPresenceCluster>.from(readClusters());
    var clusterChanged = false;
    for (var i = 0; i < clusters.length; i++) {
      final c = clusters[i];
      var repChanged = false;
      final reps = <FriendSearchUser>[];
      for (final r in c.representatives) {
        if (r.userId != id) {
          reps.add(r);
          continue;
        }
        reps.add(
          r.withRelationship(
            status,
            friendRequestId: clearRequestId ? null : friendRequestId,
            clearFriendRequestId: clearRequestId,
            name: displayName,
            avatar: avatar,
            avatarId: avatarId,
            avatarVersion: avatarVersion,
          ),
        );
        repChanged = true;
      }
      if (repChanged) {
        clusters[i] = MapPresenceCluster(
          cellId: c.cellId,
          count: c.count,
          latitude: c.latitude,
          longitude: c.longitude,
          representatives: reps,
        );
        clusterChanged = true;
      }
    }
    if (clusterChanged) {
      await replaceClusters(clusters);
      changed = true;
    }
    return changed;
  }

  static int _maxUsersFor(MapPresenceBucket bucket) {
    return bucket == MapPresenceBucket.global
        ? _maxCachedGlobalUsers
        : _maxCachedLocalUsers;
  }

  /// Drop oldest index entries when a bucket exceeds its MMKV soft cap.
  static Future<void> _enforceUserCap(MapPresenceBucket bucket) async {
    final maxUsers = _maxUsersFor(bucket);
    final mem = _mem(bucket);
    var ids = _readIdIndex(bucket);
    if (ids.length <= maxUsers && mem.length <= maxUsers) {
      return;
    }

    if (ids.isEmpty) {
      ids = mem.keys.toList(growable: false);
    }
    final overflow = ids.length - maxUsers;
    if (overflow <= 0) {
      return;
    }
    final drop = ids.take(overflow).toList(growable: false);
    final keep = ids.skip(overflow).toList(growable: false);
    for (final id in drop) {
      mem.remove(id);
      final key = _userKey(bucket, id);
      if (_storage.containsKey(key)) {
        await _storage.delete(key);
      }
    }
    await _writeIdIndex(bucket, keep);
    _log.fine(
      'MMKV prune presence bucket=${bucket.name} dropped=${drop.length} '
      'keep=${keep.length}',
    );
    _storage.logDebugStats(reason: 'presence_prune_${bucket.name}');
  }

  static Future<void> clearAll() async {
    _npcInviteSlugs = const {};
    if (_storage.containsKey(StorageKeys.mapPresenceNpcInviteIds)) {
      await _storage.delete(StorageKeys.mapPresenceNpcInviteIds);
    }
    await clearBucket(MapPresenceBucket.global);
    await clearBucket(MapPresenceBucket.local);
    await clearClusters();
  }
}
