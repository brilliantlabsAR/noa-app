import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/services/realtime/realtime_connection_state.dart';

class _OfflineRealtime extends RealtimeConnectionService {
  @override
  RealtimeConnectionState build() => const RealtimeConnectionState();
}

Map<String, dynamic> _ws(
  String type, {
  String? category,
  Map<String, dynamic> data = const {},
}) {
  return {
    'type': type,
    'category': ?category,
    'title': 'Noa',
    'body': 'preview',
    'realtime': true,
    'persist': true,
    'silent': false,
    'data': {'type': type, 'category': ?category, ...data},
  };
}

void main() {
  group('isRetiredAppMessage', () {
    test('Story Mode and leaderboard rank changes are retired', () {
      final story = AppMessageParser.parseFromWebSocket(
        _ws(
          StoryFcmTypes.type,
          category: 'morning',
          data: {'adventure_id': 'a1'},
        ),
      )!;
      final storyPush = AppMessageParser.parseFromFcm({
        'type': StoryFcmTypes.type,
        'category': 'reminder',
        'adventure_id': 'a1',
      }, messageId: 'fcm-story')!;
      final rank = AppMessageParser.parseFromWebSocket(
        _ws(
          FriendActivityFcmTypes.leaderboardRankChange,
          category: FriendActivityFcmTypes.category,
          data: {'id': 'r1', 'board': 'friends'},
        ),
      )!;
      expect(isRetiredAppMessage(story), isTrue);
      expect(isRetiredAppMessage(storyPush), isTrue);
      expect(isRetiredAppMessage(rank), isTrue);
    });

    test('live types are not retired', () {
      for (final type in [
        StoryConnectionFcmTypes.connection,
        AdviceFcmTypes.summary,
        FriendActivityFcmTypes.levelUp,
        GameFcmTypes.nonCombatInvite,
      ]) {
        final message = AppMessageParser.parseFromWebSocket(
          _ws(type, data: {'id': 'x-$type'}),
        )!;
        expect(isRetiredAppMessage(message), isFalse, reason: type);
      }
    });
  });

  test('the router drops retired messages before the inbox mirror', () async {
    final container = ProviderContainer(
      overrides: [
        realtimeConnectionServiceProvider.overrideWith(_OfflineRealtime.new),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appMessageRouterProvider);

    expect(
      await router.route(
        AppMessageParser.parseFromWebSocket(
          _ws(
            StoryFcmTypes.type,
            category: 'morning',
            data: {'adventure_id': 'a1', 'chapter': 1},
          ),
        )!,
      ),
      isTrue,
    );
    expect(
      await router.route(
        AppMessageParser.parseFromWebSocket(
          _ws(
            FriendActivityFcmTypes.leaderboardRankChange,
            category: FriendActivityFcmTypes.category,
            data: {'id': 'r2', 'board': 'global'},
          ),
        )!,
      ),
      isTrue,
    );
    // Never built: nothing reached the inbox mirror.
    expect(container.read(notificationsListProvider.exists), isFalse);
  });
}
