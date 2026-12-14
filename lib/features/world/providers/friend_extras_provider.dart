import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('FriendExtras');

/// Friend requests (received / sent) and blocked users for the Friends tab.
///
/// Loaded once, then kept current from live state instead of re-reading:
/// relationship events patch [friendRelationshipOverridesProvider] and block
/// events patch [safetyProvider]; a row whose state moved on is dropped. A
/// request or block for someone not in the lists (no row to show yet) is the
/// only case that reads the server again.
class FriendExtrasNotifier extends AsyncNotifier<FriendExtrasResult> {
  Timer? _reloadDebounce;

  @override
  Future<FriendExtrasResult> build() async {
    ref.onDispose(() => _reloadDebounce?.cancel());
    ref.listen<Map<String, FriendRequestStatus>>(
      friendRelationshipOverridesProvider,
      (previous, next) => _applyOverrides(previous ?? const {}, next),
    );
    ref.listen<Set<String>>(
      safetyProvider.select((s) => s.blockedUserIds),
      (previous, next) => _applyBlocked(previous ?? const {}, next),
    );
    return ref.read(friendsRepositoryProvider).fetchFriendExtras();
  }

  Future<void> reload() async {
    final next = await AsyncValue.guard(
      () => ref.read(friendsRepositoryProvider).fetchFriendExtras(),
    );
    if (!ref.mounted) {
      return;
    }
    // A failed refresh keeps the rows already on screen.
    if (next.hasValue || !state.hasValue) {
      state = next;
    }
  }

  void _scheduleReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 600), () {
      if (ref.mounted) {
        unawaited(reload());
      }
    });
  }

  void _applyOverrides(
    Map<String, FriendRequestStatus> previous,
    Map<String, FriendRequestStatus> overrides,
  ) {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    // A row stays while its status is still pending. No status: kept,
    // unless a pending one was just dropped (answered while away).
    bool keeps(FriendSearchUser u, FriendRequestStatus pending) {
      final status = overrides[u.userId];
      if (status == null) {
        return previous[u.userId] != pending;
      }
      return status == pending;
    }

    final received = [
      for (final u in current.received)
        if (keeps(u, FriendRequestStatus.pendingReceived)) u,
    ];
    final sent = [
      for (final u in current.sent)
        if (keeps(u, FriendRequestStatus.pendingSent)) u,
    ];
    final known = {
      for (final u in [...current.received, ...current.sent]) u.userId,
    };
    // Only a request that just became pending can be missing a row.
    final unknownPending = overrides.entries.any(
      (e) =>
          previous[e.key] != e.value &&
          !known.contains(e.key) &&
          (e.value == FriendRequestStatus.pendingReceived ||
              e.value == FriendRequestStatus.pendingSent),
    );
    if (received.length != current.received.length ||
        sent.length != current.sent.length) {
      state = AsyncData(
        FriendExtrasResult(
          received: received,
          sent: sent,
          blocked: current.blocked,
        ),
      );
    }
    if (unknownPending) {
      _log.fine('[FRIENDS] new request without a row — reload lists');
      _scheduleReload();
    }
  }

  void _applyBlocked(Set<String> previous, Set<String> next) {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    final unblocked = previous.difference(next);
    final newlyBlocked = next.difference(previous);
    final blocked = [
      for (final u in current.blocked)
        if (!unblocked.contains(u.userId)) u,
    ];
    // Blocked users leave the request lists too (the server ends them).
    final received = [
      for (final u in current.received)
        if (!newlyBlocked.contains(u.userId)) u,
    ];
    final sent = [
      for (final u in current.sent)
        if (!newlyBlocked.contains(u.userId)) u,
    ];
    state = AsyncData(
      FriendExtrasResult(received: received, sent: sent, blocked: blocked),
    );
    final shown = {for (final u in blocked) u.userId};
    if (newlyBlocked.any((id) => !shown.contains(id))) {
      _scheduleReload();
    }
  }
}

final friendExtrasProvider =
    AsyncNotifierProvider<FriendExtrasNotifier, FriendExtrasResult>(
      FriendExtrasNotifier.new,
    );
