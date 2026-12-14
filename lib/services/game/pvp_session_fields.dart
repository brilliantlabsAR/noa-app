import 'dart:convert';

import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/services/game/pve_session_fields.dart';

/// Snake_case field readers for PvP (`/api/game/pvp/*`) and PvP FCM payloads.
String? pvpString(Map<String, dynamic> map, String key) => pveString(map, key);

int? pvpInt(Map<String, dynamic> map, String key) => pveInt(map, key);

bool pvpBool(Map<String, dynamic> map, String key) => pveBool(map, key);

/// Action-result stage: `initiator_submitted` | `round_resolved`.
///
/// The game service moved these from `phase` to `event`; `phase` now uses the
/// shared `pending | initiator_turn | responder_turn | over` vocabulary. Only
/// the two stage values are accepted from `event` (envelopes may reuse that
/// key for the message type).
String? pvpActionEvent(Map<String, dynamic> map) {
  for (final key in const ['event', 'phase']) {
    final value = pvpString(map, key);
    if (value == 'initiator_submitted' || value == 'round_resolved') {
      return value;
    }
  }
  return null;
}

/// Turn phase: `pending` | `initiator_turn` | `responder_turn` | `over`.
///
/// Only the turn vocabulary is accepted. `phase` used to carry the action
/// stage (`initiator_submitted` / `round_resolved`, now on `event`), and that
/// value must never be echoed back to the game service as the client phase.
String? pvpTurnPhase(Map<String, dynamic> map) {
  final value = pvpString(map, 'phase');
  const turnPhases = {'pending', 'initiator_turn', 'responder_turn', 'over'};
  return turnPhases.contains(value) ? value : null;
}

/// `your_turn` when the payload carries it; null when absent (legacy).
bool? pvpYourTurnOrNull(Map<String, dynamic> map) {
  if (!map.containsKey('your_turn')) {
    return null;
  }
  return pvpBool(map, 'your_turn');
}

/// Parses JSON delivered as a Map or a stringified object.
Map<String, dynamic>? pvpJsonObject(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is Map) {
    return value.cast<String, dynamic>();
  }
  if (value is String && value.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(value.trim());
      if (decoded is Map) {
        return decoded.cast<String, dynamic>();
      }
    } catch (_) {}
  }
  return null;
}

/// White bubble after [initiator_submitted]: carryover + wait for opponent.
String pvpNarrativeAfterInitiatorSubmit({
  required String opponentName,
  String? carryoverText,
}) {
  final parts = <String>[
    if (carryoverText?.trim().isNotEmpty == true) carryoverText!.trim(),
    InteractionConstants.waitingForOpponentTemplate.replaceFirst(
      '%1',
      opponentName.trim().isNotEmpty
          ? opponentName.trim()
          : InteractionConstants.unknownOpponentName,
    ),
    InteractionConstants.waitingHint,
  ];
  return parts.join('\n\n');
}

/// Defender round-1 scene: `carryover_text` + challenger `move_narration`.
///
/// `challenge_created` already joins both (`scene\nnarration`); GET challenge
/// state returns them separately — skip the narration when already included.
String? pvpOpeningScene({String? carryoverText, String? moveNarration}) {
  final scene = carryoverText?.trim() ?? '';
  final narration = moveNarration?.trim() ?? '';
  if (narration.isEmpty || scene.contains(narration)) {
    return scene.isEmpty ? null : scene;
  }
  if (scene.isEmpty) {
    return narration;
  }
  return '$scene\n$narration';
}

String pvpBubbleText({String? carryover}) =>
    pveBubbleText(carryover: carryover);

/// Network URL or bundled embryo asset when [url] is null/empty.
String pvpAvatarUrlOrDefault(String? url) {
  final trimmed = url?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    return trimmed;
  }
  return AvatarConstants.pvcNpcDefaultAvatarAsset;
}

/// Opponent portrait for the current player: defender sees challenger, challenger sees defender.
String resolvePvpOpponentAvatarUrl(
  Map<String, dynamic> data, {
  required bool isDefender,
  String? inboxOpponentAvatarUrl,
}) {
  final String? roleAvatar = isDefender
      ? pvpChallengerAvatarFromResponse(data)
      : pvpDefenderAvatarFromResponse(data);
  final inbox = inboxOpponentAvatarUrl?.trim();
  if (inbox != null && inbox.isNotEmpty) {
    return pvpAvatarUrlOrDefault(inbox);
  }
  return pvpAvatarUrlOrDefault(roleAvatar);
}

/// Defender inbox payloads — prefers [opponent_avatar_url] then challenger avatar.
String resolvePvpAvatarUrl(Map<String, dynamic> source) {
  final opponentUrl = pvpString(source, 'opponent_avatar_url');
  if (opponentUrl != null) {
    return pvpAvatarUrlOrDefault(opponentUrl);
  }
  return resolvePvpOpponentAvatarUrl(source, isDefender: true);
}

/// Parses `is_winner` from bool or FCM string `"true"` / `"false"`.
bool? pvpParseIsWinner(dynamic value) {
  if (value is bool) {
    return value;
  }
  if (value is String) {
    final lower = value.trim().toLowerCase();
    if (lower == 'true') {
      return true;
    }
    if (lower == 'false') {
      return false;
    }
  }
  return null;
}

bool? pvpIsWinnerFromMap(Map<String, dynamic> map) {
  return pvpParseIsWinner(map['is_winner']);
}

bool pvpBattleOverFromMap(Map<String, dynamic> map) {
  return pvpBool(map, 'battle_over') ||
      map['battle_over']?.toString() == 'true';
}

/// Local outcome when the match ended: `true` = win, `false` = loss, `null` = not over.
bool? pvpLocalOutcomeIsVictory(Map<String, dynamic> map) {
  if (!pvpBattleOverFromMap(map)) {
    return null;
  }
  final fromWinner = pvpIsWinnerFromMap(map);
  if (fromWinner != null) {
    return fromWinner;
  }
  final yourResult = pvpString(map, 'your_result')?.toLowerCase();
  if (yourResult == 'win') {
    return true;
  }
  if (yourResult == 'loss' || yourResult == 'lose') {
    return false;
  }
  return null;
}

/// Reads [pvpCombatResultFromFlat] maps.
bool? pvpCombatResultVictory(Map<String, dynamic> result) {
  if (result['battleOver'] != true) {
    return null;
  }
  return pvpParseIsWinner(result['isWinner']);
}

({int player, int opponent}) pvpScoreWins(Map<String, dynamic> map) {
  final score = pvpJsonObject(map, 'score');
  if (score == null) {
    return (player: 0, opponent: 0);
  }
  // `you` / `them`: recipient-side score from the per-viewer contract.
  final player =
      pvpInt(score, 'you') ??
      pvpInt(score, 'player_wins') ??
      pvpInt(score, 'player') ??
      0;
  final opponent =
      pvpInt(score, 'them') ??
      pvpInt(score, 'opponent_wins') ??
      pvpInt(score, 'opponent') ??
      0;
  return (player: player, opponent: opponent);
}

String? pvpChallengerIdFromResponse(Map<String, dynamic> data) {
  final challenge = pvpJsonObject(data, 'challenge');
  return pvpString(challenge ?? data, 'challenger_id') ??
      pvpString(data, 'challenger_id');
}

String? pvpDefenderIdFromResponse(Map<String, dynamic> data) {
  final challenge = pvpJsonObject(data, 'challenge');
  return pvpString(challenge ?? data, 'defender_id') ??
      pvpString(data, 'defender_id');
}

/// The other participant, from the viewer's side. PvP payloads carry both
/// `challenger_*` and `defender_*`; the opponent is whichever side [viewerId]
/// is not (a defender waiting on the challenger must not see `defender_*`).
({String? id, String? name, String? avatar}) pvpOpponentFromViewer(
  Map<String, dynamic> flat, {
  required String viewerId,
}) {
  final viewerIsDefender =
      viewerId.isNotEmpty && viewerId == pvpString(flat, 'defender_id');
  if (viewerIsDefender) {
    return (
      id: pvpString(flat, 'challenger_id'),
      name: pvpString(flat, 'challenger_name'),
      avatar: pvpChallengerAvatarFromResponse(flat),
    );
  }
  return (
    id: pvpString(flat, 'defender_id'),
    name: pvpString(flat, 'defender_name'),
    avatar: pvpDefenderAvatarFromResponse(flat),
  );
}

String? pvpChallengerNameFromResponse(Map<String, dynamic> data) {
  final challenge = pvpJsonObject(data, 'challenge');
  return pvpString(challenge ?? data, 'challenger_name') ??
      pvpString(data, 'challenger_name');
}

String? pvpChallengerAvatarFromResponse(Map<String, dynamic> data) {
  final avatars = pvpJsonObject(data, 'avatars');
  if (avatars != null) {
    return pvpString(avatars, 'challenger_avatar');
  }
  return pvpString(data, 'challenger_avatar');
}

String? pvpDefenderAvatarFromResponse(Map<String, dynamic> data) {
  final avatars = pvpJsonObject(data, 'avatars');
  if (avatars != null) {
    return pvpString(avatars, 'defender_avatar');
  }
  return pvpString(data, 'defender_avatar');
}
