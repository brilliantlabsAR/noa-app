import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_me_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';
import 'package:noa/features/posts/services/posts_repository.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('PostsCompose');

/// Writing in Posts & Chat: the Halo check, the posting rules (once) and a
/// new post. Replies and DMs ask [showRules] when the rules are missing.
class PostsComposeController extends Notifier<void> {
  /// What the open compose talk shows while sending.
  bool _composeSending = false;
  String? _composeError;

  @override
  void build() {}

  NpcTalkNotifier get _npc => ref.read(npcTalkProvider.notifier);

  /// New post: checks Halo and the rules first.
  Future<void> openCompose() => whenCanWrite(_showCompose);

  /// Runs [then] once this account may write: Halo connected in the last 3
  /// days and the posting rules accepted (asks for them first).
  Future<void> whenCanWrite(void Function() then) async {
    PostsMe me;
    try {
      me = await ref.read(postsMeProvider.notifier).refresh();
    } catch (e) {
      _log.info('[POSTS] status failed: $e');
      LocalNotification.showError("Couldn't reach Noa. Try again.");
      return;
    }
    if (!me.hasHalo) {
      _npc.open(needsHaloTalk());
      return;
    }
    if (!me.termsAccepted) {
      showRules(me.termsVersion, then);
      return;
    }
    then();
  }

  /// The posting rules; [then] runs once accepted.
  void showRules(String version, void Function() then, {String? error}) {
    final talk = rulesTalk(
      error: error,
      onAgree: () async {
        try {
          await ref.read(postsMeProvider.notifier).acceptTerms(version);
        } catch (e) {
          _log.info('[POSTS] accept rules failed: $e');
          showRules(version, then, error: "Couldn't save. Try again.");
          return;
        }
        then();
      },
    );
    if (error == null) {
      _npc.open(talk);
    } else {
      _npc.update(talk);
    }
  }

  void _showCompose({bool open = true}) {
    if (open) {
      _composeSending = false;
      _composeError = null;
    }
    final talk = composeTalk(
      me: NpcTalkSpeaker(
        name: ref.read(currentUserDisplayNameProvider),
        imageUrl: ref.read(currentUserAvatarUrlProvider),
        cacheKey: ref.read(currentUserAvatarCacheKeyProvider),
      ),
      maxChars:
          ref.read(postsMeProvider).value?.maxChars ??
          PostsConstants.postMaxChars,
      sending: _composeSending,
      error: _composeError,
      onSend: _sendPost,
    );
    if (open) {
      _npc.open(talk);
    } else {
      _npc.update(talk);
    }
  }

  Future<bool> _sendPost(String text) async {
    final max =
        ref.read(postsMeProvider).value?.maxChars ??
        PostsConstants.postMaxChars;
    if (text.length > max) {
      _composeError = 'Keep it under $max characters (${text.length} now).';
      _showCompose(open: false);
      return false;
    }
    _composeSending = true;
    _composeError = null;
    _showCompose(open: false);
    try {
      final post = await ref.read(postsRepositoryProvider).createPost(text);
      _composeSending = false;
      ref.read(postsGridProvider.notifier).addPost(post);
      LocalNotification.showSuccess(
        "Posted! It's on the map for the next 24 h.",
      );
      ref.read(postsTalkControllerProvider.notifier).openPost(post);
      return true;
    } catch (e) {
      _composeSending = false;
      _composeError = postsErrorText(e, maxChars: max);
      if (ref.read(npcTalkProvider).talk?.id == PostsTalkIds.compose) {
        _showCompose(open: false);
      }
      return false;
    }
  }
}

final postsComposeControllerProvider =
    NotifierProvider<PostsComposeController, void>(PostsComposeController.new);
