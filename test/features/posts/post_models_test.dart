import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';

Map<String, dynamic> postJson({
  String id = 'p1',
  Object? location = const {
    'kind': 'city',
    'lat': 28.59,
    'long': 77.22,
    'city_name': 'New Delhi',
  },
  String expiresAt = '2026-11-20T06:30:00Z',
}) => {
  'post_id': id,
  'author': {
    'user_id': 'u_9',
    'name': 'Mack',
    'avatar_url':
        'https://storage.example/avatars/u9/128.png?X-Goog-Signature=abc',
    'has_halo': true,
    'is_friend': false,
  },
  'text': 'Anyone up for a walk at Lodhi Garden?',
  'location': location,
  'reply_count': 4,
  'last_reply_at': '2026-11-19T06:30:00Z',
  'expires_at': expiresAt,
  'created_at': '2026-11-19T05:10:00Z',
  'can_reply': true,
  'is_mine': false,
};

void main() {
  group('Post.fromJson', () {
    test('reads the contract sample', () {
      final post = Post.fromJson(postJson())!;
      expect(post.id, 'p1');
      expect(post.author.displayName, 'Mack');
      expect(post.author.hasHalo, isTrue);
      expect(post.location!.kind, PostLocationKind.city);
      expect(post.location!.cityName, 'New Delhi');
      expect(post.replyCount, 4);
      expect(post.canReply, isTrue);
      expect(post.isMine, isFalse);
    });

    test('exact and missing locations', () {
      final exact = Post.fromJson(
        postJson(location: {'kind': 'exact', 'lat': 1.5, 'long': 2.5}),
      )!;
      expect(exact.location!.kind, PostLocationKind.exact);
      expect(Post.fromJson(postJson(location: null))!.location, isNull);
    });

    test('no id or author is not a post', () {
      expect(Post.fromJson({'text': 'x'}), isNull);
      expect(Post.fromJson('nope'), isNull);
    });

    test('lifeLeft shrinks to zero at expiry', () {
      final post = Post.fromJson(postJson())!;
      final end = post.expiresAt!;
      expect(post.lifeLeft(end.subtract(const Duration(hours: 24))), 1.0);
      expect(
        post.lifeLeft(end.subtract(const Duration(hours: 6))),
        closeTo(0.25, 0.001),
      );
      expect(post.lifeLeft(end.add(const Duration(minutes: 1))), 0.0);
      expect(post.isExpired(end), isTrue);
    });
  });

  test('avatar cache key drops the signed query', () {
    final a = postAvatarCacheKey('u1', 'https://x/a/128.png?sig=1');
    final b = postAvatarCacheKey('u1', 'https://x/a/128.png?sig=2');
    expect(a, b);
    expect(a, 'post_author:u1:/a/128.png');
    expect(postAvatarCacheKey('u1', null), isNull);
  });

  test('PostCell keeps only real posts', () {
    final cell = PostCell.fromJson({
      'cell_id': 'c1',
      'lat': 1,
      'long': 2,
      'count': 7,
      'posts': [postJson(), 'junk', postJson(id: 'p2')],
    })!;
    expect(cell.posts.map((p) => p.id), ['p1', 'p2']);
    expect(cell.count, 7);
  });

  test('DM thread and message', () {
    final thread = DmThread.fromJson({
      'thread_id': 't1',
      'with': {'user_id': 'u2', 'name': 'Ana'},
      'last_message': {
        'dm_id': 'd1',
        'thread_id': 't1',
        'from': {'user_id': 'u2', 'name': 'Ana'},
        'text': 'hi',
        'created_at': '2026-11-19T05:10:00Z',
        'read_at': null,
        'is_mine': false,
      },
      'unread_count': 2,
      'can_dm': true,
    })!;
    expect(thread.with_.displayName, 'Ana');
    expect(thread.lastMessage!.text, 'hi');
    expect(thread.unreadCount, 2);
    expect(thread.lastMessage!.readAt, isNull);
    final read = thread.lastMessage!.markRead(DateTime(2026));
    expect(read.readAt, DateTime(2026));
  });

  group('postsErrorText', () {
    ApiException err(
      String code, {
      int status = 400,
      Map<String, dynamic>? errors,
    }) => ApiException(
      type: ApiExceptionType.validation,
      message: 'x',
      statusCode: status,
      errorCode: code,
      errors: errors,
    );

    test('known codes read calmly', () {
      expect(
        postsErrorText(err('content_refused')),
        contains("can't be posted"),
      );
      expect(postsErrorText(err('too_long'), maxChars: 500), contains('500'));
      expect(
        postsErrorText(err('recipient_halo_required'), recipientName: 'Ana'),
        'Ana needs a Halo to get messages.',
      );
    });

    test('429 keeps the server code and wait', () {
      final e = err(
        'too_many_requests',
        status: 429,
        errors: {'errorCode': 'rate_limited', 'retry_after': 150},
      );
      expect(postsErrorText(e), "You're sending a lot. Try again in 3 min.");
    });
  });

  test('time labels', () {
    final now = DateTime(2026, 11, 20, 12);
    expect(
      postTimeLeft(now.add(const Duration(hours: 18, minutes: 5)), now),
      '18 h left',
    );
    expect(
      postTimeLeft(now.add(const Duration(minutes: 45)), now),
      '45 min left',
    );
    expect(postTimeLeft(now, now), 'Ending');
    expect(postAge(now.subtract(const Duration(minutes: 5)), now), '5m');
    expect(postAge(now.subtract(const Duration(hours: 3)), now), '3h');
  });
}
