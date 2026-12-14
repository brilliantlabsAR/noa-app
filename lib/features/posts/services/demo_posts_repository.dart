import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/services/demo_posts_store.dart';
import 'package:noa/features/posts/services/posts_repository.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_router.dart';

/// Developer demo: Posts & Chat from [DemoPostsStore], no server. Replies
/// and DMs you send get a made-up answer a few seconds later, and your DM
/// is "Seen", through the real message router (toast, open thread / chat,
/// Halo), like the server's live updates.
///
/// Typing `badword` is refused and `ratelimit` hits the limit, to see those
/// messages.
class DemoPostsRepository extends PostsRepository {
  DemoPostsRepository(this._ref, {required super.apiClient});

  final Ref _ref;
  final math.Random _rnd = math.Random();

  DemoPostsStore get _s => DemoPostsStore.instance;

  static const int _pageSize = PostsConstants.demoPageSize;

  DemoPerson get _me => (
    userId: _ref.read(currentUserIdProvider) ?? 'me',
    name: _ref.read(currentUserDisplayNameProvider),
    avatarUrl: _ref.read(currentUserAvatarUrlProvider),
  );

  List<DemoPerson> get _friends => [
    for (final f in _ref.read(friendsListProvider).value ?? const [])
      (userId: f.userId, name: f.displayName, avatarUrl: f.avatar),
  ];

  @override
  Future<PostsMe> me() async => PostsMe(
    hasHalo: _s.hasHalo,
    termsAccepted: _s.termsAccepted,
    termsVersion: 'demo-1',
    canPost: _s.hasHalo && _s.termsAccepted,
  );

  @override
  Future<PostsMe> acceptTerms(String version) async {
    _s.termsAccepted = true;
    return me();
  }

  @override
  Future<List<PostCell>> grid(PostBounds bounds, {double? grid}) async {
    _s.seedAround(
      (bounds.south + bounds.north) / 2,
      (bounds.west + bounds.east) / 2,
      people: _friends,
      me: _me,
    );
    final step = grid ?? PostsConstants.localGridStep;
    final cells = <String, List<Post>>{};
    for (final p in _live(bounds)) {
      final loc = p.location!;
      final key = '${(loc.lat / step).floor()}:${(loc.lng / step).floor()}';
      (cells[key] ??= []).add(p);
    }
    return [
      for (final e in cells.entries)
        PostCell(
          cellId: 'demo-${e.key}',
          lat: e.value.first.location!.lat,
          lng: e.value.first.location!.lng,
          count: e.value.length,
          posts: e.value.take(5).toList(),
        ),
    ];
  }

  @override
  Future<CursorPage<Post>> list(PostBounds bounds, {String? cursor}) async {
    return _page(_live(bounds).toList(), cursor);
  }

  @override
  Future<CursorPage<Post>> latest({String? cursor}) async {
    _ensureSeeded();
    final now = DateTime.now();
    final all = [
      for (final p in _s.posts)
        if (!p.isExpired(now)) p,
    ]..sort((a, b) => _created(b).compareTo(_created(a)));
    return _page(all, cursor);
  }

  @override
  Future<Post> createPost(String text) async {
    _guard(text, PostsConstants.postMaxChars);
    final near = _s.posts.where((p) => p.isMine).firstOrNull ?? _s.posts.first;
    final now = DateTime.now();
    final me = _me;
    final post = Post(
      id: _s.nextId('post'),
      author: PostAuthor(
        userId: me.userId,
        name: me.name,
        avatarUrl: me.avatarUrl,
        hasHalo: true,
      ),
      text: text,
      location: near.location,
      createdAt: now,
      expiresAt: now.add(PostsConstants.postTtl),
      canReply: true,
      isMine: true,
    );
    _s.posts.insert(0, post);
    _s.replies[post.id] = [];
    // Someone answers a little later: a push to you, and on Halo.
    _later(6, () => _fakeReplyTo(post.id));
    return post;
  }

  @override
  Future<({Post post, CursorPage<PostReply> replies})> thread(
    String postId, {
    String? cursor,
  }) async {
    final post = _post(postId);
    final all = (_s.replies[postId] ?? const <PostReply>[]).reversed.toList();
    return (post: post, replies: _page(all, cursor));
  }

  @override
  Future<void> deletePost(String postId) async {
    _s.posts.removeWhere((p) => p.id == postId);
  }

  @override
  Future<({Post? post, PostReply reply})> reply(
    String postId,
    String text,
  ) async {
    _guard(text, PostsConstants.postMaxChars);
    final post = _post(postId);
    final me = _me;
    final reply = PostReply(
      id: _s.nextId('reply'),
      postId: postId,
      author: PostAuthor(
        userId: me.userId,
        name: me.name,
        avatarUrl: me.avatarUrl,
        hasHalo: true,
      ),
      text: text,
      createdAt: DateTime.now(),
      isMine: true,
    );
    (_s.replies[postId] ??= []).add(reply);
    final updated = _bump(post, reply.createdAt!);
    // Someone in the thread answers you.
    _later(4, () => _fakeReplyTo(postId));
    return (post: updated, reply: reply);
  }

  @override
  Future<void> deleteReply(String postId, String replyId) async {
    _s.replies[postId]?.removeWhere((r) => r.id == replyId);
  }

  @override
  Future<({List<DmThread> threads, int? nextOffset})> dmThreads({
    int offset = 0,
  }) async {
    _ensureSeeded();
    final sorted = [..._s.threads]
      ..sort(
        (a, b) => (b.lastMessage?.createdAt ?? DateTime(0)).compareTo(
          a.lastMessage?.createdAt ?? DateTime(0),
        ),
      );
    return (threads: sorted, nextOffset: null);
  }

  @override
  Future<({CursorPage<DirectMessage> page, bool canDm})> dmMessages(
    String userId, {
    String? cursor,
  }) async {
    _ensureSeeded();
    final thread = _s.threads
        .where((t) => t.with_.userId == userId)
        .firstOrNull;
    final friend =
        thread?.with_ ??
        PostAuthor(userId: userId, name: 'Friend', isFriend: true);
    final all = _s.chatWith(friend, _me).reversed.toList();
    // "Can I write?" is about me: the demo's Halo switch.
    return (page: _page(all, cursor), canDm: _s.hasHalo);
  }

  @override
  Future<DirectMessage> sendDm(String userId, String text) async {
    _guard(text, PostsConstants.dmMaxChars);
    final thread = _s.threads
        .where((t) => t.with_.userId == userId)
        .firstOrNull;
    final me = _me;
    final dm = DirectMessage(
      id: _s.nextId('dm'),
      threadId: thread?.threadId ?? 'demo-thread-$userId',
      fromUserId: me.userId,
      fromName: me.name,
      fromAvatarUrl: me.avatarUrl,
      text: text,
      createdAt: DateTime.now(),
      isMine: true,
    );
    final friend =
        thread?.with_ ??
        PostAuthor(userId: userId, name: 'Friend', isFriend: true);
    _s.chatWith(friend, me).add(dm);
    // They read it, then answer.
    _later(2, () => _fakeRead(dm));
    _later(5, () => _fakeDmFrom(friend, dm.threadId));
    return dm;
  }

  @override
  Future<void> markDmRead(String userId) async {
    final i = _s.threads.indexWhere((t) => t.with_.userId == userId);
    if (i >= 0) {
      _s.threads[i] = _s.threads[i].copyWith(unreadCount: 0);
    }
  }

  // ── helpers ────────────────────────────────────────────────────────────

  static DateTime _created(Post p) =>
      p.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  void _ensureSeeded() {
    if (_s.posts.isEmpty) {
      // Chats before the map: place the posts around the player's fix.
      final pos = _ref.read(mapUserLocationNotifierProvider).value;
      _s.seedAround(
        pos?.latitude ?? 0,
        pos?.longitude ?? 0,
        people: _friends,
        me: _me,
      );
    }
  }

  Iterable<Post> _live(PostBounds b) {
    final now = DateTime.now();
    return _s.posts.where((p) {
      final loc = p.location;
      if (loc == null || p.isExpired(now)) {
        return false;
      }
      final inLat = loc.lat >= b.south && loc.lat <= b.north;
      final inLng = b.west <= b.east
          ? loc.lng >= b.west && loc.lng <= b.east
          : loc.lng >= b.west || loc.lng <= b.east;
      return inLat && inLng;
    });
  }

  /// Newest first; the cursor is the index to continue from.
  CursorPage<T> _page<T>(List<T> newestFirst, String? cursor) {
    final start = int.tryParse(cursor ?? '') ?? 0;
    final end = (start + _pageSize).clamp(0, newestFirst.length);
    return CursorPage(
      items: start >= newestFirst.length
          ? const []
          : newestFirst.sublist(start, end),
      nextCursor: end < newestFirst.length ? '$end' : null,
    );
  }

  Post _post(String postId) {
    final post = _s.posts.where((p) => p.id == postId).firstOrNull;
    if (post == null || post.isExpired(DateTime.now())) {
      throw const ApiException(
        type: ApiExceptionType.notFound,
        message: 'Post not found',
        statusCode: 404,
        errorCode: 'not_found',
      );
    }
    return post;
  }

  Post _bump(Post post, DateTime at) {
    final updated = post.copyWith(
      replyCount: post.replyCount + 1,
      lastReplyAt: at,
      expiresAt: at.add(PostsConstants.postTtl),
    );
    final i = _s.posts.indexWhere((p) => p.id == post.id);
    if (i >= 0) {
      _s.posts[i] = updated;
    }
    return updated;
  }

  /// The server's refusals, on demand: `badword`, `ratelimit`, too long.
  void _guard(String text, int max) {
    if (!_s.hasHalo) {
      throw const ApiException(
        type: ApiExceptionType.forbidden,
        message: 'Halo required',
        statusCode: 403,
        errorCode: 'halo_required',
      );
    }
    if (text.length > max) {
      throw ApiException(
        type: ApiExceptionType.validation,
        message: 'Too long',
        statusCode: 400,
        errorCode: 'too_long',
        errors: {'max_chars': max},
      );
    }
    final lower = text.toLowerCase();
    if (lower.contains('badword')) {
      throw const ApiException(
        type: ApiExceptionType.validation,
        message: "This can't be posted.",
        statusCode: 422,
        errorCode: 'content_refused',
      );
    }
    if (lower.contains('ratelimit')) {
      throw const ApiException(
        type: ApiExceptionType.server,
        message: 'Too many requests',
        statusCode: 429,
        errorCode: 'too_many_requests',
        errors: {'errorCode': 'rate_limited', 'retry_after': 240},
      );
    }
  }

  void _later(int seconds, void Function() run) {
    Timer(Duration(seconds: seconds + _rnd.nextInt(2)), () {
      if (_ref.mounted) {
        run();
      }
    });
  }

  void _fakeReplyTo(String postId) {
    final post = _s.posts.where((p) => p.id == postId).firstOrNull;
    if (post == null) {
      return;
    }
    final people = _friends;
    final who = people.isEmpty
        ? (userId: 'demo-user-1', name: 'Ana', avatarUrl: null)
        : people[_rnd.nextInt(people.length)];
    final reply = PostReply(
      id: _s.nextId('reply'),
      postId: postId,
      author: PostAuthor(
        userId: who.userId,
        name: who.name,
        avatarUrl: who.avatarUrl,
        hasHalo: true,
        isFriend: true,
      ),
      text: _s.cannedReply(_rnd),
      createdAt: DateTime.now(),
    );
    (_s.replies[postId] ??= []).add(reply);
    final updated = _bump(post, reply.createdAt!);
    final toMe = updated.isMine;
    unawaited(
      _route(
        PostsFcmTypes.postReply,
        {
          'post': _postJson(updated),
          'reply': _replyJson(reply),
          'halo': toMe,
          if (toMe) 'halo_text': '${who.name}: ${reply.text}',
        },
        silent: !toMe,
        title: toMe ? '${who.name} replied' : null,
        body: toMe ? reply.text : null,
      ),
    );
  }

  void _fakeRead(DirectMessage dm) {
    unawaited(
      _route(PostsFcmTypes.dmRead, {
        'thread_id': dm.threadId,
        'reader_id': 'demo',
        'read_at': DateTime.now().toUtc().toIso8601String(),
        'dm_ids': [dm.id],
      }, silent: true),
    );
  }

  void _fakeDmFrom(PostAuthor friend, String threadId) {
    final dm = DirectMessage(
      id: _s.nextId('dm'),
      threadId: threadId,
      fromUserId: friend.userId,
      fromName: friend.displayName,
      fromAvatarUrl: friend.avatarUrl,
      text: _s.cannedDm(_rnd),
      createdAt: DateTime.now(),
    );
    _s.chatWith(friend, _me).add(dm);
    unawaited(
      _route(
        PostsFcmTypes.dm,
        {
          'dm': _dmJson(dm),
          'halo': true,
          'halo_text': '${friend.displayName}: ${dm.text}',
        },
        title: friend.displayName,
        body: dm.text,
      ),
    );
  }

  Future<void> _route(
    String type,
    Map<String, dynamic> data, {
    bool silent = false,
    String? title,
    String? body,
  }) {
    final flat = <String, dynamic>{
      'type': type,
      'category': PostsFcmTypes.category,
      ...data,
    };
    return _ref
        .read(appMessageRouterProvider)
        .route(
          AppMessage(
            channel: AppMessageChannel.websocket,
            type: type,
            category: PostsFcmTypes.category,
            raw: flat,
            flat: flat,
            silent: silent,
            title: title,
            body: body,
          ),
        );
  }

  static String? _iso(DateTime? t) => t?.toUtc().toIso8601String();

  static Map<String, dynamic> _authorJson(PostAuthor a) => {
    'user_id': a.userId,
    'name': a.name,
    'avatar_url': a.avatarUrl,
    'has_halo': a.hasHalo,
    'is_friend': a.isFriend,
  };

  static Map<String, dynamic> _postJson(Post p) => {
    'post_id': p.id,
    'author': _authorJson(p.author),
    'text': p.text,
    'location': p.location == null
        ? null
        : {
            'kind': p.location!.kind == PostLocationKind.exact
                ? 'exact'
                : 'city',
            'lat': p.location!.lat,
            'long': p.location!.lng,
            'city_name': p.location!.cityName,
          },
    'reply_count': p.replyCount,
    'last_reply_at': _iso(p.lastReplyAt),
    'expires_at': _iso(p.expiresAt),
    'created_at': _iso(p.createdAt),
    'can_reply': p.canReply,
    'is_mine': p.isMine,
  };

  static Map<String, dynamic> _replyJson(PostReply r) => {
    'reply_id': r.id,
    'post_id': r.postId,
    'author': _authorJson(r.author),
    'text': r.text,
    'created_at': _iso(r.createdAt),
    'is_mine': r.isMine,
  };

  static Map<String, dynamic> _dmJson(DirectMessage d) => {
    'dm_id': d.id,
    'thread_id': d.threadId,
    'from': {
      'user_id': d.fromUserId,
      'name': d.fromName,
      'avatar_url': d.fromAvatarUrl,
    },
    'text': d.text,
    'created_at': _iso(d.createdAt),
    'read_at': _iso(d.readAt),
    'is_mine': d.isMine,
  };
}
