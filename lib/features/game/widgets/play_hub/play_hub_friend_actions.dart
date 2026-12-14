import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/world/providers/friend_extras_provider.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/safety_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('PlayHubFriendActions');

/// Friends tab row actions: answer or withdraw a friend request, unblock.
/// Each patches local state on success (the lists update from it); the row
/// moving is the feedback, so there is no success toast. An error toast only
/// when the server call failed; none throws.
class PlayHubFriendActions {
  PlayHubFriendActions(this._ref);

  final WidgetRef _ref;

  Future<void> answerRequest(
    FriendSearchUser user, {
    required bool accept,
  }) async {
    final requestId = user.friendRequestId;
    if (requestId == null || requestId.isEmpty) {
      await _ref.read(friendExtrasProvider.notifier).reload();
      return;
    }
    final service = _ref.read(friendServiceProvider);
    await _guard(
      () => accept
          ? service.acceptFriendRequest(requestId)
          : service.rejectFriendRequest(requestId),
      failure: accept
          ? 'Could not accept the request'
          : 'Could not decline the request',
      onDone: () => _setRelationship(
        user,
        accept ? FriendRequestStatus.friends : FriendRequestStatus.none,
      ),
    );
  }

  Future<void> cancelRequest(FriendSearchUser user) async {
    final requestId = user.friendRequestId;
    if (requestId == null || requestId.isEmpty) {
      await _ref.read(friendExtrasProvider.notifier).reload();
      return;
    }
    await _guard(
      () => _ref.read(friendServiceProvider).cancelFriendRequest(requestId),
      failure: 'Could not cancel the request',
      onDone: () => _setRelationship(user, FriendRequestStatus.none),
    );
  }

  /// Unblock only lifts the block; the friendship is not restored.
  Future<void> unblock(FriendSearchUser user) {
    return _guard(
      () => _ref.read(safetyServiceProvider).unblock(user.userId),
      failure: 'Could not unblock',
    );
  }

  void _setRelationship(FriendSearchUser user, FriendRequestStatus status) {
    FriendRelationshipApplier.apply(
      _ref,
      userId: user.userId,
      status: status,
      clearRequestId: true,
    );
  }

  Future<void> _guard(
    Future<void> Function() action, {
    required String failure,
    void Function()? onDone,
  }) async {
    try {
      await action();
    } catch (e, st) {
      _log.warning(failure, e, st);
      LocalNotification.showError(failure);
      return;
    }
    // The server already did it: a failed local patch must not read as a
    // failed action. Re-read the lists instead so the row still moves.
    try {
      onDone?.call();
    } catch (e, st) {
      _log.warning('local patch after success failed — reloading', e, st);
      try {
        await _ref.read(friendExtrasProvider.notifier).reload();
      } catch (e2) {
        _log.fine('friend extras reload failed: $e2');
      }
    }
  }
}
