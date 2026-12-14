/// Posts & Chat objects from noaapi (`docs/posts-and-chat.md`): public posts
/// with reply threads, and DMs between friends. Plain parsers, tolerant of
/// missing fields, so an older or newer server never crashes a screen.
library;

import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';

/// Who wrote a post, reply or DM.
class PostAuthor {
  const PostAuthor({
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.hasHalo = false,
    this.isFriend = false,
    this.genesisStep,
    this.genesisCompleted,
  });

  final String userId;
  final String name;

  /// Signed 128 px avatar; see [avatarCacheKey].
  final String? avatarUrl;
  final bool hasHalo;
  final bool isFriend;

  /// Genesis onboarding step and whether they hatched; null when the server
  /// did not say (older servers).
  final int? genesisStep;
  final bool? genesisCompleted;

  /// Their embryo at their step when they have no avatar and have not
  /// hatched, as on the map; null otherwise or when not known.
  String? get embryoAsset {
    if ((avatarUrl?.trim() ?? '').isNotEmpty || genesisCompleted != false) {
      return null;
    }
    return AvatarConstants.embryoAsset(genesisStep ?? 0);
  }

  /// Stable key for the avatar bytes: the signed query changes hourly, the
  /// path changes only with a new avatar.
  String? get avatarCacheKey => postAvatarCacheKey(userId, avatarUrl);

  String get displayName => name.trim().isEmpty ? 'Someone' : name.trim();

  factory PostAuthor.fromJson(Map<String, dynamic> json) {
    return PostAuthor(
      userId: _text(json['user_id']),
      name: _text(json['name']),
      avatarUrl: _optional(json['avatar_url']),
      hasHalo: json['has_halo'] == true,
      isFriend: json['is_friend'] == true,
      genesisStep: (json['genesis_onboarding_step'] as num?)?.toInt(),
      genesisCompleted: json['is_genesis_completed'] is bool
          ? json['is_genesis_completed'] as bool
          : null,
    );
  }
}

/// `avatar_url` has no avatar id/version, so the key is the user plus the
/// URL path (without the signature).
String? postAvatarCacheKey(String userId, String? url) {
  final raw = url?.trim() ?? '';
  if (userId.isEmpty || raw.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(raw);
  final path = uri?.path ?? raw;
  return 'post_author:$userId:$path';
}

enum PostLocationKind { exact, city }

/// Where a post shows on the map. Saved when posted, never moved.
class PostLocation {
  const PostLocation({
    required this.kind,
    required this.lat,
    required this.lng,
    this.cityName,
  });

  final PostLocationKind kind;
  final double lat;
  final double lng;
  final String? cityName;

  static PostLocation? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final lat = (value['lat'] as num?)?.toDouble();
    final lng = (value['long'] as num?)?.toDouble();
    if (lat == null || lng == null) {
      return null;
    }
    return PostLocation(
      kind: value['kind'] == 'exact'
          ? PostLocationKind.exact
          : PostLocationKind.city,
      lat: lat,
      lng: lng,
      cityName: _optional(value['city_name']),
    );
  }
}

class Post {
  const Post({
    required this.id,
    required this.author,
    required this.text,
    this.location,
    this.replyCount = 0,
    this.lastReplyAt,
    this.expiresAt,
    this.createdAt,
    this.canReply = false,
    this.isMine = false,
  });

  final String id;
  final PostAuthor author;
  final String text;

  /// Null: no position, list only (no map bubble).
  final PostLocation? location;
  final int replyCount;
  final DateTime? lastReplyAt;

  /// 24 h after the last reply; each reply moves it.
  final DateTime? expiresAt;
  final DateTime? createdAt;

  /// The server's call (Halo owner); the app only hides the box.
  final bool canReply;
  final bool isMine;

  bool isExpired(DateTime now) {
    final end = expiresAt;
    return end != null && !end.isAfter(now);
  }

  /// 1.0 just posted or replied to, 0.0 gone. [ttl] is the server's 24 h.
  double lifeLeft(DateTime now, {Duration ttl = PostsConstants.postTtl}) {
    final end = expiresAt;
    if (end == null) {
      return 1;
    }
    final left = end.difference(now).inSeconds / ttl.inSeconds;
    return left.clamp(0.0, 1.0);
  }

  Post copyWith({int? replyCount, DateTime? lastReplyAt, DateTime? expiresAt}) {
    return Post(
      id: id,
      author: author,
      text: text,
      location: location,
      replyCount: replyCount ?? this.replyCount,
      lastReplyAt: lastReplyAt ?? this.lastReplyAt,
      expiresAt: expiresAt ?? this.expiresAt,
      createdAt: createdAt,
      canReply: canReply,
      isMine: isMine,
    );
  }

  static Post? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final json = value.cast<String, dynamic>();
    final id = _text(json['post_id']);
    final author = json['author'];
    if (id.isEmpty || author is! Map) {
      return null;
    }
    return Post(
      id: id,
      author: PostAuthor.fromJson(author.cast<String, dynamic>()),
      text: _text(json['text']),
      location: PostLocation.fromJson(json['location']),
      replyCount: (json['reply_count'] as num?)?.toInt() ?? 0,
      lastReplyAt: _date(json['last_reply_at']),
      expiresAt: _date(json['expires_at']),
      createdAt: _date(json['created_at']),
      canReply: json['can_reply'] == true,
      isMine: json['is_mine'] == true,
    );
  }
}

class PostReply {
  const PostReply({
    required this.id,
    required this.postId,
    required this.author,
    required this.text,
    this.createdAt,
    this.isMine = false,
  });

  final String id;
  final String postId;
  final PostAuthor author;
  final String text;
  final DateTime? createdAt;
  final bool isMine;

  static PostReply? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final json = value.cast<String, dynamic>();
    final id = _text(json['reply_id']);
    final author = json['author'];
    if (id.isEmpty || author is! Map) {
      return null;
    }
    return PostReply(
      id: id,
      postId: _text(json['post_id']),
      author: PostAuthor.fromJson(author.cast<String, dynamic>()),
      text: _text(json['text']),
      createdAt: _date(json['created_at']),
      isMine: json['is_mine'] == true,
    );
  }
}

/// One map cell of posts: its centre, how many, and the newest few.
class PostCell {
  const PostCell({
    required this.cellId,
    required this.lat,
    required this.lng,
    required this.count,
    this.posts = const [],
  });

  final String cellId;
  final double lat;
  final double lng;
  final int count;

  /// Newest first (at most 5).
  final List<Post> posts;

  static PostCell? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final json = value.cast<String, dynamic>();
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['long'] as num?)?.toDouble();
    if (lat == null || lng == null) {
      return null;
    }
    final posts = [for (final p in _list(json['posts'])) ?Post.fromJson(p)];
    return PostCell(
      cellId: _text(json['cell_id']),
      lat: lat,
      lng: lng,
      count: (json['count'] as num?)?.toInt() ?? posts.length,
      posts: posts,
    );
  }
}

/// `GET /api/posts/me/`: whether this account may post, and the rules
/// version to accept first.
class PostsMe {
  const PostsMe({
    this.hasHalo = false,
    this.termsAccepted = false,
    this.termsVersion = '',
    this.canPost = false,
    this.maxChars = PostsConstants.postMaxChars,
    this.dmMaxChars = PostsConstants.dmMaxChars,
  });

  final bool hasHalo;
  final bool termsAccepted;
  final String termsVersion;
  final bool canPost;
  final int maxChars;
  final int dmMaxChars;

  factory PostsMe.fromJson(Map<String, dynamic> json) {
    return PostsMe(
      hasHalo: json['has_halo'] == true,
      termsAccepted: json['terms_accepted'] == true,
      termsVersion: _text(json['terms_version']),
      canPost: json['can_post'] == true,
      maxChars:
          (json['max_chars'] as num?)?.toInt() ?? PostsConstants.postMaxChars,
      dmMaxChars:
          (json['dm_max_chars'] as num?)?.toInt() ?? PostsConstants.dmMaxChars,
    );
  }
}

/// A page of a thread or a DM chat: newest first, as the server sends it.
class CursorPage<T> {
  const CursorPage({required this.items, this.nextCursor});

  final List<T> items;

  /// Null at the end.
  final String? nextCursor;
}

String _text(Object? value) => postsText(value);

/// Shared JSON readers for the posts models.
String postsText(Object? value) => (value ?? '').toString().trim();

String? postsOptional(Object? value) => _optional(value);

DateTime? postsDate(Object? value) => _date(value);

String? _optional(Object? value) {
  final v = _text(value);
  return v.isEmpty ? null : v;
}

DateTime? _date(Object? value) {
  final v = _text(value);
  return v.isEmpty ? null : DateTime.tryParse(v);
}

List<Object?> _list(Object? value) => value is List ? value : const [];
