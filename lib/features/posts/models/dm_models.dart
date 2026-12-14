import 'package:noa/features/posts/models/post_models.dart';

/// Friend DMs (noaapi `docs/posts-and-chat.md`).
class DirectMessage {
  const DirectMessage({
    required this.id,
    required this.threadId,
    required this.fromUserId,
    required this.fromName,
    required this.text,
    this.fromAvatarUrl,
    this.createdAt,
    this.readAt,
    this.isMine = false,
  });

  final String id;
  final String threadId;
  final String fromUserId;
  final String fromName;
  final String? fromAvatarUrl;
  final String text;
  final DateTime? createdAt;
  final DateTime? readAt;
  final bool isMine;

  DirectMessage markRead(DateTime at) {
    return DirectMessage(
      id: id,
      threadId: threadId,
      fromUserId: fromUserId,
      fromName: fromName,
      fromAvatarUrl: fromAvatarUrl,
      text: text,
      createdAt: createdAt,
      readAt: readAt ?? at,
      isMine: isMine,
    );
  }

  static DirectMessage? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final json = value.cast<String, dynamic>();
    final id = postsText(json['dm_id']);
    if (id.isEmpty) {
      return null;
    }
    final from = json['from'] is Map
        ? (json['from'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return DirectMessage(
      id: id,
      threadId: postsText(json['thread_id']),
      fromUserId: postsText(from['user_id']),
      fromName: postsText(from['name']),
      fromAvatarUrl: postsOptional(from['avatar_url']),
      text: postsText(json['text']),
      createdAt: postsDate(json['created_at']),
      readAt: postsDate(json['read_at']),
      isMine: json['is_mine'] == true,
    );
  }
}

/// One chat in the DM list.
class DmThread {
  const DmThread({
    required this.threadId,
    required this.with_,
    this.lastMessage,
    this.unreadCount = 0,
    this.canDm = false,
  });

  final String threadId;

  /// The friend on the other side.
  final PostAuthor with_;
  final DirectMessage? lastMessage;
  final int unreadCount;
  final bool canDm;

  DmThread copyWith({DirectMessage? lastMessage, int? unreadCount}) {
    return DmThread(
      threadId: threadId,
      with_: with_,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      canDm: canDm,
    );
  }

  static DmThread? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final json = value.cast<String, dynamic>();
    final other = json['with'];
    if (other is! Map) {
      return null;
    }
    final author = PostAuthor.fromJson(other.cast<String, dynamic>());
    if (author.userId.isEmpty) {
      return null;
    }
    return DmThread(
      threadId: postsText(json['thread_id']),
      with_: author,
      lastMessage: DirectMessage.fromJson(json['last_message']),
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      canDm: json['can_dm'] == true,
    );
  }
}
