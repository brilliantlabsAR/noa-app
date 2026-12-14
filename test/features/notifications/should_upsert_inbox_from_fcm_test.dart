import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

void main() {
  group('isPveSessionProgressInboxType', () {
    test('flags in-session PvE signals', () {
      expect(
        isPveSessionProgressInboxType(GameFcmTypes.pvcEncounterStarted),
        isTrue,
      );
      expect(
        isPveSessionProgressInboxType(GameFcmTypes.pvcRoundResult),
        isTrue,
      );
      expect(isPveSessionProgressInboxType(GameFcmTypes.pvcBattleOver), isTrue);
      expect(
        isPveSessionProgressInboxType(
          GameFcmTypes.nonCombatPveEncounterStarted,
        ),
        isTrue,
      );
      expect(
        isPveSessionProgressInboxType(GameFcmTypes.nonCombatPveRoundResult),
        isTrue,
      );
    });

    test('does not flag invites', () {
      expect(isPveSessionProgressInboxType(GameFcmTypes.pveStart), isFalse);
      expect(
        isPveSessionProgressInboxType(GameFcmTypes.nonCombatInvite),
        isFalse,
      );
      expect(
        isPveSessionProgressInboxType(GameFcmTypes.pvcChallengeReceived),
        isFalse,
      );
    });
  });

  group('shouldUpsertInboxFromFcm', () {
    test('skips PvE session progress even when non-silent', () {
      expect(
        shouldUpsertInboxFromFcm({
          'type': GameFcmTypes.pvcRoundResult,
          'category': 'game',
          'title': 'Your Turn',
          'in_app_notification_id': '99',
        }),
        isFalse,
      );
      expect(
        shouldUpsertInboxFromFcm({
          'type': GameFcmTypes.pvcBattleOver,
          'category': 'game',
          'title': 'You Win',
          'in_app_notification_id': '100',
        }),
        isFalse,
      );
    });

    test('mirrors growth_points daily inbox notifications', () {
      expect(
        shouldUpsertInboxFromFcm({
          'type': GrowthFcmTypes.growthPoints,
          'category': GrowthFcmTypes.growthPointsDaily,
          'title': 'Daily growth earned',
          'body': 'You earned 12 growth points today.',
          'in_app_notification_id': '501',
        }),
        isTrue,
      );
    });

    test('skips silent Halo activity_signal', () {
      expect(
        shouldUpsertInboxFromFcm({
          'type': HaloActivityTypes.activitySignal,
          'category': HaloActivityTypes.categoryHalo,
          'silent': true,
          'subtype': HaloActivityTypes.subtypeGrowthDaily,
          'total_points': 100,
        }),
        isFalse,
      );
    });
    test('still mirrors PvE invites', () {
      expect(
        shouldUpsertInboxFromFcm({
          'type': GameFcmTypes.pveStart,
          'category': 'game',
          'title': 'Challenge',
          'in_app_notification_id': '42',
          'profile_slug': 'milton',
        }),
        isTrue,
      );
    });
  });
}
