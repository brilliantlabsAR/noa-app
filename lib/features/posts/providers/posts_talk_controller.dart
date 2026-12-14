import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/posts_compose_controller.dart';
import 'package:noa/features/posts/providers/posts_lists_controller.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_me_provider.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';
import 'package:noa/features/posts/ui/widgets/posts_menus.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/app_overlay_manager.dart';

final _log = Logger('PostsTalk');

/// Opens Posts & Chat in the shared NPC talk overlay (the same bubbles,
/// input bar and header close as every talk) and keeps the talk on screen
/// in step with its thread / chat state. Closing the talk closes the thread.
class PostsTalkController extends Notifier<void> {
  /// The post / chat talk a profile card was opened over (it stays open
  /// under the card, so the card's ✕ is back on it).
  String? _cardOpenedFrom;

  @override
  void build() {
    ref.listen<PostThreadState?>(postThreadProvider, (_, s) {
      if (s != null) {
        _showThread(s, open: false);
      }
    });
    ref.listen<DmChatState?>(dmChatProvider, (_, s) {
      if (s != null) {
        _showDm(s, open: false);
      }
    });
    // A flow started from a card opened over a post / chat (Challenge, a
    // match) ends that talk, as Story connections do: it must not come back
    // up after the fight.
    ref.listen<ActiveOverlayKind>(activeOverlayKindProvider, (_, next) {
      final takesOver = switch (next) {
        ActiveOverlayKind.encounter ||
        ActiveOverlayKind.genesis ||
        ActiveOverlayKind.wizard ||
        ActiveOverlayKind.evolution => true,
        _ => false,
      };
      final from = _cardOpenedFrom;
      if (!takesOver || from == null) {
        return;
      }
      _cardOpenedFrom = null;
      // Not inside the listener: the overlay kind can be re-read mid-build.
      scheduleMicrotask(() {
        if (ref.mounted && _talkId == from) {
          _npc.dismiss();
        }
      });
    });
    // The card closed: nothing to end any more.
    ref.listen<bool>(mapMarkerUiProvider.select((s) => s.openProfile != null), (
      _,
      open,
    ) {
      if (!open) {
        _cardOpenedFrom = null;
      }
    });
    // A full-size portrait landed: repaint the open post / chat.
    ref.listen(postsPortraitsProvider, (_, _) {
      final thread = ref.read(postThreadProvider);
      if (thread != null) {
        _showThread(thread, open: false);
      }
      final chat = ref.read(dmChatProvider);
      if (chat != null) {
        _showDm(chat, open: false);
      }
    });
    // The talk closed (X, Got it, or another talk took over): let go of
    // the thread / chat it showed.
    ref.listen<String?>(npcTalkProvider.select((s) => s.talk?.id), (
      before,
      now,
    ) {
      if (before == null || before == now) {
        return;
      }
      // Only when the state still holds that talk's thread / chat: opening
      // post B over post A has already moved the state to B.
      final thread = ref.read(postThreadProvider);
      if (thread != null && before == PostsTalkIds.thread(thread.postId)) {
        ref.read(postThreadProvider.notifier).close();
      }
      final chat = ref.read(dmChatProvider);
      if (chat != null && before == PostsTalkIds.dm(chat.friend.userId)) {
        ref.read(dmChatProvider.notifier).close();
      }
    });
  }

  String? get _talkId => ref.read(npcTalkProvider).talk?.id;

  /// A map bubble or a "+N" row: the post and its replies.
  void openPost(Post post) {
    final thread = ref.read(postThreadProvider.notifier);
    unawaited(thread.open(post.id, known: post));
    final s = ref.read(postThreadProvider);
    if (s != null) {
      _showThread(s, open: true);
    }
  }

  /// A bubble that stands for several posts: the list, then a post.
  void openCellPosts(PostCell cell) => _lists.openCellPosts(cell);

  /// Every live post loaded on the map (developer tools).
  void openLoadedPosts() => _lists.openLoadedPosts();

  /// The Chat tile: my chats, and New post.
  void openChats() => _lists.openChats();

  /// Closes any open post, chat or list (switching to / from demo data:
  /// what is open belongs to the other source).
  void closeAll() {
    final id = _talkId;
    if (id != null && id.startsWith(PostsTalkIds.prefix)) {
      _npc.dismiss();
    }
    ref.read(postThreadProvider.notifier).close();
    ref.read(dmChatProvider.notifier).close();
  }

  /// A push / Halo reply tap: only the id is known.
  void openPostById(String postId) {
    unawaited(ref.read(postThreadProvider.notifier).open(postId));
    final s = ref.read(postThreadProvider);
    if (s != null) {
      _showThread(s, open: true);
    }
  }

  /// The friend card's Message, or a chat in the list.
  void openDm(PostAuthor friend) {
    unawaited(ref.read(dmChatProvider.notifier).open(friend));
    final s = ref.read(dmChatProvider);
    if (s != null) {
      _showDm(s, open: true);
    }
  }

  /// A friend's card (another feature: plain fields, no posts model).
  void openDmWith({
    required String userId,
    required String name,
    String? avatarUrl,
  }) {
    openDm(
      PostAuthor(
        userId: userId,
        name: name,
        avatarUrl: avatarUrl,
        isFriend: true,
      ),
    );
  }

  /// New post: checks Halo and the rules first.
  Future<void> openCompose() =>
      ref.read(postsComposeControllerProvider.notifier).openCompose();

  Future<bool> _sendReply(String text) async {
    final s = ref.read(postThreadProvider);
    if (s == null) {
      return false;
    }
    final me = ref.read(postsMeProvider).value;
    if (me != null && !me.termsAccepted) {
      // First reply ever: the rules, then back to the thread.
      final post = s.post;
      _compose.showRules(me.termsVersion, () {
        if (post != null) {
          openPost(post);
        }
      });
      return false;
    }
    return ref
        .read(postThreadProvider.notifier)
        .send(text, maxChars: me?.maxChars ?? PostsConstants.postMaxChars);
  }

  Future<bool> _sendDm(String text) async {
    final s = ref.read(dmChatProvider);
    if (s == null) {
      return false;
    }
    final me = ref.read(postsMeProvider).value;
    if (me != null && !me.termsAccepted) {
      _compose.showRules(me.termsVersion, () => openDm(s.friend));
      return false;
    }
    return ref
        .read(dmChatProvider.notifier)
        .send(text, maxChars: me?.dmMaxChars ?? PostsConstants.dmMaxChars);
  }

  void _showThread(PostThreadState s, {required bool open}) {
    final id = PostsTalkIds.thread(s.postId);
    if (!open && _talkId != id) {
      return;
    }
    final talk = postTalk(
      thread: s,
      now: DateTime.now(),
      onSend: _sendReply,
      onLoadEarlier: () =>
          unawaited(ref.read(postThreadProvider.notifier).loadEarlier()),
      onPostMenu: (context, at) {
        final post = ref.read(postThreadProvider)?.post;
        if (post != null) {
          unawaited(showPostMenu(context, ref, post, at, onGone: _npc.dismiss));
        }
      },
      onReplyMenu: (reply, context, at) => unawaited(
        showReplyMenu(context, ref, reply, at, onBlocked: _npc.dismiss),
      ),
      onAuthorTap: _openProfile,
      portrait: _portraits.portraitFor(s.post?.author),
      embryoOf: _portraits.embryoFor,
    );
    if (open) {
      // Make sure the status (can I reply? rules?) is fresh for the box.
      unawaited(_refreshMe());
      _npc.open(talk);
    } else {
      _npc.update(talk);
    }
  }

  void _showDm(DmChatState s, {required bool open}) {
    final id = PostsTalkIds.dm(s.friend.userId);
    if (!open && _talkId != id) {
      return;
    }
    final talk = dmTalk(
      chat: s,
      now: DateTime.now(),
      onSend: _sendDm,
      onLoadEarlier: () =>
          unawaited(ref.read(dmChatProvider.notifier).loadEarlier()),
      onMessageMenu: (dm, context, at) => unawaited(
        showDmMenu(context, ref, dm, s.friend, at, onBlocked: _npc.dismiss),
      ),
      onAuthorTap: _openProfile,
      portrait: _portraits.portraitFor(s.friend),
      iHaveHalo: ref.read(postsMeProvider).value?.hasHalo,
    );
    if (open) {
      unawaited(_refreshMe());
      _npc.open(talk);
    } else {
      _npc.update(talk);
    }
  }

  /// Their profile card, opened over the post / chat, which stays open
  /// under it: the card's ✕ is back on it; Message replaces it; a
  /// Challenge or a match ends it (see the takeover listener).
  void _openProfile(PostAuthor who) {
    if (who.userId.isEmpty) {
      return;
    }
    _cardOpenedFrom = _talkId;
    ref
        .read(mapMarkerUiProvider.notifier)
        .openFriendCard(
          userId: who.userId,
          name: who.displayName,
          avatarUrl: who.avatarUrl,
          // The card offers Challenge to friends only.
          relationship: who.isFriend
              ? FriendRequestStatus.friends
              : FriendRequestStatus.none,
        );
  }

  PostsListsController get _lists =>
      ref.read(postsListsControllerProvider.notifier);

  PostsComposeController get _compose =>
      ref.read(postsComposeControllerProvider.notifier);

  PostsPortraitsNotifier get _portraits =>
      ref.read(postsPortraitsProvider.notifier);

  Future<void> _refreshMe() async {
    try {
      await ref.read(postsMeProvider.notifier).refresh();
    } catch (e) {
      _log.fine('[POSTS] status refresh failed: $e');
    }
  }

  NpcTalkNotifier get _npc => ref.read(npcTalkProvider.notifier);
}

final postsTalkControllerProvider = NotifierProvider<PostsTalkController, void>(
  PostsTalkController.new,
);
