import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_session_service.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

final _log = Logger('PvpRealtimeBridge');

/// Watches [notificationsListProvider] and auto-advances PvP combat when
/// challenge_turn / challenge_result items appear (REST load + FCM upsert).
///
/// When game-service publishes PvP events with `realtime: true`, prefer routing
/// through [AppMessageRouter] / [GameAsyncCoordinator] and retire this inbox
/// listener to avoid duplicate handling.
///
/// Initialize once in [NavigationShell.initState] via `ref.read(pvpRealtimeBridgeProvider)`.
final pvpRealtimeBridgeProvider = Provider<void>((ref) {
  // keepAlive so this provider is never auto-disposed while the shell is alive.
  ref.keepAlive();

  // Track which notification IDs we've already processed to avoid duplicates
  // (the list re-emits when FCM upserts or REST pages load). Cap like
  // GameAsyncCoordinator delivery dedupe so long sessions do not grow forever.
  final seenIds = <String>{};
  const maxSeenIds = 128;

  ref.listen<
    List<InboxNotification>
  >(notificationsListProvider.select((s) => s.items), fireImmediately: true, (
    _,
    notifications,
  ) {
    for (final notif in notifications) {
      // Skip already-processed notifications.
      if (!seenIds.add(notif.id)) {
        continue;
      }
      if (seenIds.length > maxSeenIds) {
        seenIds.remove(seenIds.first);
      }

      // challenge_accepted: foreground FCM or inbox tap only — not REST bootstrap
      // (avoids blank waiting overlay on cold start from stale inbox rows).

      // Handle challenge_turn (it's your move) and challenge_result (match over).
      final isTurn = notif.category == NotificationCategory.challengeTurn;
      final isResult = notif.category == NotificationCategory.challengeResult;
      if (!isTurn && !isResult) {
        continue;
      }

      // Parse payload — needed for both event types.
      final payloadStr = (notif.payload ?? '').trim();
      if (payloadStr.isEmpty) {
        continue;
      }

      final Map<String, dynamic> payload;
      try {
        final decoded = jsonDecode(payloadStr);
        payload = (decoded is Map) ? decoded.cast<String, dynamic>() : const {};
      } catch (_) {
        continue;
      }

      final routing = GameFcmRouting.fromRaw(payload);
      final notifChallengeId = routing.challengeId;
      if (notifChallengeId == null || notifChallengeId.isEmpty) {
        continue;
      }

      // ── challenge_result — match is over ───────────────────────────────
      if (isResult) {
        final encounter = ref.read(encounterControllerProvider);
        // Auto-show result only when already watching this challenge.
        if (encounter.pvpChallengeId != notifChallengeId ||
            encounter.status != EncounterStatus.combat ||
            encounter.combatStep != EncounterCombatStep.waitingForOpponent) {
          continue;
        }

        _log.info(
          'PvpRealtimeBridge: auto-showing result for challenge=$notifChallengeId (GET)',
        );

        ref
            .read(encounterControllerProvider.notifier)
            .stageInboxNotification(notif.id);

        final narrative = payload['narrative'] as String?;
        final carryover = payload['carryover_text'] as String?;
        final isVictory = pvpLocalOutcomeIsVictory(payload) == true;
        // A quiz draw is level, never "You Lose".
        final isDraw = pvpBool(payload, 'draw');
        unawaited(
          ref
              .read(encounterControllerProvider.notifier)
              .showPvpResult(
                challengeId: notifChallengeId,
                isVictory: isVictory && !isDraw,
                isDraw: isDraw,
                sessionId: routing.sessionId,
                narrative: narrative,
                carryoverText: carryover,
              ),
        );
        continue;
      }

      // ── challenge_turn — it's your move ────────────────────────────────
      // Only act when the player is actually on the waiting screen.
      final encounter = ref.read(encounterControllerProvider);

      if (encounter.combatStep != EncounterCombatStep.waitingForOpponent) {
        continue;
      }

      // Must match the challenge the player is currently watching.
      if (notifChallengeId != encounter.pvpChallengeId) {
        _log.fine(
          'PvpRealtimeBridge: ignoring challenge_turn for $notifChallengeId'
          ' (current: ${encounter.pvpChallengeId})',
        );
        continue;
      }

      final sessionId = routing.sessionId ?? encounter.encounterId ?? '';

      _log.info(
        'PvpRealtimeBridge: auto-resuming challenge=$notifChallengeId (GET)',
      );

      final stagedId = resolveStagedInboxNotificationId(
        payload,
        fallbackInboxRowId: notif.id,
      );
      if (stagedId != null) {
        ref
            .read(encounterControllerProvider.notifier)
            .stageInboxNotification(stagedId);
      }

      unawaited(
        ref
            .read(pvpSessionServiceProvider)
            .resumeChallengeFromSignal(
              challengeId: notifChallengeId,
              sessionId: sessionId.isNotEmpty ? sessionId : null,
              inboxPayload: payload,
            ),
      );
    }
  });
});
