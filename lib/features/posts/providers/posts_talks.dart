import 'package:flutter/widgets.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';

/// Talk ids, so the controller knows which of its talks is on screen.
abstract final class PostsTalkIds {
  static const String prefix = 'posts:';
  static const String compose = 'posts:compose';
  static const String rules = 'posts:rules';
  static const String needsHalo = 'posts:halo';
  static const String chats = 'posts:chats';
  static const String latest = 'posts:latest';
  static String cell(String cellId) => 'posts:cell:$cellId';
  static String thread(String postId) => 'posts:thread:$postId';
  static String dm(String userId) => 'posts:dm:$userId';
}

/// Noa itself speaking (no picture).
const postsNoaSpeaker = NpcTalkSpeaker(name: 'Noa');

/// The posting rules, once, before the first post, reply or DM (the API
/// refuses with `terms_required` until accepted).
NpcTalk rulesTalk({required VoidCallback onAgree, String? error}) {
  return NpcTalk(
    id: PostsTalkIds.rules,
    speaker: postsNoaSpeaker,
    speaks: false,
    mirrorOnHalo: false,
    message: 'Before your first post, the community rules:',
    points: const [
      'Be kind. No harassment, hate or threats.',
      'No sexual content, and nothing involving minors.',
      "No spam or scams, and don't share anyone's private info.",
      'Posts end 24 h after the last reply. Anyone can report a post, and '
          'we remove what breaks the rules.',
      // A third-party AI reads what they write: said before anything is sent.
      'Posts, replies and messages are checked by Google AI to keep the '
          'community safe.',
    ],
    actions: [NpcTalkAction(label: 'I agree', primary: true, onTap: onAgree)],
    footer: error,
  );
}

/// Posting, replies and DMs are for Halo owners; everyone can read.
NpcTalk needsHaloTalk() {
  return const NpcTalk(
    id: PostsTalkIds.needsHalo,
    speaker: postsNoaSpeaker,
    speaks: false,
    mirrorOnHalo: false,
    message:
        'Posting, replies and messages are for Halo owners. Connect your '
        "Halo and you're in! You can still read every post on the map.",
    doneLabel: 'Got it',
  );
}

NpcTalk composeTalk({
  required NpcTalkSpeaker me,
  required int maxChars,
  required Future<bool> Function(String text) onSend,
  bool sending = false,
  String? error,
}) {
  return NpcTalk(
    id: PostsTalkIds.compose,
    speaker: me,
    speaks: false,
    mirrorOnHalo: false,
    header: '✍️ New post',
    message:
        "What's happening? Everyone can see your post on the map for 24 h, "
        'and every reply keeps it going.',
    footer:
        'Friends see your spot if you share your location; everyone else '
        'sees your city.',
    reply: NpcTalkReply(
      hint: 'Write a post…',
      onSend: onSend,
      sending: sending,
      error: error,
      note: 'Up to $maxChars characters.',
    ),
  );
}

/// An open post and its replies.
NpcTalk postTalk({
  required PostThreadState thread,
  required DateTime now,
  required Future<bool> Function(String text) onSend,
  required VoidCallback onLoadEarlier,
  required void Function(BuildContext context, Offset at) onPostMenu,
  required void Function(PostReply reply, BuildContext context, Offset at)
  onReplyMenu,
  void Function(PostAuthor who)? onAuthorTap,
  PostsPortrait? portrait,
  String? Function(PostAuthor who)? embryoOf,
}) {
  final post = thread.post;
  final author = post?.author;
  final gone = thread.gone || (post?.isExpired(now) ?? false);
  final header = gone
      ? (thread.removed ? 'This post was removed' : 'This post has ended')
      : [
          if (post?.location?.cityName != null)
            '📍 ${post!.location!.cityName}',
          if (post?.expiresAt != null) postTimeLeft(post!.expiresAt, now),
          if (post != null)
            post.replyCount == 1
                ? '💬 1 reply'
                : '💬 ${post.replyCount} replies',
        ].join(' · ');
  final canReply = !gone && (post?.canReply ?? false);
  return NpcTalk(
    id: PostsTalkIds.thread(thread.postId),
    speaker: NpcTalkSpeaker(
      name: author?.displayName ?? '',
      imageUrl: portrait?.url ?? author?.avatarUrl,
      cacheKey: portrait?.cacheKey ?? author?.avatarCacheKey,
      assetPath: portrait?.embryoAsset ?? author?.embryoAsset,
    ),
    speaks: false,
    mirrorOnHalo: false,
    header: header.isEmpty ? null : header,
    message: post?.text ?? '…',
    thread: NpcTalkThread(
      loading: thread.loading,
      hasEarlier: thread.hasEarlier,
      onLoadEarlier: onLoadEarlier,
      emptyText: gone
          ? null
          : canReply
          ? 'No replies yet. Be the first!'
          : 'No replies yet.',
      onMessageMenu: gone || post == null ? null : onPostMenu,
      onSpeakerTap: onAuthorTap == null || author == null || post!.isMine
          ? null
          : () => onAuthorTap(author),
      entries: [
        for (final r in thread.replies)
          NpcTalkThreadEntry(
            id: r.id,
            name: r.author.displayName,
            text: r.text,
            mine: r.isMine,
            avatarUrl: r.author.avatarUrl,
            avatarCacheKey: r.author.avatarCacheKey,
            avatarAsset: embryoOf?.call(r.author),
            caption: postAge(r.createdAt, now),
            onMenu: (context, at) => onReplyMenu(r, context, at),
            onAuthorTap: onAuthorTap == null || r.isMine
                ? null
                : () => onAuthorTap(r.author),
          ),
      ],
    ),
    reply: canReply
        ? NpcTalkReply(
            hint: 'Reply…',
            onSend: onSend,
            sending: thread.sending,
            error: thread.error,
          )
        : (thread.error == null
              ? null
              : NpcTalkReply(
                  hint: '',
                  onSend: (_) async => false,
                  canSend: false,
                  error: thread.error,
                )),
    footer: gone || canReply || post == null
        ? null
        : 'Only Halo owners can reply. Connect your Halo to join in.',
    doneLabel: canReply ? null : 'Got it',
  );
}

/// A chat with a friend (no opening line: just the messages).
NpcTalk dmTalk({
  required DmChatState chat,
  required DateTime now,
  required Future<bool> Function(String text) onSend,
  required VoidCallback onLoadEarlier,
  required void Function(DirectMessage dm, BuildContext context, Offset at)
  onMessageMenu,
  void Function(PostAuthor who)? onAuthorTap,
  PostsPortrait? portrait,
  bool? iHaveHalo,
}) {
  final friend = chat.friend;
  // "Seen" under my newest message only, like most chats.
  final lastMine = chat.messages.lastWhere(
    (m) => m.isMine,
    orElse: () => const DirectMessage(
      id: '',
      threadId: '',
      fromUserId: '',
      fromName: '',
      text: '',
    ),
  );
  return NpcTalk(
    id: PostsTalkIds.dm(friend.userId),
    speaker: NpcTalkSpeaker(
      name: friend.displayName,
      imageUrl: portrait?.url ?? friend.avatarUrl,
      cacheKey: portrait?.cacheKey ?? friend.avatarCacheKey,
      assetPath: portrait?.embryoAsset ?? friend.embryoAsset,
    ),
    speaks: false,
    mirrorOnHalo: false,
    header: '💬 ${friend.displayName}',
    message: '',
    thread: NpcTalkThread(
      loading: chat.loading,
      hasEarlier: chat.hasEarlier,
      onLoadEarlier: onLoadEarlier,
      emptyText: chat.canDm
          ? 'Say hi to ${friend.displayName} 👋'
          : 'No messages yet.',
      entries: [
        for (final m in chat.messages)
          NpcTalkThreadEntry(
            id: m.id,
            name: m.isMine ? 'You' : friend.displayName,
            text: m.text,
            mine: m.isMine,
            avatarUrl: friend.avatarUrl,
            avatarCacheKey: friend.avatarCacheKey,
            avatarAsset: portrait?.embryoAsset ?? friend.embryoAsset,
            caption: m.id == lastMine.id && m.readAt != null
                ? '${postAge(m.createdAt, now)} · Seen'
                : postAge(m.createdAt, now),
            onMenu: m.isMine
                ? null
                : (context, at) => onMessageMenu(m, context, at),
            onAuthorTap: onAuthorTap == null || m.isMine
                ? null
                : () => onAuthorTap(friend),
          ),
      ],
    ),
    reply: chat.canDm
        ? NpcTalkReply(
            hint: 'Message ${friend.displayName}…',
            onSend: onSend,
            sending: chat.sending,
            error: chat.error,
          )
        : null,
    // Only the sender needs a Halo: without one you still
    // get and read messages, you just can't reply.
    footer: chat.canDm || chat.loading
        ? null
        : (iHaveHalo == false
              ? 'Get a Halo to reply. You can still read every message.'
              : "You can't message ${friend.displayName} right now."),
    doneLabel: chat.canDm || chat.loading ? null : 'Got it',
  );
}
