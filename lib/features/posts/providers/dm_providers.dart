import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/dm_threads_provider.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

export 'package:noa/features/posts/providers/dm_threads_provider.dart';

final _log = Logger('Dms');

/// The chat open in the overlay, oldest message at the top.
class DmChatState {
  const DmChatState({
    required this.friend,
    this.messages = const [],
    this.nextCursor,
    this.canDm = false,
    this.loading = false,
    this.loadingMore = false,
    this.sending = false,
    this.error,
  });

  final PostAuthor friend;

  /// Oldest first.
  final List<DirectMessage> messages;
  final String? nextCursor;
  final bool canDm;
  final bool loading;
  final bool loadingMore;
  final bool sending;
  final String? error;

  bool get hasEarlier => nextCursor != null;

  DmChatState copyWith({
    List<DirectMessage>? messages,
    String? nextCursor,
    bool clearCursor = false,
    bool? canDm,
    bool? loading,
    bool? loadingMore,
    bool? sending,
    String? error,
    bool clearError = false,
  }) {
    return DmChatState(
      friend: friend,
      messages: messages ?? this.messages,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      canDm: canDm ?? this.canDm,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      sending: sending ?? this.sending,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class DmChatNotifier extends Notifier<DmChatState?> {
  int _gen = 0;

  /// A message landed in the open chat while the app was in the
  /// background: read only once the person is back.
  bool _unreadWhileAway = false;

  @override
  DmChatState? build() {
    final lifecycle = AppLifecycleListener(
      onResume: () {
        final s = state;
        if (_unreadWhileAway && s != null) {
          _unreadWhileAway = false;
          unawaited(_markRead(s.friend.userId));
        }
      },
    );
    ref.onDispose(() {
      _gen++;
      lifecycle.dispose();
    });
    return null;
  }

  /// The app is on screen (a socket stays up in the background with Halo).
  static bool get _onScreen =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> open(PostAuthor friend) async {
    final gen = ++_gen;
    state = DmChatState(friend: friend, loading: true);
    try {
      final result = await ref
          .read(postsRepositoryProvider)
          .dmMessages(friend.userId);
      if (!_current(gen, friend.userId)) {
        return;
      }
      state = state!.copyWith(
        messages: result.page.items.reversed.toList(),
        nextCursor: result.page.nextCursor,
        canDm: result.canDm,
        loading: false,
      );
      await _markRead(friend.userId);
    } catch (e) {
      _log.info('[DM] load failed: $e');
      if (_current(gen, friend.userId)) {
        state = state!.copyWith(
          loading: false,
          error: "Couldn't load messages. Try again.",
        );
      }
    }
  }

  void close() {
    _gen++;
    state = null;
  }

  Future<void> loadEarlier() async {
    final s = state;
    if (s == null || s.loadingMore || s.nextCursor == null) {
      return;
    }
    final gen = _gen;
    state = s.copyWith(loadingMore: true);
    try {
      final result = await ref
          .read(postsRepositoryProvider)
          .dmMessages(s.friend.userId, cursor: s.nextCursor);
      if (!_current(gen, s.friend.userId)) {
        return;
      }
      final known = state!.messages.map((m) => m.id).toSet();
      state = state!.copyWith(
        messages: [
          for (final m in result.page.items.reversed)
            if (!known.contains(m.id)) m,
          ...state!.messages,
        ],
        nextCursor: result.page.nextCursor,
        clearCursor: result.page.nextCursor == null,
        loadingMore: false,
      );
    } catch (e) {
      _log.fine('[DM] older failed: $e');
      if (_current(gen, s.friend.userId)) {
        state = state!.copyWith(loadingMore: false);
      }
    }
  }

  Future<bool> send(
    String text, {
    int maxChars = PostsConstants.dmMaxChars,
  }) async {
    final s = state;
    if (s == null || s.sending) {
      return false;
    }
    if (text.length > maxChars) {
      state = s.copyWith(
        error: 'Keep it under $maxChars characters (${text.length} now).',
      );
      return false;
    }
    final gen = _gen;
    state = s.copyWith(sending: true, clearError: true);
    try {
      final dm = await ref
          .read(postsRepositoryProvider)
          .sendDm(s.friend.userId, text);
      ref
          .read(dmThreadsProvider.notifier)
          .applyMessage(dm, otherUserId: s.friend.userId);
      if (_current(gen, s.friend.userId)) {
        _add(dm);
        state = state!.copyWith(sending: false);
      }
      return true;
    } catch (e) {
      if (_current(gen, s.friend.userId)) {
        state = state!.copyWith(
          sending: false,
          error: postsErrorText(
            e,
            maxChars: maxChars,
            recipientName: s.friend.displayName,
          ),
        );
      }
      return false;
    }
  }

  /// A live `dm`. True when it landed in the open chat on screen (it is
  /// then read); in the background it waits, unread, for the person.
  bool applyIncoming(DirectMessage dm) {
    final s = state;
    if (s == null || s.friend.userId != dm.fromUserId) {
      return false;
    }
    _add(dm);
    if (!_onScreen) {
      _unreadWhileAway = true;
      return false;
    }
    unawaited(_markRead(dm.fromUserId));
    return true;
  }

  /// `dm_read`: my messages in [dmIds] were read.
  void applyRead(Set<String> dmIds, DateTime at) {
    final s = state;
    if (s == null) {
      return;
    }
    state = s.copyWith(
      messages: [
        for (final m in s.messages)
          m.isMine && dmIds.contains(m.id) ? m.markRead(at) : m,
      ],
    );
  }

  void hideMessage(String dmId) {
    final s = state;
    if (s != null) {
      state = s.copyWith(
        messages: s.messages.where((m) => m.id != dmId).toList(),
      );
    }
  }

  void _add(DirectMessage dm) {
    final s = state!;
    if (s.messages.any((m) => m.id == dm.id)) {
      return;
    }
    state = s.copyWith(messages: [...s.messages, dm]);
  }

  Future<void> _markRead(String userId) async {
    ref.read(dmThreadsProvider.notifier).markRead(userId);
    try {
      await ref.read(postsRepositoryProvider).markDmRead(userId);
    } catch (e) {
      _log.fine('[DM] mark read failed: $e');
    }
  }

  bool _current(int gen, String userId) =>
      gen == _gen && ref.mounted && state?.friend.userId == userId;
}

final dmChatProvider = NotifierProvider<DmChatNotifier, DmChatState?>(
  DmChatNotifier.new,
);
