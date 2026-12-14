import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_threads_provider.dart';
import 'package:noa/features/posts/providers/posts_list_talks.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts chats loads.
class _CountingRepo extends PostsRepository {
  _CountingRepo() : super(apiClient: _NoApi());

  int loads = 0;

  @override
  Future<({List<DmThread> threads, int? nextOffset})> dmThreads({
    int offset = 0,
  }) async {
    loads++;
    return (threads: const <DmThread>[], nextOffset: null);
  }
}

Post _post(String id, DateTime created, {PostLocation? location}) => Post(
  id: id,
  author: PostAuthor(userId: 'u-$id', name: 'Person $id'),
  text: 'Post $id',
  location: location,
  createdAt: created,
  expiresAt: created.add(PostsConstants.postTtl),
);

void main() {
  group('Latest posts', () {
    final now = DateTime(2026, 11, 21, 12);

    test('newest at the bottom, no place said, expired left out', () {
      final talk = latestPostsTalk(
        newestFirst: [
          _post('new', now.subtract(const Duration(minutes: 5))),
          _post(
            'city',
            now.subtract(const Duration(hours: 1)),
            location: const PostLocation(
              kind: PostLocationKind.city,
              lat: 28.6,
              lng: 77.2,
              cityName: 'New Delhi',
            ),
          ),
          _post('old', now.subtract(const Duration(hours: 30))),
        ],
        loading: false,
        hasEarlier: true,
        now: now,
        onOpen: (_) {},
        onLoadEarlier: () {},
      );
      expect(talk.id, PostsTalkIds.latest);
      final entries = talk.thread!.entries;
      expect(entries.map((e) => e.id), ['city', 'new']);
      expect(entries.first.caption, startsWith('📍 New Delhi'));
      expect(entries.last.caption, startsWith('No place'));
      expect(talk.thread!.hasEarlier, isTrue);
      // A long post is cut in the list; opening it shows all of it.
      expect(
        entries.map((e) => e.maxLines),
        everyElement(PostsConstants.listPostLines),
      );
    });

    test("an area's list cuts long posts too", () {
      final talk = cellPostsTalk(
        posts: [_post('a', now.subtract(const Duration(minutes: 5)))],
        loading: false,
        now: now,
        onOpen: (_) {},
        cellId: 'c1',
      );
      expect(
        talk.thread!.entries.single.maxLines,
        PostsConstants.listPostLines,
      );
    });

    test('Chats offers Latest posts beside New post', () {
      var opened = false;
      final talk = chatsTalk(
        threads: const [],
        loading: false,
        now: now,
        onOpen: (_) {},
        onNewPost: () {},
        onLatest: () => opened = true,
      );
      final latest = talk.actions.firstWhere(
        (a) => a.label.contains('Latest posts'),
      );
      latest.onTap!();
      expect(opened, isTrue);
      expect(talk.actions.last.primary, isTrue);
    });
  });

  group('chats on app resume', () {
    late _CountingRepo repo;
    late DateTime now;
    late ProviderContainer container;

    // Away and back, in the order the platform reports it.
    void resume(WidgetTester tester) {
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    setUp(() {
      repo = _CountingRepo();
      now = DateTime(2026, 11, 21, 12);
      container = ProviderContainer(
        overrides: [
          postsRepositoryProvider.overrideWithValue(repo),
          dmThreadsClockProvider.overrideWithValue(() => now),
        ],
      );
    });

    tearDown(() => container.dispose());

    testWidgets('asks again only when the list is 30 s old', (tester) async {
      final sub = container.listen(dmThreadsProvider, (_, _) {});
      await container.read(dmThreadsProvider.future);
      expect(repo.loads, 1);

      now = now.add(const Duration(seconds: 10));
      resume(tester);
      await tester.pump();
      expect(repo.loads, 1);

      now = now.add(PostsConstants.chatsResumeRefresh);
      resume(tester);
      await tester.pump();
      expect(repo.loads, 2);
      sub.close();
    });
  });
}
