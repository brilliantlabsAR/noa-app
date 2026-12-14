import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/providers/pvp_session_service.dart';
import 'package:noa/features/game/services/pvp_challenge_entry.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Handles all PvP challenge variants using inbox/FCM payload (no challenge GET).
class PvpNotificationHandler implements NotificationHandler {
  final Ref _ref;
  final _log = Logger('PvpNotificationHandler');

  PvpNotificationHandler(this._ref);

  @override
  bool canHandle(NotificationVariant variant) {
    return variant is ChallengeVariant ||
        variant is ChallengeAcceptedVariant ||
        variant is ChallengeTurnVariant ||
        variant is ChallengeResultVariant ||
        variant is ChallengeDeclinedVariant;
  }

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    _log.info('Handling PvP notification: $notification');
    return switch (variant) {
      final ChallengeVariant v => _handleChallenge(notification, v),
      final ChallengeAcceptedVariant v => _handleAccepted(notification, v),
      final ChallengeTurnVariant v => _handleTurn(notification, v),
      final ChallengeResultVariant v => _handleResult(notification, v),
      final ChallengeDeclinedVariant v => _handleDeclined(notification, v),
      _ => false,
    };
  }

  Future<bool> _dismissInformational(InboxNotification n) async {
    localDismissInboxById(_ref, n.id);
    return true;
  }

  Future<bool> _handleDeclined(
    InboxNotification n,
    ChallengeDeclinedVariant v,
  ) async {
    final inboxFlat = _flattenInboxPayload(n);
    final challengeId = v.challengeId.trim().isNotEmpty
        ? v.challengeId.trim()
        : (pvpString(inboxFlat, 'challenge_id') ?? '').trim();
    final rawNarrative =
        v.declineNarrative ??
        pvpString(inboxFlat, 'decline_narrative') ??
        n.body;
    final line = (rawNarrative == null || rawNarrative.trim().isEmpty)
        ? 'Challenge declined.'
        : rawNarrative.trim();

    // Decline bubble is home-centric (same as win/loss / challenge open).
    _ref.read(goRouterProvider).go(RouteConstants.avatar);
    _ref
        .read(pageControllerNavigatorProvider.notifier)
        .animateToPage(HeaderBrandConstants.homePageIndex);
    _ref.read(notificationStackExpandedProvider.notifier).collapse();

    _stageInboxFromNotification(n, challengeId: challengeId);
    final defender = (v.defenderId ?? pvpString(inboxFlat, 'defender_id'))
        ?.trim();
    if (defender != null && defender.isNotEmpty) {
      _ref
          .read(encounterControllerProvider.notifier)
          .notePvpOpponentId(defender);
    }
    _ref
        .read(encounterControllerProvider.notifier)
        .showPvcDeclineFromPayload(declineText: line);
    return true;
  }

  void _beginPending() =>
      _ref.read(encounterControllerProvider.notifier).beginPendingEncounter();

  void _cancelPending() =>
      _ref.read(encounterControllerProvider.notifier).cancelPendingEncounter();

  void _stageInboxFromNotification(InboxNotification n, {String? challengeId}) {
    // Hide tapped row locally (incl. realtime `fcm_*` synth ids). Server read
    // state is owned by the backend session lifecycle.
    localDismissInboxById(_ref, n.id);
    final cid = challengeId?.trim() ?? '';
    if (cid.isNotEmpty) {
      localDismissInboxChallengeId(_ref, cid);
    }

    if (isSyntheticNotificationId(n.id)) {
      return;
    }
    final inboxRowId = effectiveInboxRowIdForGamePost(
      fcmFlat: _flattenInboxPayload(n),
      fallbackRowId: n.id,
    );
    if (inboxRowId == null) {
      return;
    }
    _ref
        .read(encounterControllerProvider.notifier)
        .stageInboxNotification(inboxRowId);
  }

  Map<String, dynamic> _flattenInboxPayload(InboxNotification n) {
    try {
      final decoded = jsonDecode(n.payload ?? '{}');
      if (decoded is Map<String, dynamic>) {
        return flattenInAppNotificationEnvelope(decoded);
      }
      if (decoded is Map) {
        return flattenInAppNotificationEnvelope(
          decoded.cast<String, dynamic>(),
        );
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<bool> _handleChallenge(InboxNotification n, ChallengeVariant v) async {
    if (v.challengeId.isEmpty) {
      _log.warning('challenge: missing challengeId');
      return false;
    }
    try {
      _beginPending();
      final challenger = v.challengerId.trim();
      if (challenger.isNotEmpty) {
        _ref
            .read(encounterControllerProvider.notifier)
            .notePvpOpponentId(challenger);
      }
      _stageInboxFromNotification(n, challengeId: v.challengeId);
      final shown = await _ref
          .read(pvpSessionServiceProvider)
          .beginChallengeFromInboxPayload(
            challengeId: v.challengeId,
            challengerId: v.challengerId,
            challengerName: v.challengerName,
            challengerAvatarUrl: v.challengerAvatar,
            challengeDescription: v.challengeDescription,
            carryoverText: v.challengeText,
          );
      return shown;
    } catch (e) {
      _log.warning('Failed to handle challenge: $e');
      _cancelPending();
      return false;
    }
  }

  Future<bool> _handleAccepted(
    InboxNotification n,
    ChallengeAcceptedVariant v,
  ) async {
    final sessionId = v.sessionId;
    if (sessionId.isEmpty) {
      await _dismissInformational(n);
      return false;
    }
    try {
      _beginPending();
      final inboxFlat = _flattenInboxPayload(n);
      // Waiting view: the opponent is the other side from the viewer, not
      // always the defender (a defender also waits between rounds).
      final opponent = pvpOpponentFromViewer(
        inboxFlat,
        viewerId: _ref.read(userIdProvider) ?? '',
      );
      final opponentId = opponent.id ?? v.defenderId?.trim() ?? '';
      if (opponentId.isNotEmpty) {
        _ref
            .read(encounterControllerProvider.notifier)
            .notePvpOpponentId(opponentId);
      }
      _stageInboxFromNotification(n, challengeId: v.challengeId);
      final started = await _ref
          .read(pvpSessionServiceProvider)
          .joinAsChallenger(
            pvpSessionId: sessionId,
            opponentId: opponentId,
            opponentName: opponent.name ?? v.defenderName ?? 'Opponent',
            challengeId: v.challengeId,
            defenderAvatarUrl: opponent.avatar ?? v.defenderAvatar,
            carryoverText: pvpString(inboxFlat, 'carryover_text'),
            challengeDescription:
                pvpString(inboxFlat, 'challenge_description') ??
                pvpString(inboxFlat, 'body'),
          );
      if (started) {
        return true;
      }
      _cancelPending();
      return false;
    } catch (e) {
      _log.warning('challenge_accepted handle failed: $e');
      _cancelPending();
      return false;
    }
  }

  Future<bool> _handleTurn(InboxNotification n, ChallengeTurnVariant v) async {
    if (v.challengeId.isEmpty) {
      _log.warning('challenge_turn: missing challengeId');
      return false;
    }
    try {
      // The row may be old (turn already played from the map nudge or another
      // push): the server state decides, never the stored payload.
      final fresh = await _freshTurnState(v.challengeId);
      if (fresh != null && fresh.relation.state != PvpRelationState.yourTurn) {
        _showTurnNoLongerOpen(fresh.relation);
        return true;
      }
      // Same challenge, newer round: open what the server says is current.
      final freshTurn =
          fresh != null && fresh.round != null && fresh.round != v.round
          ? fresh.turnRaw
          : null;

      _beginPending();
      _stageInboxFromNotification(n, challengeId: v.challengeId);
      final resolvedSessionId =
          (freshTurn != null ? pvpString(freshTurn, 'session_id') : null) ??
          v.sessionId ??
          '';
      if (resolvedSessionId.isEmpty) {
        _log.warning('challenge_turn: missing sessionId');
        _cancelPending();
        return false;
      }
      final inboxFlat = freshTurn ?? _flattenInboxPayload(n);
      final started = await _ref
          .read(pvpSessionServiceProvider)
          .resumeChallengeFromInboxPayload(
            challengeId: v.challengeId,
            sessionId: resolvedSessionId,
            inboxFlat: inboxFlat,
            narrative: freshTurn != null
                ? pvpString(freshTurn, 'narrative')
                : v.previousRoundNarrative,
            carryoverText: freshTurn != null
                ? pvpString(freshTurn, 'carryover_text')
                : v.carryoverText,
            challengerAvatar: v.challengerAvatar,
            defenderAvatar: v.defenderAvatar,
            responderName: freshTurn != null ? null : v.responderName,
            round: freshTurn != null ? fresh!.round : v.round,
          );
      if (started) {
        return true;
      }
      _cancelPending();
      return false;
    } catch (e) {
      _log.warning('Failed to handle challenge_turn: $e');
      _cancelPending();
      return false;
    }
  }

  /// `GET challenge` from the viewer's side. Null when the read fails — the
  /// caller then falls back to the stored payload.
  Future<({PvpRelation relation, int? round, Map<String, dynamic>? turnRaw})?>
  _freshTurnState(String challengeId) async {
    final readStartedAt = DateTime.now();
    try {
      final data = await _ref
          .read(gameRepositoryProvider)
          .getPvpChallenge(challengeId);
      final pvp = pvpJsonObject(data, 'pvp');
      if (pvp == null) {
        return null;
      }
      final relation = PvpRelation.fromPvpObject(pvp);
      if (relation == null) {
        return null;
      }
      applyPvpRelation(
        _ref.read(pvpRelationsProvider.notifier),
        relation,
        readStartedAt: readStartedAt,
      );
      final session = pvpJsonObject(data, 'session') ?? const {};
      return (
        relation: relation,
        round: pvpInt(session, 'round'),
        turnRaw: pvpLastChallengeRawFromState(
          effective: relation,
          data: data,
          challenge: pvpJsonObject(data, 'challenge') ?? const {},
          session: session,
        ),
      );
    } catch (e) {
      _log.warning('challenge_turn: fresh state read failed: $e');
      return null;
    }
  }

  void _showTurnNoLongerOpen(PvpRelation relation) {
    _log.info('challenge_turn: stale row — state=${relation.state.name}');
    if (relation.state == PvpRelationState.waiting) {
      final name = relation.awaitingName ?? '';
      LocalNotification.showInfo(
        relation.clock != null
            ? InteractionConstants.pvpClockAnsweringText(name)
            : InteractionConstants.pvpWaitingDisplayText(name),
      );
      return;
    }
    LocalNotification.showInfo(InteractionConstants.pvpMatchClosedMessage);
  }

  Future<bool> _handleResult(
    InboxNotification n,
    ChallengeResultVariant v,
  ) async {
    if (v.challengeId.isEmpty) {
      return false;
    }
    try {
      _stageInboxFromNotification(n, challengeId: v.challengeId);
      final inboxFlat = _flattenInboxPayload(n);
      final normalized = normalizePvpInboxPayload(inboxFlat);
      final opponentName =
          pvpOpponentNameFromResultBody(n.body) ??
          pvpString(normalized, 'opponent_name');
      final opponentAvatarUrl = await _ref
          .read(pvpSessionServiceProvider)
          .resultOpponentAvatar(inboxFlat);
      final isVictory =
          v.isVictory || pvpLocalOutcomeIsVictory(normalized) == true;
      final isDraw = pvpBool(normalized, 'draw');
      await _ref
          .read(encounterControllerProvider.notifier)
          .showPvpResult(
            challengeId: v.challengeId,
            // A draw is level, never "You Lose" (quiz draw sends draw: true).
            isVictory: isVictory && !isDraw,
            isDraw: isDraw,
            sessionId: v.sessionId,
            narrative:
                v.narrative ??
                pvpString(inboxFlat, 'narrative') ??
                pvpString(inboxFlat, 'previous_round_narrative'),
            carryoverText:
                v.endingNarrative ??
                pvpString(inboxFlat, 'carryover_text') ??
                pvpString(inboxFlat, 'ending_narrative'),
            opponentName: opponentName,
            fallbackPayload: pvpEncounterPayloadFromResultInbox(
              inboxFlat,
              opponentName: opponentName,
              opponentAvatarUrl: opponentAvatarUrl,
            ),
            // `answer_timeout`: the 30 s clock; `timeout`: the match deadline.
            timedOut: switch (pvpString(inboxFlat, 'reason')) {
              'answer_timeout' || 'timeout' => true,
              _ => false,
            },
          );
      return true;
    } catch (e) {
      _log.warning('Failed to handle challenge_result: $e');
      return false;
    }
  }
}
