import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';

void main() {
  setUp(ForegroundUserAlertBanner.resetForTest);
  _surfaceTests();
  _relatesTests();

  group('shouldSuppressForegroundAlertBanner', () {
    test('suppresses mid-flow progress and genesis interact', () {
      expect(
        shouldSuppressForegroundAlertBanner(GameFcmTypes.pvcRoundResult),
        isTrue,
      );
      expect(
        shouldSuppressForegroundAlertBanner(GameFcmTypes.pvpActionComplete),
        isTrue,
      );
      expect(
        shouldSuppressForegroundAlertBanner(GenesisFcmTypes.stepComplete),
        isTrue,
      );
      expect(
        shouldSuppressForegroundAlertBanner(InboxFcmTypes.friendRequest),
        isFalse,
      );
    });
  });

  group('shouldShowUserFacingAlertBanner', () {
    test('allows invites, social, and your-turn', () {
      expect(shouldShowUserFacingAlertBanner(GameFcmTypes.pveStart), isTrue);
      expect(
        shouldShowUserFacingAlertBanner(GameFcmTypes.nonCombatInvite),
        isTrue,
      );
      expect(
        shouldShowUserFacingAlertBanner(InboxFcmTypes.friendRequest),
        isTrue,
      );
      expect(shouldShowUserFacingAlertBanner('challenge_turn'), isTrue);
      expect(shouldShowUserFacingAlertBanner('challenge_created'), isTrue);
    });

    test('blocks mid-match progress and genesis interact', () {
      expect(
        shouldShowUserFacingAlertBanner(GameFcmTypes.pvcRoundResult),
        isFalse,
      );
      expect(
        shouldShowUserFacingAlertBanner(GameFcmTypes.pvpActionComplete),
        isFalse,
      );
      expect(
        shouldShowUserFacingAlertBanner(GenesisFcmTypes.stepComplete),
        isFalse,
      );
    });

    test('retired types never toast', () {
      expect(
        shouldShowUserFacingAlertBanner(
          FriendActivityFcmTypes.leaderboardRankChange,
        ),
        isFalse,
      );
      expect(shouldShowUserFacingAlertBanner(StoryFcmTypes.type), isFalse);
      // Also covers the foreground FCM toast and the background local show.
      expect(
        shouldSuppressForegroundAlertBanner(
          FriendActivityFcmTypes.leaderboardRankChange,
        ),
        isTrue,
      );
      expect(shouldSuppressForegroundAlertBanner(StoryFcmTypes.type), isTrue);
    });
  });

  group('ForegroundUserAlertBanner.claim', () {
    test('claims once per key so WS+FCM do not double banner', () {
      const key = 'friend_request|12||||';
      expect(ForegroundUserAlertBanner.claim(key), isTrue);
      expect(ForegroundUserAlertBanner.claim(key), isFalse);
    });
  });
}

void _surfaceTests() {
  group('userAlertSurfaceFor', () {
    test('app in front → in-app toast, never an OS banner', () {
      expect(
        userAlertSurfaceFor(
          lifecycle: AppLifecycleState.resumed,
          relatedOverlayUp: false,
        ),
        UserAlertSurface.toast,
      );
      expect(
        userAlertSurfaceFor(lifecycle: null, relatedOverlayUp: false),
        UserAlertSurface.toast,
      );
    });

    test('the event’s own overlay on screen → nothing', () {
      expect(
        userAlertSurfaceFor(
          lifecycle: AppLifecycleState.resumed,
          relatedOverlayUp: true,
        ),
        UserAlertSurface.none,
      );
    });

    test('not in front → OS notification as before', () {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
      ]) {
        expect(
          userAlertSurfaceFor(lifecycle: state, relatedOverlayUp: true),
          UserAlertSurface.osNotification,
        );
      }
    });
  });

  group('userAlertToastText', () {
    test('title leads unless it is the app name', () {
      expect(
        userAlertToastText(title: 'Sudden Death', body: 'One more question.'),
        'Sudden Death: One more question.',
      );
      expect(
        userAlertToastText(title: 'Noa', body: 'Sam sent a request'),
        'Sam sent a request',
      );
      expect(userAlertToastText(title: 'Noa', body: ''), 'Noa');
    });
  });
}

void _relatesTests() {
  group('alertRelatesToOverlay', () {
    test('an NPC talk hides only pushes about itself', () {
      const connection = OverlayAlertContext(
        kind: ActiveOverlayKind.npcTalk,
        npcTalkId: 'conn1',
      );
      expect(
        alertRelatesToOverlay(
          overlay: connection,
          type: 'story_connection_message',
          flat: {'connection_id': 'conn1'},
        ),
        isTrue,
      );
      expect(
        alertRelatesToOverlay(
          overlay: connection,
          type: 'story_connection_message',
          flat: {'connection_id': 'conn2'},
        ),
        isFalse,
      );
      const shadow = OverlayAlertContext(
        kind: ActiveOverlayKind.npcTalk,
        npcTalkId: 'shadow:sh1',
      );
      expect(
        alertRelatesToOverlay(
          overlay: shadow,
          type: 'shadow_npc',
          flat: {'shadow_id': 'sh1'},
        ),
        isTrue,
      );
      expect(
        alertRelatesToOverlay(
          overlay: shadow,
          type: 'challenge_created',
          flat: {'challenge_id': 'x9'},
        ),
        isFalse,
      );
    });

    const match = OverlayAlertContext(
      kind: ActiveOverlayKind.encounter,
      challengeId: 'c1',
      sessionIds: {'s1'},
      profileSlug: 'fox',
    );

    test('own match hides its pushes, another player’s still toasts', () {
      expect(
        alertRelatesToOverlay(
          overlay: match,
          type: 'challenge_turn',
          flat: {'challenge_id': 'c1'},
        ),
        isTrue,
      );
      expect(
        alertRelatesToOverlay(
          overlay: match,
          type: 'challenge_created',
          flat: {'challenge_id': 'c2'},
        ),
        isFalse,
      );
    });

    test('non-combat invite from another NPC mid-match still toasts', () {
      expect(
        alertRelatesToOverlay(
          overlay: match,
          type: GameFcmTypes.nonCombatInvite,
          flat: {'session_id': 's9', 'profile_slug': 'owl'},
        ),
        isFalse,
      );
      expect(
        alertRelatesToOverlay(
          overlay: match,
          type: GameFcmTypes.nonCombatInvite,
          flat: {'session_id': 's1'},
        ),
        isTrue,
      );
    });

    test('genesis overlay hides only genesis pushes', () {
      const genesis = OverlayAlertContext(kind: ActiveOverlayKind.genesis);
      expect(
        alertRelatesToOverlay(
          overlay: genesis,
          type: GenesisFcmTypes.hatchCompleted,
          flat: {'category': 'genesis'},
        ),
        isTrue,
      );
      expect(
        alertRelatesToOverlay(
          overlay: genesis,
          type: InboxFcmTypes.friendRequest,
          flat: {'request_id': 'r1'},
        ),
        isFalse,
      );
    });

    test('no overlay never hides', () {
      expect(
        alertRelatesToOverlay(
          overlay: OverlayAlertContext.none,
          type: 'challenge_turn',
          flat: {'challenge_id': 'c1'},
        ),
        isFalse,
      );
    });
  });
}
