import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/posts/models/posts_error_text.dart';
import 'package:noa/features/posts/providers/posts_demo_mode_provider.dart';
import 'package:noa/features/posts/services/demo_posts_repository.dart';
import 'package:noa/features/posts/services/demo_posts_store.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

/// The demo never calls the network.
class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer container;
  late PostsRepository repo;

  setUp(() {
    DemoPostsStore.instance.reset();
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(_NoApi()),
        currentUserIdProvider.overrideWithValue('me'),
        currentUserDisplayNameProvider.overrideWithValue('Me'),
        currentUserAvatarUrlProvider.overrideWithValue(null),
      ],
    );
    container.read(postsDemoModeProvider.notifier).set(true);
    repo = container.read(postsRepositoryProvider);
  });

  tearDown(() => container.dispose());

  const local = PostBounds(
    south: 28.49,
    west: 77.21,
    north: 28.52,
    east: 77.24,
  );

  test('latest lists every post, no place too, newest first', () async {
    await repo.grid(local, grid: 0.01);
    final first = await repo.latest();
    expect(first.items, hasLength(10));
    expect(first.nextCursor, isNotNull);
    final rest = await repo.latest(cursor: first.nextCursor);
    final all = [...first.items, ...rest.items];
    expect(all.where((p) => p.location == null), hasLength(2));
    for (var i = 1; i < all.length; i++) {
      expect(
        all[i - 1].createdAt!.isBefore(all[i].createdAt!),
        isFalse,
        reason: 'newest first',
      );
    }
    final grid = await repo.grid(local, grid: 0.01);
    final onMap = {
      for (final c in grid)
        for (final p in c.posts) p.id,
    };
    expect(
      all.where((p) => p.location == null).map((p) => p.id),
      everyElement(isNot(isIn(onMap))),
    );
  });

  test('demo mode swaps in the demo repository', () {
    expect(repo, isA<DemoPostsRepository>());
  });

  test('posts appear around the first area, threads page by 10', () async {
    final cells = await repo.grid(local, grid: 0.01);
    final posts = [for (final c in cells) ...c.posts];
    expect(cells.fold<int>(0, (n, c) => n + c.count), greaterThanOrEqualTo(6));
    final listed = await repo.list(local);
    expect(listed.items.length, greaterThanOrEqualTo(6));
    expect(listed.items.where((p) => p.isMine), isNotEmpty);

    final busy = posts.firstWhere((p) => p.replyCount >= 12);
    final first = await repo.thread(busy.id);
    expect(first.replies.items.length, 10);
    expect(first.replies.nextCursor, isNotNull);
    final second = await repo.thread(busy.id, cursor: first.replies.nextCursor);
    expect(second.replies.items, isNotEmpty);
  });

  test('rules, then the server refusals on demand', () async {
    expect((await repo.me()).termsAccepted, isFalse);
    expect((await repo.acceptTerms('demo-1')).termsAccepted, isTrue);
    await repo.grid(local);

    Future<String?> codeFor(String text) async {
      try {
        await repo.createPost(text);
        return null;
      } on ApiException catch (e) {
        return postsErrorCode(e);
      }
    }

    expect(await codeFor('this has a badword'), 'content_refused');
    expect(await codeFor('ratelimit me'), 'rate_limited');
    expect(await codeFor('x' * 501), 'too_long');
    expect(await codeFor('hello map'), isNull);

    DemoPostsStore.instance.hasHalo = false;
    expect(await codeFor('no halo'), 'halo_required');
  });

  test('chats: unread counts; writing depends only on my Halo', () async {
    await repo.grid(local);
    final page = await repo.dmThreads();
    expect(page.threads.length, 4);
    expect(page.threads.any((t) => t.unreadCount > 0), isTrue);
    final friend = page.threads.first.with_.userId;
    expect((await repo.dmMessages(friend)).canDm, isTrue);
    DemoPostsStore.instance.hasHalo = false;
    expect((await repo.dmMessages(friend)).canDm, isFalse);
  });
}
