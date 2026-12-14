import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_list_talks.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

final _log = Logger('PostsLists');

/// The list talks of Posts & Chat: my chats, the posts of one map spot and
/// every post loaded on the map. A row opens its post or chat through
/// [PostsTalkController].
class PostsListsController extends Notifier<void> {
  @override
  void build() {
    // A message arrived or a chat was read: the open chats list follows.
    ref.listen(dmThreadsProvider, (_, _) {
      if (_talkId == PostsTalkIds.chats) {
        _showChats(open: false);
      }
    });
    // Someone's embryo (no avatar yet) was looked up: the open list
    // repaints with it.
    ref.listen(postsPortraitsProvider, (_, _) {
      final id = _talkId;
      if (id == PostsTalkIds.chats) {
        _showChats(open: false);
      } else if (id == PostsTalkIds.latest) {
        _showLatest(open: false);
      } else if (id != null && id.startsWith(PostsTalkIds.cell(''))) {
        _repaintCell?.call();
      }
    });
  }

  /// Repaints the open map-spot list (its posts live in its opener).
  void Function()? _repaintCell;

  String? Function(PostAuthor who) get _embryoOf =>
      ref.read(postsPortraitsProvider.notifier).embryoFor;

  // Latest posts: pages so far (newest first) and the next cursor. [_gen]
  // drops a page that arrives after the list was opened again.
  List<Post> _latest = const [];
  String? _latestCursor;
  bool _latestLoading = false;
  int _gen = 0;

  String? get _talkId => ref.read(npcTalkProvider).talk?.id;

  NpcTalkNotifier get _npc => ref.read(npcTalkProvider.notifier);

  PostsTalkController get _talks =>
      ref.read(postsTalkControllerProvider.notifier);

  /// A bubble that stands for several posts: the list, then a post.
  void openCellPosts(PostCell cell) {
    final grid =
        ref.read(postsGridProvider).grid ?? PostsConstants.localGridStep;
    var posts = cell.posts;
    var loadingNow = true;
    void show({required bool open, required bool loading}) {
      loadingNow = loading;
      final talk = cellPostsTalk(
        cellId: cell.cellId,
        posts: posts,
        loading: loading,
        now: DateTime.now(),
        onOpen: _talks.openPost,
        embryoOf: _embryoOf,
      );
      if (open) {
        _npc.open(talk);
      } else if (_talkId == PostsTalkIds.cell(cell.cellId)) {
        _npc.update(talk);
      }
    }

    _repaintCell = () => show(open: false, loading: loadingNow);
    show(open: true, loading: true);
    final bounds = PostBounds(
      south: cell.lat - grid / 2,
      west: cell.lng - grid / 2,
      north: cell.lat + grid / 2,
      east: cell.lng + grid / 2,
    );
    unawaited(() async {
      try {
        final page = await ref.read(postsRepositoryProvider).list(bounds);
        if (page.items.isNotEmpty) {
          posts = page.items;
        }
      } catch (e) {
        _log.fine('[POSTS] cell list failed: $e');
      }
      show(open: false, loading: false);
    }());
  }

  /// Every live post loaded on the map right now, as one list (developer
  /// tools: reach posts without hunting for their bubbles).
  void openLoadedPosts() {
    final posts = ref.read(postsGridProvider).livePosts(DateTime.now());
    NpcTalk talk() => cellPostsTalk(
      cellId: 'loaded',
      posts: posts,
      loading: false,
      now: DateTime.now(),
      onOpen: _talks.openPost,
      embryoOf: _embryoOf,
    );
    _repaintCell = () => _npc.update(talk());
    _npc.open(talk());
  }

  /// Every post I can see, newest at the bottom, those without a place
  /// too (they have no bubble on the map).
  void openLatest() {
    _gen++;
    _latest = const [];
    _latestCursor = null;
    _latestLoading = false;
    _showLatest(open: true);
    unawaited(_loadLatest());
  }

  Future<void> _loadLatest() async {
    if (_latestLoading) {
      return;
    }
    final gen = _gen;
    final first = _latest.isEmpty;
    _latestLoading = true;
    _showLatest(open: false);
    try {
      final page = await ref
          .read(postsRepositoryProvider)
          .latest(cursor: _latestCursor);
      if (gen != _gen || !ref.mounted) {
        return;
      }
      final seen = {for (final p in _latest) p.id};
      _latest = [
        ..._latest,
        for (final p in page.items)
          if (!seen.contains(p.id)) p,
      ];
      _latestCursor = page.nextCursor;
    } catch (e) {
      _log.fine('[POSTS] latest failed (first=$first): $e');
    } finally {
      if (gen == _gen) {
        _latestLoading = false;
      }
    }
    if (gen == _gen && ref.mounted) {
      _showLatest(open: false);
    }
  }

  void _showLatest({required bool open}) {
    final talk = latestPostsTalk(
      newestFirst: _latest,
      loading: _latestLoading,
      hasEarlier: _latestCursor != null,
      now: DateTime.now(),
      onOpen: _talks.openPost,
      onLoadEarlier: () => unawaited(_loadLatest()),
      embryoOf: _embryoOf,
    );
    if (open) {
      _npc.open(talk);
    } else if (_talkId == PostsTalkIds.latest) {
      _npc.update(talk);
    }
  }

  /// The Chat tile: my chats, and New post.
  void openChats() {
    unawaited(ref.read(dmThreadsProvider.notifier).reload());
    _showChats(open: true);
  }

  void _showChats({required bool open}) {
    final threads = ref.read(dmThreadsProvider);
    final talk = chatsTalk(
      threads: threads.value,
      loading: threads.isLoading,
      now: DateTime.now(),
      onOpen: _talks.openDm,
      onNewPost: () => unawaited(_talks.openCompose()),
      onLatest: openLatest,
      embryoOf: _embryoOf,
    );
    if (open) {
      _npc.open(talk);
    } else {
      _npc.update(talk);
    }
  }
}

final postsListsControllerProvider =
    NotifierProvider<PostsListsController, void>(PostsListsController.new);
