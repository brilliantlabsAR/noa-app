import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/game/providers/play_hub_pending_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_chats_tab.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/models/friend_search_user.dart';

/// Chats as the server would send them; reload keeps them.
class _Chats extends DmThreadsNotifier {
  _Chats(this.threads);

  final List<DmThread> threads;

  @override
  Future<List<DmThread>> build() async => threads;

  @override
  Future<void> reload() async {}
}

/// Nobody's profile loads (no embryo lookups in these tests).
class _NoFriends implements FriendsRepository {
  @override
  Future<FriendSearchUser> fetchDiscoverUser(String userId) =>
      Future.error(StateError('offline'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DmThread _chat(String name, {int unread = 0, String text = 'hey there'}) =>
    DmThread(
      threadId: 't-$name',
      with_: PostAuthor(userId: 'u-$name', name: name),
      unreadCount: unread,
      canDm: true,
      lastMessage: DirectMessage(
        id: 'm-$name',
        threadId: 't-$name',
        fromUserId: 'u-$name',
        fromName: name,
        text: text,
      ),
    );

void main() {
  group('dots', () {
    ProviderContainer container({
      required int unread,
      bool friends = false,
      bool connections = false,
    }) {
      final c = ProviderContainer(
        overrides: [
          dmUnreadTotalProvider.overrideWithValue(unread),
          playHubFriendsPendingProvider.overrideWithValue(friends),
          playHubConnectionsPendingProvider.overrideWithValue(connections),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('an unread message lights Chats and People', () {
      final c = container(unread: 2);
      expect(c.read(playHubChatsPendingProvider), isTrue);
      expect(c.read(playHubPendingProvider), isTrue);
    });

    test('nothing new: no dots', () {
      final c = container(unread: 0);
      expect(c.read(playHubChatsPendingProvider), isFalse);
      expect(c.read(playHubPendingProvider), isFalse);
    });

    test('the circle counts under Connections', () {
      final c = ProviderContainer(
        overrides: [playHubCirclePendingProvider.overrideWithValue(true)],
      );
      addTearDown(c.dispose);
      // Advice and connections still loading count as nothing.
      expect(c.read(playHubConnectionsPendingProvider), isTrue);
    });
  });

  group('Chats tab', () {
    Future<void> pump(
      WidgetTester tester,
      List<DmThread> threads, {
      Size size = const Size(400, 700),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dmThreadsProvider.overrideWith(() => _Chats(threads)),
            friendsRepositoryProvider.overrideWithValue(_NoFriends()),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: PlayHubChatsTab(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Latest posts, New post, then each chat with its count', (
      tester,
    ) async {
      await pump(tester, [
        _chat('Wartal', unread: 3, text: 'I can bring snacks'),
        _chat('Tarantu'),
      ]);
      expect(find.text('📰 Latest posts'), findsOneWidget);
      expect(find.text('✍️ New post'), findsOneWidget);
      expect(find.text('Wartal'), findsOneWidget);
      expect(find.text('I can bring snacks'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Tarantu'), findsOneWidget);
    });

    testWidgets('no chats: says how to start one', (tester) async {
      await pump(tester, const []);
      expect(find.textContaining('No chats yet'), findsOneWidget);
      // Posting is still one tap away.
      expect(find.text('✍️ New post'), findsOneWidget);
    });

    testWidgets('fits a small phone at 200% text', (tester) async {
      await pump(
        tester,
        [_chat('A very long friend name indeed', unread: 120)],
        size: const Size(320, 640),
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('99+'), findsOneWidget);
    });
  });
}
