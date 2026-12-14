import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/models/game/encounter_models.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

/// Expands nested `avatars` from REST/FCM metadata into flat avatar keys.
void expandPvpInboxAvatars(Map<String, dynamic> map) {
  final avatars = pvpJsonObject(map, 'avatars');
  if (avatars == null) {
    return;
  }
  final challenger = pvpString(avatars, 'challenger_avatar');
  final defender = pvpString(avatars, 'defender_avatar');
  if (challenger != null && challenger.isNotEmpty) {
    map.putIfAbsent('challenger_avatar', () => challenger);
  }
  if (defender != null && defender.isNotEmpty) {
    map.putIfAbsent('defender_avatar', () => defender);
  }
  // Viewer-relative when the ids say who the opponent is; an existing
  // challenger-first `opponent_avatar_url` would show the challenger their
  // own avatar on a result opened from the inbox.
  final roleOpponent = _pvpOpponentAvatarByRole(map, challenger, defender);
  if (roleOpponent != null) {
    map['opponent_avatar_url'] = roleOpponent;
    return;
  }
  if (!map.containsKey('opponent_avatar_url')) {
    final opponent = challenger ?? defender;
    if (opponent != null && opponent.isNotEmpty) {
      map['opponent_avatar_url'] = opponent;
    }
  }
}

/// Opponent avatar from `opponent_id` matched against `challenger_id` /
/// `defender_id`; null when the role is unknown. Only `opponent_id` is used:
/// the game service computes it per recipient, while `user_id` can be
/// overwritten by nested `data` keys when payloads are flattened.
String? _pvpOpponentAvatarByRole(
  Map<String, dynamic> map,
  String? challenger,
  String? defender,
) {
  final challengerId = pvpString(map, 'challenger_id');
  final defenderId = pvpString(map, 'defender_id');
  final opponentId = pvpString(map, 'opponent_id');
  if (challengerId == null || defenderId == null || opponentId == null) {
    return null;
  }
  final bool opponentIsChallenger;
  if (opponentId == challengerId) {
    opponentIsChallenger = true;
  } else if (opponentId == defenderId) {
    opponentIsChallenger = false;
  } else {
    return null;
  }
  final avatar = opponentIsChallenger ? challenger : defender;
  if (avatar == null || avatar.isEmpty) {
    return null;
  }
  return avatar;
}

/// Normalizes inbox/FCM game payloads (avatars, PvE invite aliases, keys).
Map<String, dynamic> normalizePvpInboxPayload(Map<String, dynamic> flat) {
  final copy = normalizePveInboxPayload(Map<String, dynamic>.from(flat));
  expandPvpInboxAvatars(copy);
  return copy;
}

/// Opponent @-mention from challenge_result body ("You defeated @night rider! …").
String? pvpOpponentNameFromResultBody(String? body) {
  if (body == null || body.isEmpty) {
    return null;
  }
  return RegExp(r'@(.+?)!').firstMatch(body)?.group(1)?.trim();
}

/// Minimal encounter payload for cold-open [challenge_result] (avatar + name).
/// [opponentAvatarUrl] wins when given: the quiz result push has no
/// `avatars` block, so the push alone resolves to the embryo.
EncounterPayload pvpEncounterPayloadFromResultInbox(
  Map<String, dynamic> flat, {
  String? opponentName,
  String? opponentAvatarUrl,
}) {
  final normalized = normalizePvpInboxPayload(flat);
  final avatarUrl = opponentAvatarUrl?.trim().isNotEmpty == true
      ? opponentAvatarUrl!.trim()
      : resolvePvpAvatarUrl(normalized);
  // A draw body names nobody ("You both answered the same"); the push's
  // viewer-relative `opponent_name` still does.
  final resolvedName = opponentName?.trim().isNotEmpty == true
      ? opponentName!.trim()
      : pvpString(normalized, 'opponent_name')?.trim();
  final name = resolvedName != null && resolvedName.isNotEmpty
      ? resolvedName
      : InteractionConstants.unknownOpponentName;
  return EncounterPayload(
    userId: null,
    opponent: EncounterOpponent(
      name: name,
      animal: null,
      emoji: null,
      introDialogue: null,
      imageUrl: avatarUrl,
    ),
  );
}

/// True when [flat] has routing ids to resume [challenge_turn] without GET.
bool pvpFlatHasTurnResumeBootstrap(Map<String, dynamic> flat) {
  final challengeId = pvpString(flat, 'challenge_id');
  final sessionId = pvpString(flat, 'session_id');
  return challengeId != null &&
      challengeId.isNotEmpty &&
      sessionId != null &&
      sessionId.isNotEmpty;
}

/// True when silent [pvp_action_complete] / [pvp_battle_over] can drive combat UI.
bool pvpFlatHasCombatResult(Map<String, dynamic> flat) {
  final phase = pvpActionEvent(flat) ?? pvpString(flat, 'phase');
  if (phase == 'initiator_submitted') {
    return pvpString(flat, 'carryover_text') != null ||
        pvpYourTurnOrNull(flat) == false;
  }
  return phase != null &&
      (pvpString(flat, 'narrative') != null ||
          pvpBool(flat, 'battle_over') ||
          flat['battle_over']?.toString() == 'true');
}

/// Synthetic GET-shaped session document built from notification/FCM payload.
Map<String, dynamic> pvpSyntheticSessionFromFlat({
  required String challengeId,
  required String sessionId,
  required Map<String, dynamic> flat,
  String? opponentName,
  String? opponentAvatarUrl,
  bool isDefender = true,
}) {
  final opener =
      pvpString(flat, 'opener') ?? pvpString(flat, 'carryover_text') ?? '';
  final carryover = pvpString(flat, 'carryover_text');
  final prompt = pveString(flat, 'prompt');
  final challengerId = pvpString(flat, 'challenger_id');
  final defenderId = pvpString(flat, 'defender_id');

  return {
    'challenge_id': challengeId,
    'session_id': sessionId,
    'session': {
      'session_id': sessionId,
      'your_turn': true,
      'current_round':
          pvpInt(flat, 'round') ?? pvpInt(flat, 'round_number') ?? 1,
      'phase': pvpString(flat, 'phase'),
    },
    'challenge': {
      'challenge_id': challengeId,
      'challenger_id': challengerId,
      'defender_id': defenderId,
      'opponent_name': opponentName,
      'challenge_description': gameChallengeDescription(flat),
    },
    'opener': opener,
    'carryover_text': carryover,
    'prompt': prompt,
    'initiator_narrative': pvpString(flat, 'narrative'),
    'opening': {
      'opener': opener,
      'carryover_text': carryover,
      'prompt': ?prompt,
    },
    'profile': {
      'name': opponentName ?? 'Opponent',
      'image_url':
          opponentAvatarUrl ??
          (isDefender
              ? pvpString(flat, 'challenger_avatar')
              : pvpString(flat, 'defender_avatar')) ??
          pvpString(flat, 'opponent_avatar_url'),
    },
  };
}
