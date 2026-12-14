import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/users_discover_provider.dart';
import 'package:noa/features/world/services/friend_relationship_store.dart';
import 'package:noa/features/world/services/map_presence_store.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

final _log = Logger('FriendRelationshipApplier');

/// Applies friend WS/FCM relationship changes to local cache + MMKV only.
///
/// Never calls `GET /api/users/{id}/` or other network refresh.
abstract final class FriendRelationshipApplier {
  /// When [apply] last ran; the recovery read must not overwrite anything
  /// newer than the moment it started.
  static DateTime lastLiveWriteAt = DateTime.fromMillisecondsSinceEpoch(0);

  static T _read<T>(Object ref, dynamic provider) {
    if (ref is WidgetRef) {
      return ref.read(provider as dynamic) as T;
    }
    if (ref is Ref) {
      return ref.read(provider as dynamic) as T;
    }
    throw ArgumentError(
      'FriendRelationshipApplier expects Ref or WidgetRef, got ${ref.runtimeType}',
    );
  }

  static void _invalidateFriendsBoard(Object ref) {
    final provider = friendsListProvider;
    if (ref is WidgetRef) {
      ref.invalidate(provider);
    } else if (ref is Ref) {
      ref.invalidate(provider);
    }
  }

  /// Handle `friend_request` / `friend_request_accepted` / `friend_request_rejected`.
  static void applyFromPayload(Object ref, Map<String, dynamic> raw) {
    final flat = flattenNotificationFcmData(raw);
    final type = notificationFcmType(raw) ?? flat['type']?.toString();

    if (InboxFcmTypes.relationshipRowEvents.contains(type)) {
      _applyUserRow(ref, flat, type!);
      return;
    }

    if (type == InboxFcmTypes.friendRequest) {
      final senderId = flat['senderId']?.toString().trim() ?? '';
      final senderName = flat['senderName']?.toString();
      final requestId = flat['requestId']?.toString().trim() ?? '';
      if (senderId.isEmpty) {
        _log.fine('friend_request missing senderId');
        return;
      }
      apply(
        ref,
        userId: senderId,
        status: FriendRequestStatus.pendingReceived,
        displayName: senderName,
        friendRequestId: requestId.isEmpty ? null : requestId,
        avatar: flat['senderAvatar']?.toString(),
        avatarId: flat['senderAvatarId']?.toString(),
        avatarVersion: _parseAvatarVersion(flat['senderAvatarVersion']),
      );
      return;
    }

    if (type == InboxFcmTypes.friendRequestAccepted) {
      final friendId = flat['friendId']?.toString().trim() ?? '';
      final requestId = flat['requestId']?.toString().trim() ?? '';
      if (friendId.isEmpty) {
        _log.fine('friend_request_accepted missing friendId');
        return;
      }
      apply(
        ref,
        userId: friendId,
        status: FriendRequestStatus.friends,
        friendRequestId: requestId.isEmpty ? null : requestId,
        clearRequestId: true,
        avatar: flat['senderAvatar']?.toString(),
        avatarId: flat['senderAvatarId']?.toString(),
        avatarVersion: _parseAvatarVersion(flat['senderAvatarVersion']),
      );
      return;
    }

    if (type == InboxFcmTypes.friendRequestRejected) {
      final requestId = flat['requestId']?.toString().trim() ?? '';
      final friendId =
          flat['friendId']?.toString().trim() ??
          flat['senderId']?.toString().trim() ??
          '';
      final resolvedId = friendId.isNotEmpty
          ? friendId
          : _resolveUserIdForRequest(ref, requestId);
      if (resolvedId == null || resolvedId.isEmpty) {
        _log.fine('friend_request_rejected unresolved requestId=$requestId');
        return;
      }
      apply(
        ref,
        userId: resolvedId,
        status: FriendRequestStatus.none,
        friendRequestId: requestId.isEmpty ? null : requestId,
        clearRequestId: true,
      );
    }
  }

  /// Local-only relationship patch (optimistic UI + WS/FCM events).
  ///
  /// [readStartedAt] marks a server read (GET user, open state): dropped when
  /// a live write landed after the read started, and not itself counted as
  /// live. When the status is unchanged, the friends board and the map are
  /// not re-asked (names / request id / avatar still patch locally).
  ///
  /// Never throws: callers run it right after a server call that already
  /// succeeded, and a local patch failure must not surface as "Could not
  /// accept / send / cancel". It is logged; the next read repairs the lists.
  static void apply(
    Object ref, {
    required String userId,
    required FriendRequestStatus status,
    String? displayName,
    String? friendRequestId,
    bool clearRequestId = false,
    String? avatar,
    String? avatarId,
    int? avatarVersion,
    DateTime? readStartedAt,
  }) {
    try {
      _apply(
        ref,
        userId: userId,
        status: status,
        displayName: displayName,
        friendRequestId: friendRequestId,
        clearRequestId: clearRequestId,
        avatar: avatar,
        avatarId: avatarId,
        avatarVersion: avatarVersion,
        readStartedAt: readStartedAt,
      );
    } catch (e, st) {
      _log.warning('local patch for $userId → ${status.name} failed', e, st);
    }
  }

  static void _apply(
    Object ref, {
    required String userId,
    required FriendRequestStatus status,
    String? displayName,
    String? friendRequestId,
    bool clearRequestId = false,
    String? avatar,
    String? avatarId,
    int? avatarVersion,
    DateTime? readStartedAt,
  }) {
    final id = userId.trim();
    if (id.isEmpty) {
      return;
    }
    if (readStartedAt != null && lastLiveWriteAt.isAfter(readStartedAt)) {
      return;
    }
    if (readStartedAt == null) {
      lastLiveWriteAt = DateTime.now();
    }

    final overrides = _read(ref, friendRelationshipOverridesProvider.notifier);
    final statusChanged = overrides.state[id] != status;
    if (statusChanged) {
      // Typed copy: `_read` is untyped, so a bare literal would be
      // Map<dynamic, dynamic> and fail the provider's type at runtime.
      overrides.state = <String, FriendRequestStatus>{
        ...(overrides.state as Map<String, FriendRequestStatus>),
        id: status,
      };
    }

    // The friends board (Challenge tab) is keepAlive; a new or removed
    // friend must reach it without waiting for an XP refresh.
    if (statusChanged &&
        (status == FriendRequestStatus.friends ||
            status == FriendRequestStatus.none)) {
      _invalidateFriendsBoard(ref);
    }

    final requestId = friendRequestId?.trim() ?? '';
    if (requestId.isNotEmpty) {
      if (clearRequestId || status == FriendRequestStatus.none) {
        unawaited(FriendRelationshipStore.clearRequestOwner(requestId));
      } else {
        unawaited(
          FriendRelationshipStore.setRequestOwner(
            requestId: requestId,
            userId: id,
          ),
        );
      }
    }

    _read(ref, usersDiscoverProvider.notifier).applyLocalRelationship(
      userId: id,
      status: status,
      displayName: displayName,
      friendRequestId: clearRequestId
          ? null
          : (requestId.isEmpty ? null : requestId),
      clearRequestId: clearRequestId,
      avatar: avatar,
      avatarId: avatarId,
      avatarVersion: avatarVersion,
    );

    // Persist first, then refresh — avoids Global clusters painting stale
    // relationship (badge / Accept state) for one frame after WS/FCM.
    unawaited(() async {
      await MapPresenceStore.patchRelationship(
        userId: id,
        status: status,
        displayName: displayName,
        friendRequestId: clearRequestId
            ? null
            : (requestId.isEmpty ? null : requestId),
        clearRequestId: clearRequestId,
        avatar: avatar,
        avatarId: avatarId,
        avatarVersion: avatarVersion,
      );
      try {
        final map = _read(ref, mapPresenceProvider.notifier);
        map.refreshVisibleFromStore();
        // A new friend has no saved row to patch: re-ask the server so the
        // pin appears on both phones (the accepter's last map read predates
        // the friendship).
        if (statusChanged) {
          map.refreshAfterRelationshipChange();
        }
      } catch (_) {
        // Provider may be disposed after logout.
      }
    }());

    // Solos also update immediately via relationship overrides provider.
    if (statusChanged) {
      _read(ref, mapPresenceProvider.notifier).refreshVisibleFromStore();
    }
  }

  /// sent / cancelled / removed / blocked: the event's `user` row holds the
  /// committed `requestStatus` (and `friendRequestId` while pending).
  static void _applyUserRow(
    Object ref,
    Map<String, dynamic> flat,
    String type,
  ) {
    final rawUser = flat['user'];
    final user = rawUser is Map ? rawUser.cast<String, dynamic>() : null;
    final userId =
        (user?['userId'] ?? user?['user_id'] ?? user?['id'])
            ?.toString()
            .trim() ??
        '';
    if (userId.isEmpty) {
      _log.fine('$type missing user.userId');
      return;
    }
    final status = FriendSearchUser(
      userId: userId,
      username: '',
      requestStatus: user?['requestStatus']?.toString(),
    ).relationship;
    final requestId =
        (user?['friendRequestId'] ?? flat['requestId'])?.toString().trim() ??
        '';
    final pending =
        status == FriendRequestStatus.pendingSent ||
        status == FriendRequestStatus.pendingReceived;
    apply(
      ref,
      userId: userId,
      status: status,
      friendRequestId: requestId.isEmpty ? null : requestId,
      clearRequestId: !pending,
    );
  }

  static int? _parseAvatarVersion(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value.trim());
    }
    return null;
  }

  static String? _resolveUserIdForRequest(Object ref, String requestId) {
    final rid = requestId.trim();
    if (rid.isEmpty) {
      return null;
    }
    final indexed = FriendRelationshipStore.userIdForRequest(rid);
    if (indexed != null && indexed.isNotEmpty) {
      return indexed;
    }

    final cached = _read(ref, usersDiscoverProvider).value ?? const [];
    for (final u in cached) {
      if ((u.friendRequestId ?? '').trim() == rid) {
        return u.userId;
      }
    }

    MapPresenceStore.hydrate();
    for (final bucket in MapPresenceBucket.values) {
      for (final u in MapPresenceStore.readList(bucket)) {
        if ((u.friendRequestId ?? '').trim() == rid) {
          return u.userId;
        }
      }
    }
    return null;
  }
}
