import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/posts_demo_mode_provider.dart';
import 'package:noa/features/posts/services/demo_posts_repository.dart';

final _log = Logger('PostsRepository');

/// Map bounds for the posts grid and the "+N" list.
class PostBounds {
  const PostBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  /// The map's visible region as the server takes it. After a pan past the
  /// date line MapLibre gives longitudes outside -180..180 (`west=-194`),
  /// which the server refuses ("Bad map bounds"). Wrapped into range, a view
  /// across the date line becomes `west > east`, which it accepts. A view a
  /// whole world wide or more is -180..180; latitudes are clamped to ±90.
  factory PostBounds.fromMapView({
    required double south,
    required double west,
    required double north,
    required double east,
  }) {
    final clampedSouth = south.clamp(-90.0, 90.0);
    final clampedNorth = north.clamp(-90.0, 90.0);
    if ((east - west).abs() >= 360) {
      return PostBounds(
        south: clampedSouth,
        west: -180,
        north: clampedNorth,
        east: 180,
      );
    }
    return PostBounds(
      south: clampedSouth,
      west: _wrapLng(west),
      north: clampedNorth,
      east: _wrapLng(east),
    );
  }

  final double south;
  final double west;
  final double north;
  final double east;

  /// Longitude into -180..180 (180 itself stays 180).
  static double _wrapLng(double lng) {
    if (lng >= -180 && lng <= 180) {
      return lng;
    }
    return ((lng + 180) % 360 + 360) % 360 - 180;
  }

  Map<String, dynamic> toQuery() => {
    'south': south,
    'west': west,
    'north': north,
    'east': east,
  };
}

/// Posts, reply threads and friend DMs (noaapi `docs/posts-and-chat.md`).
/// Every call throws [ApiException] on a refusal; the `errorCode` says why
/// (`halo_required`, `terms_required`, `content_refused`, `rate_limited`,
/// `not_found`, …).
class PostsRepository extends BaseRepository {
  PostsRepository({required ApiClient apiClient}) : super(apiClient);

  Future<PostsMe> me() async {
    final data = await _get(ApiEndpoints.postsMe);
    return PostsMe.fromJson(data);
  }

  /// Returns the status after accepting.
  Future<PostsMe> acceptTerms(String version) async {
    final data = await _post(ApiEndpoints.postsTerms, {'version': version});
    return PostsMe.fromJson(data);
  }

  Future<Post> createPost(String text) async {
    final data = await _post(ApiEndpoints.posts, {'text': text});
    final post = Post.fromJson(data);
    if (post == null) {
      throw const ApiException(
        type: ApiExceptionType.unknown,
        message: 'Unexpected post reply',
      );
    }
    return post;
  }

  /// Map bubbles inside [bounds]; [grid] (degrees) is one of the server's
  /// steps (0.01 … 10), or null for its default.
  Future<List<PostCell>> grid(PostBounds bounds, {double? grid}) async {
    final data = await _get(
      ApiEndpoints.postsGrid,
      query: {...bounds.toQuery(), 'grid': ?grid},
    );
    final cells = data['cells'];
    return [
      if (cells is List)
        for (final c in cells) ?PostCell.fromJson(c),
    ];
  }

  /// Posts inside [bounds] (a cell's "+N" list), newest first.
  Future<CursorPage<Post>> list(PostBounds bounds, {String? cursor}) =>
      _posts({...bounds.toQuery(), 'cursor': ?cursor});

  /// Every post I can see, newest first, those without a place too.
  Future<CursorPage<Post>> latest({String? cursor}) =>
      _posts({'cursor': ?cursor});

  Future<CursorPage<Post>> _posts(Map<String, Object?> query) async {
    final data = await _get(ApiEndpoints.posts, query: query);
    final posts = data['posts'];
    return CursorPage(
      items: [
        if (posts is List)
          for (final p in posts) ?Post.fromJson(p),
      ],
      nextCursor: _cursor(data['next_cursor']),
    );
  }

  /// The post and one page of its replies (newest first).
  Future<({Post post, CursorPage<PostReply> replies})> thread(
    String postId, {
    String? cursor,
  }) async {
    final data = await _get(
      ApiEndpoints.post(postId),
      query: {'cursor': ?cursor},
    );
    final post = Post.fromJson(data['post']);
    if (post == null) {
      throw const ApiException(
        type: ApiExceptionType.notFound,
        message: 'Post not found',
        statusCode: 404,
        errorCode: 'not_found',
      );
    }
    final replies = data['replies'];
    return (
      post: post,
      replies: CursorPage(
        items: [
          if (replies is List)
            for (final r in replies) ?PostReply.fromJson(r),
        ],
        nextCursor: _cursor(data['next_cursor']),
      ),
    );
  }

  Future<void> deletePost(String postId) async {
    final response = await apiClient.delete<dynamic>(ApiEndpoints.post(postId));
    _check(response, 'delete post');
  }

  Future<({Post? post, PostReply reply})> reply(
    String postId,
    String text,
  ) async {
    final data = await _post(ApiEndpoints.postReplies(postId), {'text': text});
    final reply = PostReply.fromJson(data['reply']);
    if (reply == null) {
      throw const ApiException(
        type: ApiExceptionType.unknown,
        message: 'Unexpected reply',
      );
    }
    return (post: Post.fromJson(data['post']), reply: reply);
  }

  Future<void> deleteReply(String postId, String replyId) async {
    final response = await apiClient.delete<dynamic>(
      ApiEndpoints.postReply(postId, replyId),
    );
    _check(response, 'delete reply');
  }

  Future<({List<DmThread> threads, int? nextOffset})> dmThreads({
    int offset = 0,
  }) async {
    final data = await _get(ApiEndpoints.dms, query: {'offset': offset});
    final threads = data['threads'];
    return (
      threads: <DmThread>[
        if (threads is List)
          for (final t in threads) ?DmThread.fromJson(t),
      ],
      nextOffset: (data['next_offset'] as num?)?.toInt(),
    );
  }

  /// Messages with a friend, newest first, and whether a DM can be sent.
  Future<({CursorPage<DirectMessage> page, bool canDm})> dmMessages(
    String userId, {
    String? cursor,
  }) async {
    final data = await _get(
      ApiEndpoints.dmWith(userId),
      query: {'cursor': ?cursor},
    );
    final messages = data['messages'];
    return (
      page: CursorPage(
        items: [
          if (messages is List)
            for (final m in messages) ?DirectMessage.fromJson(m),
        ],
        nextCursor: _cursor(data['next_cursor']),
      ),
      canDm: data['can_dm'] == true,
    );
  }

  Future<DirectMessage> sendDm(String userId, String text) async {
    final data = await _post(ApiEndpoints.dmWith(userId), {'text': text});
    final dm = DirectMessage.fromJson(data);
    if (dm == null) {
      throw const ApiException(
        type: ApiExceptionType.unknown,
        message: 'Unexpected message reply',
      );
    }
    return dm;
  }

  Future<void> markDmRead(String userId) async {
    await _post(ApiEndpoints.dmRead(userId), const {});
  }

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response = await apiClient.get<Map<String, dynamic>>(
      path,
      queryParameters: query,
      fromJson: (json) => json,
    );
    return _body(response, 'GET $path');
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      path,
      data: body,
      fromJson: (json) => json,
    );
    return _body(response, 'POST $path');
  }

  Map<String, dynamic> _body(
    ApiResponse<Map<String, dynamic>> response,
    String what,
  ) {
    switch (response) {
      case ApiSuccess(:final data):
        // Some routes wrap the payload in `data`; these do not, but accept
        // both.
        final inner = data['data'];
        return inner is Map ? inner.cast<String, dynamic>() : data;
      case ApiError(:final exception):
        _log.info(
          '$what failed status=${exception.statusCode} '
          'code=${postsErrorCode(exception)}',
        );
        throw exception;
    }
  }

  void _check(ApiResponse<dynamic> response, String what) {
    if (response case ApiError(:final exception)) {
      _log.info(
        '$what failed status=${exception.statusCode} '
        'code=${postsErrorCode(exception)}',
      );
      throw exception;
    }
  }

  static String? _cursor(Object? value) {
    final v = value?.toString().trim() ?? '';
    return v.isEmpty ? null : v;
  }
}

final postsRepositoryProvider = Provider<PostsRepository>((ref) {
  // Developer tools demo: made-up posts and chats, no server.
  if (ref.watch(postsDemoModeProvider)) {
    return DemoPostsRepository(ref, apiClient: ref.read(apiClientProvider));
  }
  return PostsRepository(apiClient: ref.read(apiClientProvider));
});
