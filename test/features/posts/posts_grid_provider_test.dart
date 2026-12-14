import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/post_map_bubbles_provider.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/services/posts_repository.dart';
import 'package:noa/models/friend_search_user.dart';

/// Nobody's profile loads (a bubble with no avatar asks for the embryo).
class _NoFriends implements FriendsRepository {
  @override
  Future<FriendSearchUser> fetchDiscoverUser(String userId) =>
      Future.error(StateError('offline'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepo implements PostsRepository {
  _FakeRepo(this.cells);

  List<PostCell> cells;
  double? lastGrid;
  int calls = 0;
  PostBounds? lastAsked;

  @override
  Future<List<PostCell>> grid(PostBounds bounds, {double? grid}) async {
    calls++;
    lastGrid = grid;
    lastAsked = bounds;
    return cells;
  }

  @override
  Future<CursorPage<Post>> list(PostBounds bounds, {String? cursor}) async {
    calls++;
    lastAsked = bounds;
    return const CursorPage(items: []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Post _post(
  String id, {
  double lat = 28.6,
  double lng = 77.2,
  bool friend = false,
  bool mine = false,
  DateTime? created,
}) {
  final now = DateTime.now();
  return Post(
    id: id,
    author: PostAuthor(userId: 'a$id', name: 'A$id', isFriend: friend),
    text: 'hello $id',
    location: PostLocation(kind: PostLocationKind.city, lat: lat, lng: lng),
    createdAt: created ?? now,
    expiresAt: now.add(const Duration(hours: 20)),
    isMine: mine,
  );
}

void main() {
  const bounds = PostBounds(south: 28, west: 77, north: 29, east: 78);

  test('grid step follows the area span', () {
    expect(
      postsGridStepFor(
        const PostBounds(south: -60, west: -170, north: 70, east: 170),
      ),
      10,
    );
    expect(postsGridStepFor(bounds), 0.25);
    expect(
      postsGridStepFor(
        const PostBounds(south: 28.6, west: 77.2, north: 28.61, east: 77.21),
      ),
      0.01,
    );
  });

  test('load, add, change and remove posts', () async {
    final repo = _FakeRepo([
      PostCell(
        cellId: 'c1',
        lat: 28.6,
        lng: 77.2,
        count: 1,
        posts: [_post('1')],
      ),
    ]);
    final container = ProviderContainer(
      overrides: [postsRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final grid = container.read(postsGridProvider.notifier);
    await grid.load(bounds);
    expect(repo.lastGrid, 0.25);
    expect(container.read(postsGridProvider).cells.single.posts.single.id, '1');

    // A new post in the same cell joins it; one outside the area is ignored.
    grid.addPost(_post('2', lat: 28.61, lng: 77.21));
    grid.addPost(_post('far', lat: 10, lng: 10));
    final cell = container.read(postsGridProvider).cells.single;
    expect(cell.posts.map((p) => p.id), ['2', '1']);
    expect(cell.count, 2);

    grid.applyPost(_post('1').copyWith(replyCount: 5));
    expect(
      container.read(postsGridProvider).cells.single.posts.last.replyCount,
      5,
    );

    grid.removePost('2');
    grid.removePost('1');
    expect(container.read(postsGridProvider).cells, isEmpty);
  });

  test('a live post joins the server cell it falls in, not the nearest '
      'bubble', () async {
    // 0.25° cells: cell 114:308 is 28.5–28.75 N, 77.0–77.25 E. Its bubble
    // sits at the mean of its posts, near the cell's south-west corner.
    final repo = _FakeRepo([
      PostCell(
        cellId: '114:308:0.25',
        lat: 28.51,
        lng: 77.01,
        count: 1,
        posts: [_post('1', lat: 28.51, lng: 77.01)],
      ),
    ]);
    final container = ProviderContainer(
      overrides: [postsRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final grid = container.read(postsGridProvider.notifier);
    await grid.load(bounds);

    // Same cell, far corner (more than half a step from the bubble).
    grid.addPost(_post('same', lat: 28.74, lng: 77.24));
    // Next cell north, but within half a step of the bubble.
    grid.addPost(_post('next', lat: 28.76, lng: 77.01));
    // A second live post in that new cell joins it.
    grid.addPost(_post('next2', lat: 28.9, lng: 77.2));

    final cells = container.read(postsGridProvider).cells;
    expect(cells, hasLength(2));
    expect(cells[0].cellId, '114:308:0.25');
    expect(cells[0].posts.map((p) => p.id), ['same', '1']);
    expect(cells[1].cellId, '115:308:0.25');
    expect(cells[1].posts.map((p) => p.id), ['next2', 'next']);
  });

  test(
    "map bubble: the newest, even over a friend's; +N for the rest",
    () async {
      final now = DateTime.now();
      final repo = _FakeRepo([
        PostCell(
          cellId: 'c1',
          lat: 28.6,
          lng: 77.2,
          count: 3,
          posts: [
            _post('new', created: now),
            _post(
              'friend',
              friend: true,
              created: now.subtract(const Duration(hours: 2)),
            ),
            _post('old', created: now.subtract(const Duration(hours: 5))),
          ],
        ),
      ]);
      final container = ProviderContainer(
        overrides: [
          postsRepositoryProvider.overrideWithValue(repo),
          friendsRepositoryProvider.overrideWithValue(_NoFriends()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(postsGridProvider.notifier).load(bounds);
      final bubbles = container.read(postMapBubblesProvider);
      expect(bubbles.single.postId, 'new');
      expect(bubbles.single.morePosts, 2);
      expect(bubbles.single.life, greaterThan(0.8));
    },
  );

  test('the same area is not fetched again within a minute', () async {
    final repo = _FakeRepo(const []);
    final container = ProviderContainer(
      overrides: [postsRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final grid = container.read(postsGridProvider.notifier);
    await grid.load(bounds);
    // A small pan inside what was loaded, same grid step: skipped.
    await grid.load(
      const PostBounds(south: 28.05, west: 77.05, north: 28.95, east: 77.95),
    );
    expect(repo.calls, 1);
    await grid.reload(force: true);
    expect(repo.calls, 2);
    // Outside the loaded area: fetched.
    await grid.load(const PostBounds(south: 30, west: 77, north: 31, east: 78));
    expect(repo.calls, 3);
  });

  group('Local list area', () {
    // A portrait phone screen at 28.6 N: ~890 m tall, ~445 m wide.
    const view = PostBounds(
      south: 28.596,
      west: 77.19747,
      north: 28.604,
      east: 77.20253,
    );

    ({_FakeRepo repo, PostsGridNotifier grid}) setUp() {
      final repo = _FakeRepo(const []);
      final container = ProviderContainer(
        overrides: [postsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      return (repo: repo, grid: container.read(postsGridProvider.notifier));
    }

    test('asks a padded area around the screen', () async {
      final s = setUp();
      await s.grid.load(view);
      final asked = s.repo.lastAsked!;
      expect(asked.south, lessThan(view.south));
      expect(asked.north, greaterThan(view.north));
      expect(asked.west, lessThan(view.west));
      expect(asked.east, greaterThan(view.east));
      // A quarter of the longer side (the height) on every side.
      expect(asked.north - asked.south, closeTo(0.012, 1e-6));
    });

    test('a compass turn on the spot does not refetch', () async {
      final s = setUp();
      await s.grid.load(view);
      // The same screen turned 30 degrees: its bounding box is ~830 m wide
      // and ~993 m tall around the same centre.
      await s.grid.load(
        const PostBounds(
          south: 28.59554,
          west: 77.19527,
          north: 28.60446,
          east: 77.20473,
        ),
      );
      expect(s.repo.calls, 1);
    });

    test('a little GPS drift does not refetch', () async {
      final s = setUp();
      await s.grid.load(view);
      // ~100 m north-east.
      await s.grid.load(
        const PostBounds(
          south: 28.5969,
          west: 77.1985,
          north: 28.6049,
          east: 77.2036,
        ),
      );
      expect(s.repo.calls, 1);
    });

    test('panning a full screen away refetches', () async {
      final s = setUp();
      await s.grid.load(view);
      await s.grid.load(
        const PostBounds(
          south: 28.604,
          west: 77.19747,
          north: 28.612,
          east: 77.20253,
        ),
      );
      expect(s.repo.calls, 2);
    });

    test('a grid-sized area is asked exactly as shown', () async {
      final s = setUp();
      await s.grid.load(bounds);
      final asked = s.repo.lastAsked!;
      expect(asked.south, bounds.south);
      expect(asked.west, bounds.west);
      expect(asked.north, bounds.north);
      expect(asked.east, bounds.east);
    });
  });

  group('across the date line', () {
    // Fiji to Hawaii on Global; every box here is over 60 degrees tall, so
    // all use the same grid step.
    const pacific = PostBounds(south: -18, west: 166, north: 48, east: -159);

    ({_FakeRepo repo, PostsGridNotifier grid}) setUp() {
      final repo = _FakeRepo(const []);
      final container = ProviderContainer(
        overrides: [postsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      return (repo: repo, grid: container.read(postsGridProvider.notifier));
    }

    test('the same view is not fetched again within a minute', () async {
      final s = setUp();
      await s.grid.load(pacific);
      expect(s.repo.lastAsked!.west, 166);
      expect(s.repo.lastAsked!.east, -159);
      await s.grid.load(
        const PostBounds(south: -17, west: 168, north: 47, east: -160),
      );
      expect(s.repo.calls, 1);
    });

    test('a box on either side of it is inside the loaded view', () async {
      final s = setUp();
      await s.grid.load(pacific);
      await s.grid.load(
        const PostBounds(south: -15, west: 170, north: 47, east: 179),
      );
      await s.grid.load(
        const PostBounds(south: -15, west: -175, north: 47, east: -165),
      );
      expect(s.repo.calls, 1);
    });

    test('a view across it is not inside a plain loaded box', () async {
      final s = setUp();
      await s.grid.load(
        const PostBounds(south: -18, west: -170, north: 48, east: 170),
      );
      await s.grid.load(pacific);
      expect(s.repo.calls, 2);
    });
  });
}
