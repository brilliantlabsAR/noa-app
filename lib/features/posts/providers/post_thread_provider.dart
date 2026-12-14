import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

final _log = Logger('PostThread');

/// The post open in the overlay and its replies, oldest at the top (the
/// server pages newest first; the view reads like a chat).
class PostThreadState {
  const PostThreadState({
    required this.postId,
    this.post,
    this.replies = const [],
    this.nextCursor,
    this.loading = false,
    this.loadingMore = false,
    this.sending = false,
    this.error,
    this.gone = false,
    this.removed = false,
  });

  final String postId;
  final Post? post;

  /// Oldest first.
  final List<PostReply> replies;
  final String? nextCursor;
  final bool loading;
  final bool loadingMore;
  final bool sending;

  /// A refused reply or a failed load, in words.
  final String? error;

  /// Expired, deleted, blocked or reported: nothing to show.
  final bool gone;

  /// [gone] because it was taken down (hidden by moderation or deleted),
  /// not because its 24 h ran out.
  final bool removed;

  bool get hasEarlier => nextCursor != null;

  PostThreadState copyWith({
    Post? post,
    List<PostReply>? replies,
    String? nextCursor,
    bool clearCursor = false,
    bool? loading,
    bool? loadingMore,
    bool? sending,
    String? error,
    bool clearError = false,
    bool? gone,
    bool? removed,
  }) {
    return PostThreadState(
      postId: postId,
      post: post ?? this.post,
      replies: replies ?? this.replies,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      sending: sending ?? this.sending,
      error: clearError ? null : (error ?? this.error),
      gone: gone ?? this.gone,
      removed: removed ?? this.removed,
    );
  }
}

/// One thread at a time (the overlay shows one). Null when closed.
class PostThreadNotifier extends Notifier<PostThreadState?> {
  int _gen = 0;

  @override
  PostThreadState? build() {
    ref.onDispose(() => _gen++);
    return null;
  }

  /// Opens [postId]; [known] (from the map) shows at once while the replies
  /// load.
  Future<void> open(String postId, {Post? known}) async {
    final gen = ++_gen;
    final same = state?.postId == postId ? state : null;
    // The same thread again (a push for it): keep what is shown, refresh.
    state =
        same?.copyWith(post: known, loading: true, clearError: true) ??
        PostThreadState(postId: postId, post: known, loading: true);
    try {
      final page = await ref.read(postsRepositoryProvider).thread(postId);
      if (!_current(gen, postId)) {
        return;
      }
      state = state!.copyWith(
        post: page.post,
        replies: page.replies.items.reversed.toList(),
        nextCursor: page.replies.nextCursor,
        loading: false,
      );
      ref.read(postsGridProvider.notifier).applyPost(page.post);
    } catch (e) {
      if (!_current(gen, postId)) {
        return;
      }
      if (e is ApiException && e.statusCode == 404) {
        state = state!.copyWith(loading: false, gone: true);
        ref.read(postsGridProvider.notifier).removePost(postId);
        return;
      }
      _log.info('[POSTS] thread load failed: $e');
      state = state!.copyWith(
        loading: false,
        error: "Couldn't load the replies. Close and open it again.",
      );
    }
  }

  void close() {
    _gen++;
    state = null;
  }

  /// Older replies (scrolled to the top).
  Future<void> loadEarlier() async {
    final s = state;
    if (s == null || s.loadingMore || s.nextCursor == null) {
      return;
    }
    final gen = _gen;
    state = s.copyWith(loadingMore: true);
    try {
      final page = await ref
          .read(postsRepositoryProvider)
          .thread(s.postId, cursor: s.nextCursor);
      if (!_current(gen, s.postId)) {
        return;
      }
      final known = state!.replies.map((r) => r.id).toSet();
      final older = [
        for (final r in page.replies.items.reversed)
          if (!known.contains(r.id)) r,
      ];
      state = state!.copyWith(
        replies: [...older, ...state!.replies],
        nextCursor: page.replies.nextCursor,
        clearCursor: page.replies.nextCursor == null,
        loadingMore: false,
      );
    } catch (e) {
      _log.fine('[POSTS] older replies failed: $e');
      if (_current(gen, s.postId)) {
        state = state!.copyWith(loadingMore: false);
      }
    }
  }

  /// Sends a reply; true when sent (the box then clears).
  Future<bool> send(
    String text, {
    int maxChars = PostsConstants.postMaxChars,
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
      final result = await ref
          .read(postsRepositoryProvider)
          .reply(s.postId, text);
      if (!_current(gen, s.postId)) {
        return true;
      }
      _addReply(result.reply, post: result.post);
      state = state!.copyWith(sending: false);
      return true;
    } catch (e) {
      if (_current(gen, s.postId)) {
        state = state!.copyWith(
          sending: false,
          error: postsErrorText(e, maxChars: maxChars),
        );
      }
      return false;
    }
  }

  /// A live `post_reply` for the open thread.
  void applyLiveReply(Post? post, PostReply reply) {
    final s = state;
    if (s == null || s.postId != reply.postId) {
      return;
    }
    _addReply(reply, post: post);
  }

  /// `post_expired` for the open thread; [removed] when its `reason` is
  /// not plain expiry (hidden by moderation, deleted by its author).
  void markGone(String postId, {bool removed = false}) {
    final s = state;
    if (s != null && s.postId == postId) {
      state = s.copyWith(gone: true, removed: removed, sending: false);
    }
  }

  Future<bool> deleteReply(String replyId) async {
    final s = state;
    if (s == null) {
      return false;
    }
    try {
      await ref.read(postsRepositoryProvider).deleteReply(s.postId, replyId);
      final now = state;
      if (now != null && now.postId == s.postId) {
        final post = now.post;
        state = now.copyWith(
          replies: now.replies.where((r) => r.id != replyId).toList(),
          post: post?.copyWith(
            replyCount: (post.replyCount - 1).clamp(0, post.replyCount),
          ),
        );
      }
      return true;
    } catch (e) {
      _log.info('[POSTS] delete reply failed: $e');
      return false;
    }
  }

  Future<bool> deletePost() async {
    final s = state;
    if (s == null) {
      return false;
    }
    try {
      await ref.read(postsRepositoryProvider).deletePost(s.postId);
      ref.read(postsGridProvider.notifier).removePost(s.postId);
      markGone(s.postId);
      return true;
    } catch (e) {
      _log.info('[POSTS] delete post failed: $e');
      return false;
    }
  }

  /// Hides a reply I reported (the server hides it for me too).
  void hideReply(String replyId) {
    final s = state;
    if (s != null) {
      state = s.copyWith(
        replies: s.replies.where((r) => r.id != replyId).toList(),
      );
    }
  }

  void _addReply(PostReply reply, {Post? post}) {
    final s = state!;
    if (s.replies.any((r) => r.id == reply.id)) {
      if (post != null) {
        state = s.copyWith(post: post);
      }
      return;
    }
    final base = post ?? s.post;
    final updated =
        post ??
        base?.copyWith(
          replyCount: base.replyCount + 1,
          lastReplyAt: reply.createdAt,
          expiresAt: reply.createdAt?.add(PostsConstants.postTtl),
        );
    state = s.copyWith(replies: [...s.replies, reply], post: updated);
    if (updated != null) {
      ref.read(postsGridProvider.notifier).applyPost(updated);
    }
  }

  bool _current(int gen, String postId) =>
      gen == _gen && ref.mounted && state?.postId == postId;
}

final postThreadProvider =
    NotifierProvider<PostThreadNotifier, PostThreadState?>(
      PostThreadNotifier.new,
    );
