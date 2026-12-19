import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/services/messaging/game_app_message.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/services/realtime/realtime_connection_state.dart';

class _OfflineRealtime extends RealtimeConnectionService {
  @override
  RealtimeConnectionState build() => const RealtimeConnectionState();
}

class _GameOffState extends AppStateManager {
  @override
  AppState build() => const AppState(
    authStatus: AppAuthStatus.authenticated,
    userId: 'user-a',
    gameMode: false,
  );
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

AppMessage _message(String type, {String? category, String? subtype}) {
  return AppMessageParser.parseFromWebSocket(
    _ws(type, category: category, data: {'id': 'x-$type', 'subtype': ?subtype}),
  )!;
}

void main() {
  group('isGameAppMessage', () {
    test('game types are game messages', () {
      final game = [
        _message(GameFcmTypes.nonCombatInvite, category: 'game'),
        _message(GameFcmTypes.pveStart, category: 'game'),
        _message(GameFcmTypes.pvpBattleOver, category: 'game'),
        _message(GameFcmTypes.challengeRoundResolved, category: 'game'),
        _message(GameFcmTypes.encounterOutOfRange, category: 'game'),
        _message(GameFcmTypes.npcEncounterClosed, category: 'game'),
        _message(ShadowNpcFcmTypes.shadowNpc, category: 'game'),
        _message(AdviceFcmTypes.summary, category: 'game'),
        _message(WorldChapterFcmTypes.chapter),
        _message(MonthRecapFcmTypes.recap, category: 'game'),
        _message(CircleFcmTypes.invite, category: 'circle'),
        _message(StoryConnectionFcmTypes.connection, category: 'connection'),
        _message(StoryConnectionFcmTypes.nearby),
        _message(PlayerNpcFcmTypes.playerNpcCreatedForYou),
        _message(
          FriendActivityFcmTypes.levelUp,
          category: FriendActivityFcmTypes.category,
        ),
        _message(EvolutionFcmTypes.questionsReady),
        _message(GrowthFcmTypes.growthPoints),
        _message(GrowthFcmTypes.growthPointsAwarded),
        _message('challenge_created', category: 'challenge'),
        _message(
          HaloActivityTypes.activitySignal,
          category: HaloActivityTypes.categoryHalo,
          subtype: HaloActivityTypes.subtypeGrowthDaily,
        ),
      ];
      for (final message in game) {
        expect(isGameAppMessage(message), isTrue, reason: message.type);
      }
    });

    test('genesis, friends, posts, map and other types are not', () {
      final other = [
        _message(GenesisFcmTypes.hatchCompleted, category: 'genesis'),
        _message(GenesisFcmTypes.stepComplete, category: 'genesis'),
        _message(InboxFcmTypes.friendRequest),
        _message(UserWaveFcmTypes.wave),
        _message(PostsFcmTypes.dm, category: PostsFcmTypes.category),
        _message(RealtimeAppMessageTypes.globalMapUsers, category: 'game'),
        _message(RealtimeAppMessageTypes.mapUsersChanged),
        // The local map snapshot carries friends too.
        _message(
          RealtimeAppMessageTypes.npcDataAndNearbyUsersData,
          category: 'game',
        ),
        _message(RealtimeAppMessageTypes.quotaUpdated),
      ];
      for (final message in other) {
        expect(isGameAppMessage(message), isFalse, reason: message.type);
      }
    });
  });

  test('game features off: the router drops game messages before the inbox '
      'mirror', () async {
    final container = ProviderContainer(
      overrides: [
        realtimeConnectionServiceProvider.overrideWith(_OfflineRealtime.new),
        appStateManagerProvider.overrideWith(_GameOffState.new),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appMessageRouterProvider);

    expect(
      await router.route(
        _message(GameFcmTypes.nonCombatInvite, category: 'game'),
      ),
      isTrue,
    );
    expect(
      await router.route(
        _message(ShadowNpcFcmTypes.shadowNpc, category: 'game'),
      ),
      isTrue,
    );
    // Never built: nothing reached the inbox mirror.
    expect(container.read(notificationsListProvider.exists), isFalse);
  });
}
