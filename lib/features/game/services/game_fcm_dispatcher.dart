import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/non_combat_pve_session_service.dart';
import 'package:noa/features/game/services/pvp_flow_router.dart';
import 'package:noa/features/notifications/services/fcm_debug_logger.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';
import 'package:noa/services/game/pve_session_fields.dart';

/// FCM types that complete a pending [GameAsyncCoordinator.waitFor] — router must
/// not duplicate bootstrap when [deliverFromFcm] already consumed the message.
const _nonCombatWaitHandledTypes = {
  GameFcmTypes.nonCombatPveEncounterStarted,
  GameFcmTypes.nonCombatPveRoundResult,
};

const _pvpWaitHandledTypes = {
  GameFcmTypes.pvpChallengeAccepted,
  GameFcmTypes.pvpChallengeDecline,
  GameFcmTypes.pvpActionComplete,
  GameFcmTypes.pvpBattleOver,
  GameFcmTypes.challengeRoundResolved,
  GameFcmTypes.challengeTurnConflict,
  GameFcmTypes.challengeCancelled,
  GameFcmTypes.challengeExpired,
};

/// Routes foreground game FCM: [deliverFromFcm] once, then optional bootstrap.
class GameFcmDispatcher {
  GameFcmDispatcher(this._ref);

  final Ref _ref;

  void handle(Map<String, dynamic> raw) {
    if (!isGameCategoryFcm(raw)) {
      return;
    }

    final type = gameFcmType(raw);
    if (type == null) {
      FcmDebugLogger.logWarning(
        'Game category message missing type: keys=${raw.keys}',
      );
      return;
    }

    // User-facing invites stay inbox-only (tap → EncounterNotificationHandler).
    // Do not auto-open Y/N / non-combat — identical to pre-WebSocket FCM invites.
    if (isPveStartInviteType(type) || isNonCombatInviteType(type)) {
      return;
    }

    // A refused NPC create (old create route, used only by older builds) is
    // not about a running encounter: it must not answer an encounter wait or
    // close one. This build has no create form, so it is only logged.
    if (type == GameFcmTypes.error && _isNpcCreateFailure(raw)) {
      _showNpcCreateFailure(raw);
      return;
    }

    final routing = GameFcmRouting.fromRaw(raw);
    final consumedByWaiter = _ref
        .read(gameAsyncCoordinatorProvider.notifier)
        .deliverFromFcm(raw);

    final payload = gameInboxPayloadFromFcm(raw);

    // Reply to an NPC invite decline (the decline route keeps its PvC name).
    // Classic PvC itself is removed: its other pushes are never acted on.
    if (type == GameFcmTypes.pvcChallengeDeclined) {
      final declineText = PvcInboxPayloadFields.fromMap(payload).declineText;
      if (!consumedByWaiter && declineText != null && declineText.isNotEmpty) {
        _ref
            .read(encounterControllerProvider.notifier)
            .showPvcDeclineFromPayload(declineText: declineText);
      }
      return;
    }

    if (_pvpWaitHandledTypes.contains(type)) {
      if (!consumedByWaiter && type == GameFcmTypes.challengeTurnConflict) {
        _ref.read(gameAsyncCoordinatorProvider.notifier).discardOrphaned(type);
      }
      if (!consumedByWaiter) {
        // A `payload` envelope runs inbox type inference, which rewrites
        // round_resolved to challenge_turn / challenge_accepted — keep the
        // live type so the router still matches it.
        payload['type'] = type;
        unawaited(
          _ref.read(pvpFlowRouterProvider).bootstrapFromPayload(payload),
        );
      }
      return;
    }

    if (type == GameFcmTypes.challengeAccepted) {
      if (!consumedByWaiter) {
        unawaited(
          _ref.read(pvpFlowRouterProvider).joinChallengerFromAccepted(payload),
        );
      }
      return;
    }

    if (_nonCombatWaitHandledTypes.contains(type)) {
      if (!consumedByWaiter) {
        if (type == GameFcmTypes.nonCombatPveEncounterStarted) {
          unawaited(_handleNonCombatEncounterStarted(raw));
        } else if (type == GameFcmTypes.nonCombatPveRoundResult) {
          unawaited(_handleNonCombatRoundResult(raw));
        }
        // Handled here: the buffered copy must not answer the next start
        // (an orphan lives 60 s and the start wait has no session id).
        _ref.read(gameAsyncCoordinatorProvider.notifier).discardOrphaned(type);
      }
      return;
    }

    switch (type) {
      case GameFcmTypes.error:
        // Pending waitFor already completes with this event — avoid double exit.
        if (!consumedByWaiter) {
          FcmDebugLogger.logWarning('Game FCM error event (no pending wait)');
          _ref
              .read(encounterControllerProvider.notifier)
              .handleGameFcmError(
                GameFcmEvent(
                  type: type,
                  routing: routing,
                  flat: flattenGameFcmData(raw),
                ),
              );
        }
      case GameFcmTypes.encounterConflict:
        // The start wait already gave up (timeout) — still tell the player
        // why, instead of the refusal vanishing.
        if (!consumedByWaiter) {
          final flat = flattenGameFcmData(raw);
          // Only start refusals belong under the NPC's name; a late answer
          // refusal (its waiter timed out) is just logged.
          if (pveString(flat, 'code') == 'not_your_encounter') {
            FcmDebugLogger.logWarning(
              'encounter_conflict not_your_encounter after answer wait',
            );
          } else {
            unawaited(_reopenOrShowRefusal(flat));
          }
          _ref
              .read(gameAsyncCoordinatorProvider.notifier)
              .discardOrphaned(type);
        }
      case GameFcmTypes.encounterOutOfRange:
      case GameFcmTypes.encounterAlreadyEnded:
        _handleEncounterOutOfRange(raw, routing);
      case GameFcmTypes.npcEncounterClosed:
        _handleNpcEncounterClosed(raw);
      default:
        break;
    }
  }

  /// A late `encounter_active` refusal still reopens the session it names;
  /// any other refusal goes under the NPC's name.
  Future<void> _reopenOrShowRefusal(Map<String, dynamic> flat) async {
    final service = _ref.read(nonCombatPveSessionServiceProvider);
    if (await service.reopenActiveFromRefusal(flat)) {
      return;
    }
    service.showStartRefused(flat);
  }

  void _handleEncounterOutOfRange(
    Map<String, dynamic> raw,
    GameFcmRouting routing,
  ) {
    final flat = flattenGameFcmData(raw);
    final sessionId = routing.sessionId?.trim();
    final fromData = flat['message']?.toString().trim();
    final body = raw['body']?.toString().trim();
    final message = (fromData != null && fromData.isNotEmpty)
        ? fromData
        : (body != null && body.isNotEmpty)
        ? body
        : "You went out of the NPC's proximity.";

    final encounter = _ref.read(encounterControllerProvider);
    final live =
        encounter.status == EncounterStatus.combat ||
        encounter.status == EncounterStatus.introPrompt ||
        encounter.isPendingLoad;
    if (!live) {
      FcmDebugLogger.logWarning(
        'encounter_out_of_range ignored — no live encounter '
        '(status=${encounter.status})',
      );
      return;
    }

    final activeId = encounter.encounterId?.trim();
    if (sessionId != null &&
        sessionId.isNotEmpty &&
        activeId != null &&
        activeId.isNotEmpty &&
        sessionId != activeId) {
      FcmDebugLogger.logWarning(
        'encounter_out_of_range ignored — session mismatch '
        '(event=$sessionId active=$activeId)',
      );
      return;
    }

    _ref
        .read(encounterControllerProvider.notifier)
        .dismissEncounterOutOfRange(message);
  }

  static bool _isNpcCreateFailure(Map<String, dynamic> raw) {
    final flat = flattenGameFcmData(raw);
    final requestType =
        (flat['requestType'] ?? flat['request_type'])?.toString() ?? '';
    final title = (raw['title'] ?? flat['title'])?.toString() ?? '';
    // Only a create's own error: a bare `content_not_allowed` /
    // `moderation_unavailable` may be a shadow or advice refusal, which must
    // reach its waiting job.
    return requestType.contains('player_npc_create') ||
        title == 'NPC Create Failed';
  }

  void _showNpcCreateFailure(Map<String, dynamic> raw) {
    final flat = flattenGameFcmData(raw);
    final code = flat['code']?.toString() ?? '';
    FcmDebugLogger.logEvent(
      'npc_create_failed',
      'ignored (no create form) code=${code.isEmpty ? '-' : code}',
    );
  }

  /// The NPC was taken down: close the live encounter only when the event
  /// names it (session or character); anything else is someone else's.
  void _handleNpcEncounterClosed(Map<String, dynamic> raw) {
    final flat = flattenGameFcmData(raw);
    final sessionId = pveString(flat, 'session_id')?.trim() ?? '';
    final slug = pveString(flat, 'profile_slug')?.trim().toLowerCase() ?? '';
    final encounter = _ref.read(encounterControllerProvider);
    final live =
        encounter.status == EncounterStatus.combat ||
        encounter.status == EncounterStatus.introPrompt ||
        encounter.isPendingLoad;
    final activeId = encounter.encounterId?.trim() ?? '';
    final activeSlug = encounter.pveProfileSlug?.trim().toLowerCase() ?? '';
    final matches =
        (sessionId.isNotEmpty && sessionId == activeId) ||
        (slug.isNotEmpty && slug == activeSlug);
    FcmDebugLogger.logEvent(
      'npc_encounter_closed',
      'session=$sessionId slug=$slug live=$live matches=$matches',
    );
    if (!live || !matches) {
      return;
    }
    _ref
        .read(encounterControllerProvider.notifier)
        .dismissEncounterOutOfRange(InteractionConstants.npcUnavailableMessage);
  }

  Future<void> _handleNonCombatEncounterStarted(
    Map<String, dynamic> raw,
  ) async {
    final flat = flattenGameFcmData(raw);
    final sessionId = GameFcmRouting.fromRaw(raw).sessionId;
    if (sessionId == null || sessionId.isEmpty) {
      return;
    }

    final encounter = _ref.read(encounterControllerProvider);
    final controller = _ref.read(encounterControllerProvider.notifier);
    if (!encounter.isPendingLoad && encounter.status == EncounterStatus.idle) {
      controller.beginPendingEncounter();
    }

    controller.stageInboxFromFcmFlat(flat);

    final inboxRowId = effectiveInboxRowIdForGamePost(
      fcmFlat: flat,
      stagedRowId: encounter.pendingEncounterNotificationId,
    );

    final ok = await _ref
        .read(nonCombatPveSessionServiceProvider)
        .beginFromSession(
          sessionId: sessionId,
          pendingNotificationId: inboxRowId,
          openerFallback: pveString(flat, 'carryover_text'),
        );
    if (!ok) {
      controller.cancelPendingEncounter();
    }
  }

  Future<void> _handleNonCombatRoundResult(Map<String, dynamic> raw) async {
    final flat = flattenGameFcmData(raw);
    final sessionId = GameFcmRouting.fromRaw(raw).sessionId?.trim();
    if (sessionId == null || sessionId.isEmpty) {
      return;
    }

    final encounter = _ref.read(encounterControllerProvider);
    final controller = _ref.read(encounterControllerProvider.notifier);
    controller.stageInboxFromFcmFlat(flat);

    final activeId = encounter.encounterId?.trim();
    final liveNonCombat =
        encounter.isNonCombatPve &&
        encounter.status == EncounterStatus.combat &&
        activeId != null &&
        activeId == sessionId;

    if (liveNonCombat) {
      await controller.applyNonCombatRoundResultFromFlat(flat);
      return;
    }

    // Kill-state / FCM fallback tap: no live overlay — rejoin via GET.
    if (encounter.status == EncounterStatus.idle || encounter.isPendingLoad) {
      if (!encounter.isPendingLoad) {
        controller.beginPendingEncounter();
      }
      final inboxRowId = effectiveInboxRowIdForGamePost(
        fcmFlat: flat,
        stagedRowId: encounter.pendingEncounterNotificationId,
      );
      final ok = await _ref
          .read(nonCombatPveSessionServiceProvider)
          .beginFromSession(
            sessionId: sessionId,
            pendingNotificationId: inboxRowId,
            openerFallback: pveString(flat, 'carryover_text'),
          );
      if (!ok) {
        controller.cancelPendingEncounter();
      }
      return;
    }

    FcmDebugLogger.logWarning(
      'non_combat_pve_round_result ignored — no matching live session '
      '(event=$sessionId active=${activeId ?? '-'} '
      'status=${encounter.status})',
    );
  }
}

final gameFcmDispatcherProvider = Provider<GameFcmDispatcher>((ref) {
  return GameFcmDispatcher(ref);
});
