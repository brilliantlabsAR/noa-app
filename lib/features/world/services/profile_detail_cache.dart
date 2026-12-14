import 'package:flutter/foundation.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/models/friend_search_user.dart';

/// The last `GET /api/users/{id}/` per player, reused for a short while so
/// closing a profile card and opening it again does not ask the server again.
///
/// An entry is dropped when it is older than [ttl], when any friend status
/// changed live after it was read ([FriendRelationshipApplier.lastLiveWriteAt]),
/// when you wave at that player ([invalidate]), and on logout ([clear]).
abstract final class ProfileDetailCache {
  ProfileDetailCache._();

  static const Duration ttl = Duration(seconds: 30);

  /// Size at which [put] clears out expired entries.
  static const int _pruneAt = 64;

  static final Map<String, ({FriendSearchUser user, DateTime fetchedAt})>
  _byId = {};

  /// Clock, replaceable in tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  /// The saved read for [userId] while it is still good, else null.
  static ({FriendSearchUser user, DateTime fetchedAt})? fresh(String userId) {
    final id = userId.trim();
    final entry = _byId[id];
    if (entry == null) {
      return null;
    }
    final tooOld = now().difference(entry.fetchedAt) >= ttl;
    final relationshipMoved = FriendRelationshipApplier.lastLiveWriteAt.isAfter(
      entry.fetchedAt,
    );
    if (tooOld || relationshipMoved) {
      _byId.remove(id);
      return null;
    }
    return entry;
  }

  /// Bumped by [clear] (logout): a read started before it is never saved.
  static int get session => _session;
  static int _session = 0;

  /// Saves a read of [user] started at [fetchedAt] in [startedInSession]
  /// (the [session] when the read began). A read that finishes after a
  /// logout is dropped, so the next account never sees it.
  static void put(
    FriendSearchUser user,
    DateTime fetchedAt, {
    required int startedInSession,
  }) {
    final id = user.userId.trim();
    if (id.isEmpty || startedInSession != _session) {
      return;
    }
    // A read started before a wave at this player has the old wave state.
    final dropped = _invalidatedAt[id];
    if (dropped != null && fetchedAt.isBefore(dropped)) {
      return;
    }
    // Entries otherwise only go when read: drop the old ones now and then.
    if (_byId.length >= _pruneAt) {
      final t = now();
      _byId.removeWhere((_, e) => t.difference(e.fetchedAt) >= ttl);
      _invalidatedAt.removeWhere((_, at) => t.difference(at) >= ttl);
    }
    _byId[id] = (user: user, fetchedAt: fetchedAt);
  }

  /// When each player's entry was last dropped by [invalidate].
  static final Map<String, DateTime> _invalidatedAt = {};

  static void invalidate(String userId) {
    final id = userId.trim();
    _byId.remove(id);
    _invalidatedAt[id] = now();
  }

  static void clear() {
    _byId.clear();
    _invalidatedAt.clear();
    _session++;
  }
}
