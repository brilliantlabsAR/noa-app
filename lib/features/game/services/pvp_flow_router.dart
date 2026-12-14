import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_session_service.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/game_session_mapper.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

final _log = Logger('PvpFlowRouter');

/// Silent client FCM (`pvp_*`, `error`) and matching game-category inbox rows.
class PvpFlowRouter {
  PvpFlowRouter(this._ref);

  final Ref _ref;

  Future<bool> bootstrapFromPayload(Map<String, dynamic> payload) async {
    final fields = PvpInboxPayloadFields.fromMap(payload);
    final type = fields.type;
    if (type == null || type.isEmpty) {
      _log.warning('PvP bootstrap: missing type');
      return false;
    }

    switch (type) {
      case GameFcmTypes.pvpChallengeAccepted:
        final challengeId = fields.challengeId;
        if (challengeId == null || challengeId.isEmpty) {
          return false;
        }
        return _ref
            .read(pvpSessionServiceProvider)
            .acceptChallengeFromSignal(
              challengeId: challengeId,
              sessionId: fields.sessionId,
              inboxPayload: payload,
            );

      case GameFcmTypes.pvpChallengeDecline:
        final narrative = fields.declineNarrative;
        if (narrative == null || narrative.isEmpty) {
          return false;
        }
        final encounter = _ref.read(encounterControllerProvider);
        if (encounter.chatPhase == EncounterChatPhase.declined) {
          return true;
        }
        _ref
            .read(encounterControllerProvider.notifier)
            .showPvcDeclineFromPayload(declineText: narrative);
        return true;

      case GameFcmTypes.pvpActionComplete:
        final challengeId = fields.challengeId;
        if (challengeId == null || challengeId.isEmpty) {
          return false;
        }
        return _ref
            .read(pvpSessionServiceProvider)
            .resumeChallengeFromSignal(
              challengeId: challengeId,
              sessionId: fields.sessionId,
              inboxPayload: payload,
            );

      case GameFcmTypes.pvpBattleOver:
        final challengeId = fields.challengeId;
        if (challengeId == null || challengeId.isEmpty) {
          return false;
        }
        final encounter = _ref.read(encounterControllerProvider);
        if (encounter.status == EncounterStatus.combat) {
          return _ref
              .read(encounterControllerProvider.notifier)
              .refreshPvpCombatFromFlat(payload);
        }
        final result = pvpBattleOverFromFcm(payload);
        final isVictory = pvpCombatResultVictory(result) == true;
        // A quiz draw is level, never "You Lose".
        final isDraw = pvpBool(payload, 'draw');
        // Used only when this match is not the one on screen: the opponent's
        // real name and avatar, never "Opponent" and the embryo.
        final opponentName = pvpString(payload, 'opponent_name');
        final opponentAvatarUrl = await _ref
            .read(pvpSessionServiceProvider)
            .resultOpponentAvatar(payload);
        await _ref
            .read(encounterControllerProvider.notifier)
            .showPvpResult(
              challengeId: challengeId,
              isVictory: isVictory && !isDraw,
              isDraw: isDraw,
              sessionId: fields.sessionId,
              narrative: result['narrative'] as String?,
              carryoverText: result['carryoverText'] as String?,
              opponentName: opponentName,
              fallbackPayload: pvpEncounterPayloadFromResultInbox(
                payload,
                opponentName: opponentName,
                opponentAvatarUrl: opponentAvatarUrl,
              ),
            );
        return true;

      case GameFcmTypes.challengeRoundResolved:
        return _ref
            .read(encounterControllerProvider.notifier)
            .applyPvpRoundResolvedFromFlat(payload);

      case GameFcmTypes.challengeTurnConflict:
        // Normally consumed by the submit wait; a late one (after the wait
        // timed out) still has to hide the composer.
        return _ref
            .read(encounterControllerProvider.notifier)
            .applyPvpTurnConflictFromFlat(payload);

      case GameFcmTypes.challengeCancelled:
        return _ref
            .read(encounterControllerProvider.notifier)
            .applyPvpMatchClosedFromFlat(
              payload,
              fallbackMessage:
                  InteractionConstants.pvpChallengeCancelledMessage,
            );

      case GameFcmTypes.challengeExpired:
        return _ref
            .read(encounterControllerProvider.notifier)
            .applyPvpMatchClosedFromFlat(
              payload,
              fallbackMessage: InteractionConstants.pvpChallengeExpiredMessage,
            );

      case GameFcmTypes.error:
        _ref
            .read(encounterControllerProvider.notifier)
            .handleGameFcmError(
              GameFcmEvent(
                type: type,
                routing: GameFcmRouting.fromRaw(payload),
                flat: payload,
              ),
            );
        return true;

      default:
        return false;
    }
  }

  /// Challenger auto-enters waiting UI when defender accepts (foreground FCM).
  Future<bool> joinChallengerFromAccepted(Map<String, dynamic> payload) async {
    final fields = PvpInboxPayloadFields.fromMap(payload);
    final sessionId = fields.sessionId;
    final challengeId = fields.challengeId;
    if (sessionId == null ||
        sessionId.isEmpty ||
        challengeId == null ||
        challengeId.isEmpty) {
      _log.warning('challenge_accepted: missing session_id or challenge_id');
      return false;
    }

    final encounter = _ref.read(encounterControllerProvider);
    if (encounter.pvpChallengeId == challengeId &&
        encounter.status == EncounterStatus.combat &&
        encounter.combatStep == EncounterCombatStep.waitingForOpponent) {
      return true;
    }
    if (encounter.status != EncounterStatus.idle &&
        encounter.pvpChallengeId != null &&
        encounter.pvpChallengeId != challengeId) {
      _log.fine(
        'challenge_accepted: skip — active encounter '
        '${encounter.pvpChallengeId}',
      );
      return false;
    }

    // Foreground FCM only while the challenger is actively waiting for accept.
    // Stale inbox/FCM rows on cold start must not reopen the waiting overlay.
    if (encounter.status == EncounterStatus.idle) {
      final wizard = _ref.read(challengeWizardProvider);
      final awaitingAccept =
          wizard.isActive &&
          (wizard.step == ChallengeWizardStep.sending ||
              wizard.step == ChallengeWizardStep.sent);
      if (!awaitingAccept) {
        _log.fine(
          'challenge_accepted: skip auto-wait from idle (no active send flow)',
        );
        return false;
      }
    }

    final defenderId = fields.defenderId ?? pvpString(payload, 'defender_id');
    if (defenderId == null || defenderId.isEmpty) {
      _log.warning('challenge_accepted: missing defender_id');
      return false;
    }

    final defenderName = pvpString(payload, 'defender_name') ?? 'Opponent';
    final defenderAvatar =
        pvpString(payload, 'defender_avatar') ?? fields.opponentAvatarUrl;

    _log.info('challenge_accepted: joining challenger wait session=$sessionId');
    return _ref
        .read(pvpSessionServiceProvider)
        .joinAsChallenger(
          pvpSessionId: sessionId,
          opponentId: defenderId,
          opponentName: defenderName,
          challengeId: challengeId,
          defenderAvatarUrl: defenderAvatar,
          carryoverText: fields.carryoverText,
          challengeDescription: fields.challengeDescription,
        );
  }
}

final pvpFlowRouterProvider = Provider<PvpFlowRouter>((ref) {
  return PvpFlowRouter(ref);
});
