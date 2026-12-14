import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

class _FakeRepo implements PostsRepository {
  @override
  Future<({Post post, CursorPage<PostReply> replies})> thread(
    String postId, {
    String? cursor,
  }) async {
    return (
      post: _post(postId),
      replies: const CursorPage<PostReply>(items: []),
    );
  }

  @override
  Future<PostsMe> me() async =>
      const PostsMe(hasHalo: true, termsAccepted: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No full-size avatars in tests: the portrait keeps the post's picture.
class _NoFriends implements FriendsRepository {
  @override
  Future<FriendSearchUser> fetchDiscoverUser(String userId) =>
      Future.error(StateError('offline'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Post _post(String id) => Post(
  id: id,
  author: PostAuthor(userId: 'a$id', name: 'A$id'),
  text: 'post $id',
  expiresAt: DateTime.now().add(const Duration(hours: 10)),
  canReply: true,
);

void main() {
  test(
    'opening post B over post A keeps B open; closing the talk ends it',
    () async {
      final container = ProviderContainer(
        overrides: [
          postsRepositoryProvider.overrideWithValue(_FakeRepo()),
          friendsRepositoryProvider.overrideWithValue(_NoFriends()),
          activeOverlayKindProvider.overrideWithValue(ActiveOverlayKind.none),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(postsTalkControllerProvider.notifier);

      controller.openPost(_post('A'));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(postThreadProvider)?.postId, 'A');
      expect(container.read(npcTalkProvider).talk?.id, 'posts:thread:A');

      controller.openPost(_post('B'));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(postThreadProvider)?.postId, 'B');
      expect(container.read(npcTalkProvider).talk?.id, 'posts:thread:B');
      expect(container.read(npcTalkProvider).talk?.message, 'post B');

      container.read(npcTalkProvider.notifier).dismiss();
      expect(container.read(postThreadProvider), isNull);
    },
  );

  test('a name in a post opens their card over it; the post stays', () async {
    final container = ProviderContainer(
      overrides: [
        postsRepositoryProvider.overrideWithValue(_FakeRepo()),
        friendsRepositoryProvider.overrideWithValue(_NoFriends()),
        activeOverlayKindProvider.overrideWithValue(ActiveOverlayKind.none),
        userIdProvider.overrideWithValue('me'),
      ],
    );
    addTearDown(container.dispose);
    container.read(postsTalkControllerProvider.notifier).openPost(_post('A'));
    await Future<void>.delayed(Duration.zero);

    final talk = container.read(npcTalkProvider).talk!;
    talk.thread!.onSpeakerTap!();

    final card = container.read(mapMarkerUiProvider).openProfile;
    expect(card?.userId, 'aA');
    // A stranger: no Challenge on their card.
    expect(card?.relationship, FriendRequestStatus.none);
    expect(container.read(npcTalkProvider).talk?.id, 'posts:thread:A');
  });
}
