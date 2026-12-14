import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';
import 'package:noa/services/game/pve_session_fields.dart';

export 'package:noa/services/game/game_inbox_payload.dart'
    show
        flattenInAppNotificationEnvelope,
        gameInboxPayloadFromFcm,
        gameInboxIdFromFcm,
        inboxIdFromFlattenedPayload,
        inferChallengeTurnType,
        isPvpFcmType,
        isPvcFcmType,
        isNonCombatPveFcmType,
        isGameFcmType,
        isPveSessionProgressInboxType,
        inboxCategoryJsonForPayloadType,
        normalizeGamePayloadKeys;

@Deprecated('Use gameInboxPayloadFromFcm')
Map<String, dynamic> pveGameInboxPayloadFromFcm(Map<String, dynamic> raw) {
  return gameInboxPayloadFromFcm(raw);
}

/// True for user-facing non-combat encounter invites (`type: non_combat`).
bool isNonCombatInviteType(String? type) {
  return type == GameFcmTypes.nonCombatInvite;
}

/// True for user-facing PvC encounter invites (`type: pve_start`).
bool isPveStartInviteType(String? type) {
  return type == GameFcmTypes.pveStart;
}

/// Maps REST/FCM invite payloads to the snake_case fields routing expects.
Map<String, dynamic> normalizePveInboxPayload(Map<String, dynamic> flat) {
  final copy = Map<String, dynamic>.from(flat);

  final imageUrl = pveString(copy, 'image_url');
  if (imageUrl != null) {
    copy.putIfAbsent('npc_avatar_url', () => imageUrl);
  }

  // Do not copy challenge_name → challenge_description. Short title is for
  // "game of Y" only; long invite copy stays in challenge_description / body.

  if (!copy.containsKey('wins_needed')) {
    final totalRounds = copy['total_rounds'];
    if (totalRounds != null) {
      copy['wins_needed'] = totalRounds;
    }
  }

  final type = copy['type'] as String?;
  if (type == GameFcmTypes.pveStart) {
    // Keep invite signal after rewriting type for routing — Y/N prefers body.
    copy.putIfAbsent('original_invite_type', () => GameFcmTypes.pveStart);
    copy['type'] = GameFcmTypes.pvcChallengeReceived;
  }
  if (type == GameFcmTypes.nonCombatInvite) {
    copy.putIfAbsent(
      'original_invite_type',
      () => GameFcmTypes.nonCombatInvite,
    );
    copy['nonCombat'] = true;
  }

  return copy;
}

/// Parsed encounter fields from stored inbox / FCM payload JSON.
class PvcInboxPayloadFields {
  const PvcInboxPayloadFields({
    this.type,
    this.profileSlug,
    this.profileName,
    this.sessionId,
    this.challengeDescription,
    this.challengeName,
    this.declineText,
    this.winsNeeded,
    this.encounterType,
    this.jobRequestId,
    required this.npcAvatarUrl,
  });

  final String? type;
  final String? profileSlug;
  final String? profileName;
  final String? sessionId;
  final String? challengeDescription;

  /// Short title (`challenge_name` / `encounter_name`) — not bubble copy.
  final String? challengeName;
  final String? declineText;
  final int? winsNeeded;
  final String? encounterType;
  final int? jobRequestId;

  /// Resolved display URL or default embryo asset.
  final String npcAvatarUrl;

  factory PvcInboxPayloadFields.fromMap(Map<String, dynamic> map) {
    final normalized = normalizePveInboxPayload(map);
    return PvcInboxPayloadFields(
      type: pveString(normalized, 'type'),
      profileSlug: pveProfileSlug(normalized),
      profileName: pveString(normalized, 'profile_name'),
      sessionId: pveString(normalized, 'session_id'),
      challengeDescription: gameChallengeDescription(normalized),
      challengeName: gameChallengeTitle(normalized),
      declineText:
          pveString(normalized, 'decline_text') ??
          pveString(normalized, 'decline_narrative'),
      winsNeeded: pveInt(normalized, 'wins_needed'),
      encounterType: pveString(normalized, 'encounter_type'),
      jobRequestId: gameJobRequestId(normalized),
      npcAvatarUrl: resolvePvcNpcAvatarUrl(normalized),
    );
  }
}

/// Parsed PvP silent / user inbox payload fields.
class PvpInboxPayloadFields {
  const PvpInboxPayloadFields({
    this.type,
    this.challengeId,
    this.sessionId,
    this.phase,
    this.challengeDescription,
    this.taunt,
    this.carryoverText,
    this.moveNarration,
    this.declineNarrative,
    this.narrative,
    this.challengerId,
    this.defenderId,
    this.challengerName,
    this.opponentAvatarUrl,
    this.jobRequestId,
  });

  final String? type;
  final String? challengeId;
  final String? sessionId;
  final String? phase;
  final String? challengeDescription;
  final String? taunt;
  final String? carryoverText;
  final String? moveNarration;
  final String? declineNarrative;
  final String? narrative;
  final String? challengerId;
  final String? defenderId;
  final String? challengerName;
  final String? opponentAvatarUrl;
  final int? jobRequestId;

  factory PvpInboxPayloadFields.fromMap(Map<String, dynamic> map) {
    return PvpInboxPayloadFields(
      type: pveString(map, 'type'),
      challengeId: pveString(map, 'challenge_id'),
      sessionId: pveString(map, 'session_id'),
      phase: pveString(map, 'phase'),
      challengeDescription: gameChallengeDescription(map),
      taunt: pveString(map, 'taunt'),
      carryoverText: pveString(map, 'carryover_text'),
      moveNarration: pveString(map, 'move_narration'),
      declineNarrative: pveString(map, 'decline_narrative'),
      narrative: pveString(map, 'narrative'),
      challengerId: pveString(map, 'challenger_id'),
      defenderId: pveString(map, 'defender_id'),
      challengerName: pveString(map, 'challenger_name'),
      opponentAvatarUrl: pveString(map, 'opponent_avatar_url'),
      jobRequestId: gameJobRequestId(map),
    );
  }
}
