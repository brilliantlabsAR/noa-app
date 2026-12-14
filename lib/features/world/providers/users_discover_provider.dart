import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';

/// In-memory user rows for overlays / relationship patches (not a full HTTP list).
///
/// Rows arrive via:
/// - [UsersDiscoverNotifier.applyLocalRelationship] (WS/FCM / optimistic UI)
/// - [UsersDiscoverNotifier.refreshUser] only when UI explicitly needs a full row
///   (`GET /api/users/{userId}/`) — never from friend notification side-effects
final usersDiscoverProvider =
    AsyncNotifierProvider<UsersDiscoverNotifier, List<FriendSearchUser>>(
      UsersDiscoverNotifier.new,
    );

class UsersDiscoverNotifier extends AsyncNotifier<List<FriendSearchUser>> {
  static final _log = Logger('UsersDiscoverNotifier');

  @override
  Future<List<FriendSearchUser>> build() async {
    ref.keepAlive();
    return const [];
  }

  /// Explicit `GET /api/users/{userId}/` (profile sheet resolve) — not for FCM/WS.
  Future<FriendSearchUser?> refreshUser(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) {
      return null;
    }
    try {
      final user = await ref.read(friendServiceProvider).fetchDiscoverUser(id);
      upsertUser(user);
      return user;
    } catch (e, st) {
      _log.warning('refreshUser($id) failed', e, st);
      return null;
    }
  }

  /// Local-only relationship patch — no network.
  void applyLocalRelationship({
    required String userId,
    required FriendRequestStatus status,
    String? displayName,
    String? friendRequestId,
    bool clearRequestId = false,
    String? avatar,
    String? avatarId,
    int? avatarVersion,
  }) {
    final id = userId.trim();
    if (id.isEmpty) {
      return;
    }

    final current = state.value ?? const <FriendSearchUser>[];
    var found = false;
    final next = <FriendSearchUser>[];
    for (final u in current) {
      if (u.userId != id) {
        next.add(u);
        continue;
      }
      found = true;
      next.add(
        u.withRelationship(
          status,
          friendRequestId: clearRequestId ? null : friendRequestId,
          clearFriendRequestId: clearRequestId,
          name: displayName,
          avatar: avatar,
          avatarId: avatarId,
          avatarVersion: avatarVersion,
        ),
      );
    }
    if (!found) {
      final trimmedName = displayName?.trim();
      final trimmedAvatar = avatar?.trim();
      final trimmedAvatarId = avatarId?.trim();
      next.add(
        FriendSearchUser(
          userId: id,
          username: trimmedName ?? '',
          name: (trimmedName != null && trimmedName.isNotEmpty)
              ? trimmedName
              : null,
          avatar: (trimmedAvatar != null && trimmedAvatar.isNotEmpty)
              ? trimmedAvatar
              : null,
          avatarId: (trimmedAvatarId != null && trimmedAvatarId.isNotEmpty)
              ? trimmedAvatarId
              : null,
          avatarVersion: avatarVersion,
          requestStatus: _statusWire(status),
          friendRequestId: clearRequestId ? null : friendRequestId,
        ),
      );
    }
    state = AsyncData(next);
  }

  /// Optimistic UI patch — local only (no refetch).
  void patchRelationship(String userId, FriendRequestStatus status) {
    applyLocalRelationship(userId: userId, status: status);
  }

  /// Replaces or appends a user row (e.g. after explicit [refreshUser]).
  void upsertUser(FriendSearchUser user) {
    if (user.userId.isEmpty) {
      return;
    }
    final current = state.value;
    if (current == null) {
      state = AsyncData([user]);
      return;
    }
    var found = false;
    final next = current.map((u) {
      if (u.userId == user.userId) {
        found = true;
        return user;
      }
      return u;
    }).toList();
    if (!found) {
      next.add(user);
    }
    state = AsyncData(next);
  }

  static String _statusWire(FriendRequestStatus status) {
    return switch (status) {
      FriendRequestStatus.none => 'none',
      FriendRequestStatus.pendingSent => 'pending_sent',
      FriendRequestStatus.pendingReceived => 'pending_received',
      FriendRequestStatus.friends => 'accepted',
    };
  }
}
