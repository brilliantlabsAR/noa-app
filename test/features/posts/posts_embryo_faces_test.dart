import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/post_map_bubbles_provider.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';
import 'package:noa/models/friend_search_user.dart';

/// The map's posts, fixed: one area with a post by someone not hatched.
class _Grid extends PostsGridNotifier {
  _Grid(this.cells);

  final List<PostCell> cells;

  @override
  PostsGridState build() => PostsGridState(cells: cells);
}

/// Profiles as the map gets them: two not hatched yet, one with a picture.
class _Friends implements FriendsRepository {
  int calls = 0;

  @override
  Future<FriendSearchUser> fetchDiscoverUser(String userId) async {
    calls++;
    return switch (userId) {
      'wartal' => const FriendSearchUser(
        userId: 'wartal',
        username: 'wartal',
        genesisOnboardingStep: 1,
      ),
      'tarantu' => const FriendSearchUser(
        userId: 'tarantu',
        username: 'tarantu',
        genesisOnboardingStep: 3,
      ),
      _ => FriendSearchUser(
        userId: userId,
        username: userId,
        avatar: 'https://cdn/a.png',
        avatarId: 'a',
        avatarVersion: 1,
        isGenesisCompleted: true,
      ),
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Friends friends;
  late ProviderContainer container;

  setUp(() {
    friends = _Friends();
    container = ProviderContainer(
      overrides: [friendsRepositoryProvider.overrideWithValue(friends)],
    );
  });

  tearDown(() => container.dispose());

  PostsPortraitsNotifier portraits() =>
      container.read(postsPortraitsProvider.notifier);

  const wartal = PostAuthor(userId: 'wartal', name: 'wartal');
  const tarantu = PostAuthor(userId: 'tarantu', name: 'tarantu');
  const alex = PostAuthor(
    userId: 'alex',
    name: 'ALEX',
    avatarUrl: 'https://cdn/alex.png?sig=1',
  );

  test('no avatar: the embryo at their step, as on the map', () async {
    expect(portraits().embryoFor(wartal), isNull);
    expect(portraits().embryoFor(tarantu), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(portraits().embryoFor(wartal), AvatarConstants.embryoAsset(1));
    expect(portraits().embryoFor(tarantu), AvatarConstants.embryoAsset(3));
    // Looked up once each.
    expect(friends.calls, 2);
  });

  test('anyone with an avatar is never looked up for it', () {
    expect(portraits().embryoFor(alex), isNull);
    expect(friends.calls, 0);
  });

  test('replies in a post draw the embryo', () {
    final talk = postTalk(
      thread: const PostThreadState(
        postId: 'p1',
        post: Post(id: 'p1', author: alex, text: 'Rain again'),
        replies: [
          PostReply(id: 'r1', postId: 'p1', author: wartal, text: 'snacks'),
          PostReply(id: 'r2', postId: 'p1', author: alex, text: 'ok'),
        ],
      ),
      now: DateTime(2026, 11, 21),
      onSend: (_) async => true,
      onLoadEarlier: () {},
      onPostMenu: (_, _) {},
      onReplyMenu: (_, _, _) {},
      embryoOf: (who) =>
          who.userId == 'wartal' ? AvatarConstants.embryoAsset(1) : null,
    );
    final rows = talk.thread!.entries;
    expect(rows.first.avatarAsset, AvatarConstants.embryoAsset(1));
    expect(rows.last.avatarAsset, isNull);
  });

  test('step past the last sprite uses the last one', () {
    expect(
      AvatarConstants.embryoAsset(99),
      AvatarConstants.embryoAsset(AvatarConstants.maxEmbryoStageAssetIndex),
    );
  });

  test('a map bubble from someone not hatched shows their embryo', () async {
    final now = DateTime.now();
    final c = ProviderContainer(
      overrides: [
        friendsRepositoryProvider.overrideWithValue(friends),
        postsGridProvider.overrideWith(
          () => _Grid([
            PostCell(
              cellId: 'c1',
              lat: 28.6,
              lng: 77.2,
              count: 1,
              posts: [
                Post(
                  id: 'p1',
                  author: tarantu,
                  text: 'sunset',
                  createdAt: now,
                  expiresAt: now.add(const Duration(hours: 5)),
                ),
              ],
            ),
          ]),
        ),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(postMapBubblesProvider, (_, _) {});
    addTearDown(sub.close);
    expect(c.read(postMapBubblesProvider).single.embryoAsset, isNull);
    await Future<void>.delayed(Duration.zero);
    final bubble = c.read(postMapBubblesProvider).single;
    expect(bubble.embryoAsset, AvatarConstants.embryoAsset(3));
    // A new face draws a new picture.
    expect(bubble.drawKey, contains(AvatarConstants.embryoAsset(3)));
  });

  test('the server sends the step: embryo at once, no lookup', () {
    final author = PostAuthor.fromJson(const {
      'user_id': 'wartal',
      'name': 'wartal',
      'genesis_onboarding_step': 2,
      'is_genesis_completed': false,
    });
    expect(author.embryoAsset, AvatarConstants.embryoAsset(2));
    expect(portraits().embryoFor(author), AvatarConstants.embryoAsset(2));
    final hatched = PostAuthor.fromJson(const {
      'user_id': 'h',
      'name': 'h',
      'genesis_onboarding_step': 7,
      'is_genesis_completed': true,
    });
    expect(portraits().embryoFor(hatched), isNull);
    expect(friends.calls, 0);
  });
}
