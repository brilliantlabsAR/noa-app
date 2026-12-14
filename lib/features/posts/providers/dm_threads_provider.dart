import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

final _log = Logger('DmThreads');

/// The time for the chats' resume refresh (tests move it forward).
final dmThreadsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// My chats with friends, newest first, with unread counts. Kept current by
/// live `dm` / `dm_read` messages, and asked again when the app comes back
/// (at most every [PostsConstants.chatsResumeRefresh]).
class DmThreadsNotifier extends AsyncNotifier<List<DmThread>> {
  DateTime? _loadedAt;

  @override
  Future<List<DmThread>> build() async {
    final lifecycle = AppLifecycleListener(onResume: _onResume);
    ref.onDispose(lifecycle.dispose);
    final page = await ref.read(postsRepositoryProvider).dmThreads();
    _loadedAt = _now();
    return page.threads;
  }

  DateTime _now() => ref.read(dmThreadsClockProvider)();

  void _onResume() {
    // Never loaded (offline at start): try again now.
    final at = _loadedAt;
    if (at != null &&
        _now().difference(at) < PostsConstants.chatsResumeRefresh) {
      return;
    }
    unawaited(reload());
  }

  /// A failed reload keeps the chats already shown (offline).
  Future<void> reload() async {
    try {
      final page = await ref.read(postsRepositoryProvider).dmThreads();
      if (ref.mounted) {
        _loadedAt = _now();
        state = AsyncData(page.threads);
      }
    } catch (e, st) {
      _log.fine('[DM] chats reload failed: $e');
      if (ref.mounted && !state.hasValue) {
        state = AsyncError(e, st);
      }
    }
  }

  /// A message sent or received: its chat moves to the top.
  void applyMessage(DirectMessage dm, {required String otherUserId}) {
    final threads = state.value;
    if (threads == null) {
      return;
    }
    final index = threads.indexWhere((t) => t.with_.userId == otherUserId);
    if (index < 0) {
      // A chat the list has not seen: the next open reloads it.
      ref.invalidateSelf();
      return;
    }
    final thread = threads[index];
    final unread = dm.isMine ? thread.unreadCount : thread.unreadCount + 1;
    final updated = thread.copyWith(lastMessage: dm, unreadCount: unread);
    state = AsyncData([
      updated,
      for (var i = 0; i < threads.length; i++)
        if (i != index) threads[i],
    ]);
  }

  void markRead(String otherUserId) {
    final threads = state.value;
    if (threads == null) {
      return;
    }
    state = AsyncData([
      for (final t in threads)
        t.with_.userId == otherUserId ? t.copyWith(unreadCount: 0) : t,
    ]);
  }
}

final dmThreadsProvider =
    AsyncNotifierProvider<DmThreadsNotifier, List<DmThread>>(
      DmThreadsNotifier.new,
    );

/// Unread DMs across chats (the dot on the Chat tile).
final dmUnreadTotalProvider = Provider<int>((ref) {
  final threads = ref.watch(dmThreadsProvider).value ?? const <DmThread>[];
  return threads.fold<int>(0, (sum, t) => sum + t.unreadCount);
});
