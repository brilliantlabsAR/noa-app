import 'package:flutter/widgets.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';

// Lists in the talk overlay: my chats, and the posts of one map spot.

/// My chats, newest first; tap one to open it.
NpcTalk chatsTalk({
  required List<DmThread>? threads,
  required bool loading,
  required DateTime now,
  required void Function(PostAuthor friend) onOpen,
  required VoidCallback onNewPost,
  required VoidCallback onLatest,
  String? Function(PostAuthor who)? embryoOf,
}) {
  final list = threads ?? const <DmThread>[];
  return NpcTalk(
    id: PostsTalkIds.chats,
    speaker: postsNoaSpeaker,
    speaks: false,
    mirrorOnHalo: false,
    header: '💬 Chats',
    message: list.isEmpty && !loading
        ? "No chats yet. Open a friend's card and tap Message, or post "
              'something for everyone on the map.'
        : '',
    thread: NpcTalkThread(
      loading: loading && list.isEmpty,
      entries: [
        for (final t in list)
          NpcTalkThreadEntry(
            id: t.threadId.isEmpty ? t.with_.userId : t.threadId,
            name: t.with_.displayName,
            text: chatPreview(t),
            avatarUrl: t.with_.avatarUrl,
            avatarCacheKey: t.with_.avatarCacheKey,
            avatarAsset: embryoOf?.call(t.with_),
            unread: t.unreadCount > 0,
            caption: [
              if (t.unreadCount > 0) '${t.unreadCount} new',
              postAge(t.lastMessage?.createdAt, now),
            ].where((s) => s.isNotEmpty).join(' · '),
            onTap: () => onOpen(t.with_),
          ),
      ],
    ),
    actions: [
      NpcTalkAction(label: '📰 Latest posts', onTap: onLatest),
      NpcTalkAction(label: '✍️ New post', primary: true, onTap: onNewPost),
    ],
  );
}

/// A chat's last message for a list row ("You: …" when mine, "Say hi 👋"
/// with none), one line and cut at [PostsConstants.chatPreviewChars].
String chatPreview(DmThread t) {
  final last = t.lastMessage;
  if (last == null) {
    return 'Say hi 👋';
  }
  final text = last.text.replaceAll('\n', ' ');
  const max = PostsConstants.chatPreviewChars;
  final short = text.length > max ? '${text.substring(0, max)}…' : text;
  return last.isMine ? 'You: $short' : short;
}

/// Every live post in one map cell (a bubble with "+N"), newest first.
NpcTalk cellPostsTalk({
  required List<Post> posts,
  required bool loading,
  required DateTime now,
  required void Function(Post post) onOpen,
  required String cellId,
  String? Function(PostAuthor who)? embryoOf,
}) {
  final live = [
    for (final p in posts)
      if (!p.isExpired(now)) p,
  ];
  final city = live
      .map((p) => p.location?.cityName)
      .whereType<String>()
      .firstOrNull;
  return NpcTalk(
    id: PostsTalkIds.cell(cellId),
    speaker: postsNoaSpeaker,
    speaks: false,
    mirrorOnHalo: false,
    header: [
      if (city != null) '📍 $city',
      live.length == 1 ? '1 post' : '${live.length} posts',
    ].join(' · '),
    message: '',
    thread: NpcTalkThread(
      loading: loading && live.isEmpty,
      emptyText: 'These posts have ended.',
      entries: [for (final p in live) _postRow(p, now, onOpen, embryoOf)],
    ),
  );
}

/// Every post I can see, those without a place too: oldest at the top,
/// the newest at the bottom like a chat; scrolling up loads older ones.
NpcTalk latestPostsTalk({
  required List<Post> newestFirst,
  required bool loading,
  required bool hasEarlier,
  required DateTime now,
  required void Function(Post post) onOpen,
  required VoidCallback onLoadEarlier,
  String? Function(PostAuthor who)? embryoOf,
}) {
  final live = [
    for (final p in newestFirst.reversed)
      if (!p.isExpired(now)) p,
  ];
  return NpcTalk(
    id: PostsTalkIds.latest,
    speaker: postsNoaSpeaker,
    speaks: false,
    mirrorOnHalo: false,
    header: '📰 Latest posts',
    message: '',
    thread: NpcTalkThread(
      loading: loading && live.isEmpty,
      hasEarlier: hasEarlier,
      onLoadEarlier: onLoadEarlier,
      emptyText: 'No posts right now.',
      entries: [
        for (final p in live) _postRow(p, now, onOpen, embryoOf, place: true),
      ],
    ),
  );
}

/// One post in a list; [place] adds its city, or "No place" without one.
NpcTalkThreadEntry _postRow(
  Post p,
  DateTime now,
  void Function(Post post) onOpen,
  String? Function(PostAuthor who)? embryoOf, {
  bool place = false,
}) {
  return NpcTalkThreadEntry(
    id: p.id,
    name: p.author.displayName,
    text: p.text,
    mine: p.isMine,
    avatarUrl: p.author.avatarUrl,
    avatarCacheKey: p.author.avatarCacheKey,
    avatarAsset: embryoOf?.call(p.author),
    maxLines: PostsConstants.listPostLines,
    caption: [
      if (place && p.location == null)
        'No place'
      else if (place && p.location?.cityName != null)
        '📍 ${p.location!.cityName}',
      postTimeLeft(p.expiresAt, now),
      p.replyCount == 1 ? '💬 1' : '💬 ${p.replyCount}',
    ].join(' · '),
    onTap: () => onOpen(p),
  );
}
