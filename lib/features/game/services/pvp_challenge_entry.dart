import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/models/pvp_quiz_state.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/core/api/mappers/friend_stats_mapper.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_session_service.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/models/api/friend_stats_detail.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

final _log = Logger('PvpChallengeEntry');

/// `lastChallengeData` types that end a challenge (no entry from the card).
const _nonEntryLastChallengeTypes = {
  'challenge_declined',
  'challenge_cancelled',
  'challenge_expired',
};

/// Friend card with a known [PvpRelation]: re-read the challenge (missed
/// pushes, stale card) and open the turn or the incoming challenge.
///
/// Returns false without navigating when the fresh state is not actionable.
Future<bool> openPvpFromRelation(
  WidgetRef ref, {
  required PvpRelation relation,
  required String friendUserId,
  required String friendName,
  String? friendAvatarUrl,
}) async {
  final challengeId = relation.challengeId?.trim() ?? '';
  if (challengeId.isEmpty) {
    return false;
  }
  final Map<String, dynamic> data;
  final readStartedAt = DateTime.now();
  try {
    data = await ref.read(gameRepositoryProvider).getPvpChallenge(challengeId);
  } catch (e) {
    _log.warning('openPvpFromRelation: challenge state failed: $e');
    return false;
  }
  final pvpObject = pvpJsonObject(data, 'pvp');
  final fresh = pvpObject != null ? PvpRelation.fromPvpObject(pvpObject) : null;
  if (fresh != null) {
    applyPvpRelation(
      ref.read(pvpRelationsProvider.notifier),
      fresh,
      readStartedAt: readStartedAt,
    );
  }
  final effective = fresh ?? relation;
  final challenge = pvpJsonObject(data, 'challenge') ?? const {};
  final session = pvpJsonObject(data, 'session') ?? const {};
  final raw = pvpLastChallengeRawFromState(
    effective: effective,
    data: data,
    challenge: challenge,
    session: session,
  );
  if (raw == null) {
    _log.info(
      'openPvpFromRelation: ${effective.state.name} is not actionable — skip',
    );
    return false;
  }
  // Pending GET has no session → no scene; reuse the live challenge_created row.
  if (raw['type'] == 'challenge_created' &&
      pvpString(raw, 'carryover_text') == null) {
    final cached = pvpCachedChallengeScene(ref, challengeId);
    if (cached != null) {
      raw['carryover_text'] = cached;
    }
  }
  final opened = await openPvpFromFriendLastChallenge(
    ref,
    friendUserId: friendUserId,
    friendName: friendName,
    friendAvatarUrl: friendAvatarUrl,
    lastChallengeDataRaw: raw,
  );
  if (opened && effective.state == PvpRelationState.resultUnseen) {
    // Result shown and marked seen — drop the friend's (!) now, not on the
    // next presence fetch.
    applyPvpRelation(
      ref.read(pvpRelationsProvider.notifier),
      PvpRelation(
        opponentId: effective.opponentId,
        state: PvpRelationState.none,
        challengeId: effective.challengeId,
        sessionId: effective.sessionId,
      ),
    );
  }
  return opened;
}

/// `lastChallengeData`-shaped payload from GET challenge state, so the card
/// reuses the inbox entry routing. Null when the viewer cannot act.
Map<String, dynamic>? pvpLastChallengeRawFromState({
  required PvpRelation effective,
  required Map<String, dynamic> data,
  required Map<String, dynamic> challenge,
  required Map<String, dynamic> session,
}) {
  final challengeId =
      effective.challengeId ?? pvpString(challenge, 'challenge_id');
  final sessionId =
      pvpString(session, 'session_id') ??
      effective.sessionId ??
      pvpString(challenge, 'session_id');
  if (challengeId == null || challengeId.isEmpty) {
    return null;
  }
  final challengerId = pvpString(challenge, 'challenger_id');
  final challengerAvatar = pvpChallengerAvatarFromResponse(challenge);
  final defenderAvatar = pvpDefenderAvatarFromResponse(challenge);
  // The GET is authoritative for both sides' pvp names + avatars; without them
  // the entry fell back to the friend card fields (or "Opponent" + embryo).
  final opponentIsChallenger =
      effective.state == PvpRelationState.challengeReceived ||
      (challengerId != null && effective.opponentId == challengerId);
  final opponentAvatar = opponentIsChallenger
      ? challengerAvatar
      : defenderAvatar;
  final common = <String, dynamic>{
    'challenge_id': challengeId,
    'session_id': ?sessionId,
    'challenger_id': ?challengerId,
    'defender_id': ?pvpString(challenge, 'defender_id'),
    'opponent_id': effective.opponentId,
    'challenger_name': ?pvpString(challenge, 'challenger_name'),
    'defender_name': ?pvpString(challenge, 'defender_name'),
    'challenger_avatar': ?challengerAvatar,
    'defender_avatar': ?defenderAvatar,
    'opponent_avatar_url': ?opponentAvatar,
    'carryover_text': ?pvpString(data, 'carryover_text'),
  };
  switch (effective.state) {
    case PvpRelationState.yourTurn:
      if (sessionId == null || sessionId.isEmpty) {
        return null;
      }
      return {
        ...common,
        'type': 'challenge_turn',
        // The responder answers the other side's pending move: the GET sends
        // it apart from the scene, so join it in (as challenge_created does).
        'carryover_text': ?pvpOpeningScene(
          carryoverText: pvpString(data, 'carryover_text'),
          moveNarration: pvpString(data, 'move_narration'),
        ),
        'narrative': ?pvpString(data, 'narrative'),
        'move_narration': ?pvpString(data, 'move_narration'),
        'prompt': ?pveString(data, 'prompt'),
        'round':
            ?(pvpInt(session, 'round') ?? pvpInt(session, 'current_round')),
        // Every move must carry the phase it was composed against;
        // without it the action POST sends "" and the server answers 422.
        'phase':
            ?(pvpTurnPhase(session) ??
            pvpTurnPhase(pvpJsonObject(data, 'pvp') ?? const {})),
      };
    case PvpRelationState.challengeReceived:
      return {
        ...common,
        'type': 'challenge_created',
        'carryover_text': ?pvpOpeningScene(
          carryoverText: pvpString(data, 'carryover_text'),
          moveNarration: pvpString(data, 'move_narration'),
        ),
        'challenge_description':
            ?(pvpString(challenge, 'challenge_description') ??
            pvpString(
              pvpJsonObject(data, 'pvp') ?? const {},
              'challenge_text',
            )),
      };
    case PvpRelationState.resultUnseen:
      // Finished match: the result screen from the GET (it POSTs /seen).
      // A quiz keeps its verdict in `quiz.outcome` (draw / you_won); the
      // session's winner_id alone cannot tell a draw from a loss.
      final outcome = PvpQuizState.fromChallengeState(data)?.outcome;
      final draw = outcome?.draw ?? false;
      final winnerId =
          pvpString(session, 'winner_id') ??
          pvpString(pvpJsonObject(data, 'pvp') ?? const {}, 'winner_id');
      return {
        ...common,
        'type': 'challenge_result',
        'battle_over': true,
        'draw': draw,
        if (outcome != null)
          'is_winner': outcome.youWon && !draw
        else if (winnerId != null)
          'is_winner': winnerId != effective.opponentId,
        'winner_id': ?winnerId,
        'narrative': ?pvpString(data, 'narrative'),
        'taunt': ?pvpString(data, 'taunt'),
      };
    case PvpRelationState.challengeSent:
    case PvpRelationState.waiting:
    case PvpRelationState.none:
      return null;
  }
}

/// Scene (`carryover_text`) from a session-local `challenge_created` inbox row.
String? pvpCachedChallengeScene(WidgetRef ref, String challengeId) {
  final target = challengeId.trim();
  if (target.isEmpty) {
    return null;
  }
  for (final notification in ref.read(notificationsListProvider).items) {
    final variant = NotificationVariant.parse(notification);
    if (variant is ChallengeVariant && variant.challengeId.trim() == target) {
      final scene = variant.challengeText?.trim();
      if (scene != null && scene.isNotEmpty) {
        return scene;
      }
    }
  }
  return null;
}

/// Home tab before PvP encounter UI (overlay is home-centric).
Future<void> navigateToHomeForPvpEntry(WidgetRef ref) async {
  ref.read(goRouterProvider).go(RouteConstants.avatar);
  ref
      .read(pageControllerNavigatorProvider.notifier)
      .animateToPage(HeaderBrandConstants.homePageIndex);
  ref.read(notificationStackExpandedProvider.notifier).collapse();
  await Future<void>.delayed(const Duration(milliseconds: 320));
}

/// Opens an incoming PvP challenge the same way as inbox / push tap
/// ([PvpNotificationHandler]).
Future<bool> openIncomingPvpChallengeFromPayload(
  WidgetRef ref, {
  required String challengeId,
  String? challengerId,
  String? challengerName,
  String? challengerAvatarUrl,
  String? challengeDescription,
  String? carryoverText,
  String? inAppNotificationId,
  bool navigateHomeFirst = false,
}) async {
  if (challengeId.isEmpty) {
    _log.warning('openIncomingPvpChallengeFromPayload: empty challengeId');
    return false;
  }

  if (navigateHomeFirst) {
    await navigateToHomeForPvpEntry(ref);
  }

  try {
    ref.read(encounterControllerProvider.notifier).beginPendingEncounter();

    // Read the scene before the inbox row is dismissed below.
    final resolvedCarryover = carryoverText?.trim().isNotEmpty == true
        ? carryoverText
        : pvpCachedChallengeScene(ref, challengeId);

    // Hide inbox rows locally; backend owns session read/challengeCount state.
    localDismissInboxChallengeId(ref, challengeId);
    localDismissInboxById(ref, inAppNotificationId);

    final inboxRowId = effectiveInboxRowIdForGamePost(
      fallbackRowId: inAppNotificationId,
    );
    if (inboxRowId != null && !isSyntheticNotificationId(inboxRowId)) {
      ref
          .read(encounterControllerProvider.notifier)
          .stageInboxNotification(inboxRowId);
    }

    final shown = await ref
        .read(pvpSessionServiceProvider)
        .beginChallengeFromInboxPayload(
          challengeId: challengeId,
          challengerId: challengerId,
          challengerName: challengerName,
          challengerAvatarUrl: challengerAvatarUrl,
          challengeDescription: challengeDescription,
          carryoverText: resolvedCarryover,
        );

    if (!shown) {
      ref.read(encounterControllerProvider.notifier).cancelPendingEncounter();
    }

    return shown;
  } catch (e, st) {
    _log.warning('openIncomingPvpChallengeFromPayload failed', e, st);
    ref.read(encounterControllerProvider.notifier).cancelPendingEncounter();
    return false;
  }
}

/// Friend map overlay → same routing as [PvpNotificationHandler] using
/// `lastChallengeData` from GET `/api/friends/{id}/stats/`.
Future<bool> openPvpFromFriendLastChallenge(
  WidgetRef ref, {
  required String friendUserId,
  required String friendName,
  String? friendAvatarUrl,
  FriendLastChallengePreview? preview,
  Map<String, dynamic>? lastChallengeDataRaw,
}) async {
  final raw = lastChallengeDataRaw;
  // Gateway contract: stats `lastChallengeData` is the pair's `pvp` object.
  if (PvpRelation.isPvpObject(raw)) {
    final relation = PvpRelation.fromPvpObject(raw!);
    if (relation == null || !relation.isActionable) {
      _log.info('openPvpFromFriendLastChallenge: pvp state not actionable');
      return false;
    }
    return openPvpFromRelation(
      ref,
      relation: relation,
      friendUserId: friendUserId,
      friendName: friendName,
      friendAvatarUrl: friendAvatarUrl,
    );
  }
  if (raw == null || raw.isEmpty) {
    final challengeId = preview?.challengeId;
    if (challengeId == null || challengeId.isEmpty) {
      _log.warning('openPvpFromFriendLastChallenge: no lastChallengeData');
      return false;
    }
    await navigateToHomeForPvpEntry(ref);
    return openIncomingPvpChallengeFromPayload(
      ref,
      challengeId: challengeId,
      challengerId: preview?.challengerId ?? friendUserId,
      challengerName: preview?.challengerName ?? friendName,
      challengerAvatarUrl: preview?.challengerAvatarUrl ?? friendAvatarUrl,
      challengeDescription: preview?.challengeDescription,
      carryoverText: preview?.carryoverText,
      inAppNotificationId: preview?.inAppNotificationId,
    );
  }

  final flat = flattenInAppNotificationEnvelope(Map<String, dynamic>.from(raw));
  inferChallengeTurnType(flat);

  final parsedPreview = parseLastChallengeData(flat) ?? preview;
  final challengeId =
      parsedPreview?.challengeId ?? pvpString(flat, 'challenge_id') ?? '';
  if (challengeId.isEmpty) {
    _log.warning('openPvpFromFriendLastChallenge: missing challenge_id');
    return false;
  }

  final type = gameFcmType(flat) ?? flat['type']?.toString() ?? '';
  final sessionId = pvpString(flat, 'session_id') ?? '';
  final inboxId =
      parsedPreview?.inAppNotificationId ??
      inboxNotificationIdFromPayload(flat);

  // Ended or silent-signal rows are not an invitation — never open a Y/N
  // prompt for them.
  if (_nonEntryLastChallengeTypes.contains(type) || isPvpFcmType(type)) {
    _log.info('openPvpFromFriendLastChallenge: $type is not an entry — skip');
    return false;
  }
  // My own outgoing challenge: nothing to accept.
  final me = ref.read(userIdProvider) ?? '';
  if ((type == 'challenge_created' || type == 'challenge') &&
      me.isNotEmpty &&
      pvpString(flat, 'challenger_id') == me) {
    _log.info('openPvpFromFriendLastChallenge: own challenge — skip');
    return false;
  }

  await navigateToHomeForPvpEntry(ref);
  ref.read(encounterControllerProvider.notifier).beginPendingEncounter();
  if (inboxId != null && !isSyntheticNotificationId(inboxId)) {
    ref
        .read(encounterControllerProvider.notifier)
        .stageInboxNotification(inboxId);
  }

  final pvp = ref.read(pvpSessionServiceProvider);
  final encounter = ref.read(encounterControllerProvider.notifier);

  try {
    switch (type) {
      case 'challenge_turn':
        if (sessionId.isEmpty) {
          _log.warning(
            'openPvpFromFriendLastChallenge: turn missing session_id',
          );
          encounter.cancelPendingEncounter();
          return false;
        }
        final started = await pvp.resumeChallengeFromInboxPayload(
          challengeId: challengeId,
          sessionId: sessionId,
          inboxFlat: flat,
          narrative: pvpString(flat, 'narrative'),
          carryoverText:
              parsedPreview?.carryoverText ?? pvpString(flat, 'carryover_text'),
          challengerAvatar: pvpString(flat, 'challenger_avatar'),
          defenderAvatar: pvpString(flat, 'defender_avatar'),
          responderName: pvpString(flat, 'responder_name'),
          round: pvpInt(flat, 'round'),
        );
        if (!started) {
          encounter.cancelPendingEncounter();
        }
        return started;

      case 'challenge_accepted':
        if (sessionId.isEmpty) {
          encounter.cancelPendingEncounter();
          return false;
        }
        // Opened from the friend's card: the opponent is that friend,
        // whichever side of the challenge they are on.
        final opponent = pvpOpponentFromViewer(flat, viewerId: me);
        final joined = await pvp.joinAsChallenger(
          pvpSessionId: sessionId,
          opponentId: opponent.id ?? friendUserId,
          opponentName: opponent.name ?? friendName,
          challengeId: challengeId,
          defenderAvatarUrl: opponent.avatar ?? friendAvatarUrl,
          carryoverText:
              parsedPreview?.carryoverText ?? pvpString(flat, 'carryover_text'),
          challengeDescription:
              parsedPreview?.challengeDescription ??
              pvpString(flat, 'challenge_description'),
        );
        if (!joined) {
          encounter.cancelPendingEncounter();
        }
        return joined;

      case 'challenge_result':
        encounter.cancelPendingEncounter();
        final normalized = normalizePvpInboxPayload(flat);
        final opponentName =
            pvpOpponentNameFromResultBody(pvpString(flat, 'body')) ??
            pvpString(normalized, 'opponent_name') ??
            friendName;
        final opponentAvatarUrl = await pvp.resultOpponentAvatar(
          flat,
          knownAvatar: friendAvatarUrl,
        );
        final isVictory = pvpLocalOutcomeIsVictory(normalized) == true;
        // A quiz draw is level, never "You Lose".
        final isDraw = pvpBool(normalized, 'draw');
        await ref
            .read(encounterControllerProvider.notifier)
            .showPvpResult(
              challengeId: challengeId,
              isVictory: isVictory && !isDraw,
              isDraw: isDraw,
              sessionId: sessionId.isNotEmpty ? sessionId : null,
              narrative: pvpString(flat, 'narrative'),
              carryoverText:
                  parsedPreview?.carryoverText ??
                  pvpString(flat, 'carryover_text'),
              opponentName: opponentName,
              fallbackPayload: pvpEncounterPayloadFromResultInbox(
                flat,
                opponentName: opponentName,
                opponentAvatarUrl: opponentAvatarUrl,
              ),
            );
        return true;

      case 'challenge_created':
      case 'challenge':
      default:
        final shown = await pvp.beginChallengeFromInboxPayload(
          challengeId: challengeId,
          challengerId:
              parsedPreview?.challengerId ??
              pvpString(flat, 'challenger_id') ??
              friendUserId,
          challengerName: parsedPreview?.challengerName ?? friendName,
          challengerAvatarUrl:
              parsedPreview?.challengerAvatarUrl ?? friendAvatarUrl,
          challengeDescription:
              parsedPreview?.challengeDescription ??
              pvpString(flat, 'challenge_description'),
          carryoverText:
              parsedPreview?.carryoverText ??
              pvpString(flat, 'carryover_text') ??
              pvpCachedChallengeScene(ref, challengeId),
        );
        if (!shown) {
          encounter.cancelPendingEncounter();
        }
        return shown;
    }
  } catch (e, st) {
    _log.warning('openPvpFromFriendLastChallenge failed', e, st);
    encounter.cancelPendingEncounter();
    return false;
  }
}
