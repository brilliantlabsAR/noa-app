import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:riverpod/riverpod.dart';

void main() {
  group('GameAsyncCoordinator deliverFromFcm', () {
    late ProviderContainer container;
    late GameAsyncCoordinator coordinator;

    setUp(() {
      container = ProviderContainer();
      coordinator = container.read(gameAsyncCoordinatorProvider.notifier);
    });

    tearDown(() {
      container.dispose();
    });

    Map<String, dynamic> pvpActionPayload({
      required String sessionId,
      required int jobRequestId,
      required int inboxId,
      String phase = 'round_resolved',
    }) {
      return {
        'type': GameFcmTypes.pvpActionComplete,
        'category': 'game',
        'session_id': sessionId,
        'jobRequestId': '$jobRequestId',
        'in_app_notification_id': '$inboxId',
        'phase': phase,
        'narrative': 'Round narrative $jobRequestId',
        'carryover_text': 'Carryover $jobRequestId',
      };
    }

    test('duplicate delivery does not buffer a stale orphan', () async {
      const sessionId = 'session-a';
      final payload = pvpActionPayload(
        sessionId: sessionId,
        jobRequestId: 100,
        inboxId: 1,
      );

      final wait = coordinator.waitFor(
        expectedTypes: const {GameFcmTypes.pvpActionComplete},
        sessionId: sessionId,
        timeout: const Duration(seconds: 5),
      );

      expect(coordinator.deliverFromFcm(payload), isTrue);
      final event = await wait;
      expect(event.jobRequestId, 100);

      expect(coordinator.deliverFromFcm(payload), isFalse);

      final staleWait = coordinator.waitFor(
        expectedTypes: const {GameFcmTypes.pvpActionComplete},
        sessionId: sessionId,
        timeout: const Duration(milliseconds: 100),
      );

      await expectLater(staleWait, throwsA(isA<TimeoutException>()));
    });

    test('waitFor consumes the newest matching orphan first', () async {
      const sessionId = 'session-b';
      final older = pvpActionPayload(
        sessionId: sessionId,
        jobRequestId: 200,
        inboxId: 2,
        phase: 'round_resolved',
      );
      final newer = pvpActionPayload(
        sessionId: sessionId,
        jobRequestId: 201,
        inboxId: 3,
        phase: 'initiator_submitted',
      );

      expect(coordinator.deliverFromFcm(older), isFalse);
      expect(coordinator.deliverFromFcm(newer), isFalse);

      final wait = coordinator.waitFor(
        expectedTypes: const {GameFcmTypes.pvpActionComplete},
        sessionId: sessionId,
        timeout: const Duration(seconds: 1),
      );

      final event = await wait;
      expect(event.jobRequestId, 201);
      expect(event.flat['phase'], 'initiator_submitted');
    });

    test('genesis_step_complete completes genesis interact wait', () async {
      final payload = {
        'type': GenesisFcmTypes.stepComplete,
        'category': 'genesis',
        'onboarding_step': '0',
        'next_onboarding_step': '1',
        'system_response': 'Welcome to the Creature Creator.',
        'scenario': 'What are we working with?',
        'in_app_notification_id': '1710',
        'is_complete': 'false',
        'state': 'answering',
      };

      final wait = coordinator.waitFor(
        expectedTypes: GenesisFcmTypes.interactCompletionTypes,
        timeout: const Duration(seconds: 1),
      );

      expect(coordinator.deliverFromFcm(payload), isTrue);
      final event = await wait;
      expect(event.type, GenesisFcmTypes.stepComplete);
      expect(event.flat['scenario'], 'What are we working with?');
    });

    Map<String, dynamic> turnConflictPayload(String sessionId) {
      return {
        'type': GameFcmTypes.challengeTurnConflict,
        'category': 'game',
        'session_id': sessionId,
        'code': 'not_your_turn',
        'retryable': 'false',
        'awaiting_name': 'Rider',
      };
    }

    test(
      'challenge_turn_conflict completes a pending PvP submit wait',
      () async {
        const sessionId = 'session-c';
        final wait = coordinator.waitFor(
          expectedTypes: const {
            GameFcmTypes.pvpActionComplete,
            GameFcmTypes.pvpBattleOver,
            GameFcmTypes.challengeTurnConflict,
            GameFcmTypes.error,
          },
          sessionId: sessionId,
          timeout: const Duration(seconds: 1),
        );

        expect(
          coordinator.deliverFromFcm(turnConflictPayload(sessionId)),
          isTrue,
        );
        final event = await wait;
        expect(event.type, GameFcmTypes.challengeTurnConflict);
        expect(event.flat['awaiting_name'], 'Rider');
      },
    );

    test(
      'discarded late turn conflict does not complete the next wait',
      () async {
        const sessionId = 'session-d';
        expect(
          coordinator.deliverFromFcm(turnConflictPayload(sessionId)),
          isFalse,
        );
        coordinator.discardOrphaned(GameFcmTypes.challengeTurnConflict);

        final wait = coordinator.waitFor(
          expectedTypes: const {GameFcmTypes.challengeTurnConflict},
          sessionId: sessionId,
          timeout: const Duration(milliseconds: 50),
        );
        await expectLater(wait, throwsA(isA<TimeoutException>()));
      },
    );

    test('encounter_conflict (too_far) completes a non-combat start wait', () async {
      final wait = coordinator.waitFor(
        expectedTypes: const {
          GameFcmTypes.nonCombatPveEncounterStarted,
          GameFcmTypes.encounterConflict,
          GameFcmTypes.error,
        },
        timeout: const Duration(seconds: 5),
      );

      // Shape published by the game service kafka consumer (EncounterConflict).
      final delivered = coordinator.deliverFromFcm({
        'type': GameFcmTypes.encounterConflict,
        'category': 'game',
        'title': 'Too Far Away',
        'body': 'Atlas is too far away. Get closer to talk to them.',
        'silent': true,
        'persist': false,
        'data': {
          'jobRequestId': '501',
          'requestType': 'game',
          'status': 'failed',
          'type': GameFcmTypes.encounterConflict,
          'category': 'game',
          'code': 'too_far',
          'profile_slug': 'atlas',
          'npc_name': 'Atlas',
          'retryable': false,
        },
      });

      expect(delivered, isTrue);
      final event = await wait;
      expect(event.type, GameFcmTypes.encounterConflict);
      expect(event.flat['code'], 'too_far');
      expect(event.flat['npc_name'], 'Atlas');
      expect(
        event.flat['body'],
        'Atlas is too far away. Get closer to talk to them.',
      );
    });

    test('cancelPendingWait stops a timeout-wrapped wait', () async {
      final wait = coordinator.waitFor(
        expectedTypes: const {GameFcmTypes.nonCombatPveEncounterStarted},
        timeout: const Duration(milliseconds: 200),
      );

      coordinator.cancelPendingWait(wait);
      // Cancelled, not left to time out.
      await expectLater(wait, throwsA(isA<StateError>()));

      // The cancelled wait must not take a later event.
      final next = coordinator.waitFor(
        expectedTypes: const {GameFcmTypes.nonCombatPveEncounterStarted},
        timeout: const Duration(seconds: 5),
      );
      expect(
        coordinator.deliverFromFcm({
          'type': GameFcmTypes.nonCombatPveEncounterStarted,
          'category': 'game',
          'session_id': 'session-cancel',
          'jobRequestId': '900',
        }),
        isTrue,
      );
      expect((await next).sessionId, 'session-cancel');
    });
  });
}
