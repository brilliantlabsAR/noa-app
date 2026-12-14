import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

/// Non-combat round outcome. [source] carries the game-service result keys:
/// the flat `non_combat_pve_round_result` event, or the last `round_history`
/// entry of the session GET.
Map<String, dynamic> _nonCombatResult(
  Map<String, dynamic> source, {
  required bool success,
}) {
  final npcMove = pveString(source, 'npc_text') ?? '';
  final summary = pveString(source, 'encounter_result');
  final npcReaction = pveString(source, 'npc_reaction');
  final growth = pvpJsonObject(source, 'growth');
  final growthPoints = growth != null ? pveInt(growth, 'points') : null;
  final correctOption = pveString(source, 'correct_option');

  return {
    'success': success,
    'npcMove': npcMove,
    'summary': ?summary,
    'npcReaction': ?npcReaction,
    'growthPoints': ?growthPoints,
    // Null for questions with no right answer — never render a verdict then.
    'isCorrect': ?pveNullableBool(source, 'is_correct'),
    'correctOption': ?correctOption,
  };
}

/// Maps `GET /api/game/non_combat_pve/session/{id}/` for action UI. The GET
/// has no top-level outcome; it lives in the last `round_history` entry.
Map<String, dynamic> nonCombatSessionToActionResult(
  Map<String, dynamic> session,
) {
  final history = session['round_history'];
  final last = history is List && history.isNotEmpty ? history.last : null;
  final entry = last is Map
      ? last.cast<String, dynamic>()
      : const <String, dynamic>{};
  return _nonCombatResult(
    entry,
    success: pveNullableBool(session, 'success') != false,
  );
}

/// Maps flat [non_combat_pve_round_result] FCM without GET when possible.
Map<String, dynamic> nonCombatRoundResultFromFlat(Map<String, dynamic> flat) {
  return _nonCombatResult(
    flat,
    success: pveNullableBool(flat, 'success') != false,
  );
}

/// True when FCM flat payload carries round outcome fields.
bool nonCombatFlatHasRoundResult(Map<String, dynamic> flat) {
  return pveString(flat, 'npc_text') != null ||
      pveString(flat, 'encounter_result') != null;
}

/// Maps flat [pvp_action_complete] / [pvp_battle_over] FCM without GET.
Map<String, dynamic> pvpCombatResultFromFlat(Map<String, dynamic> flat) {
  final battleOver =
      pvpBool(flat, 'battle_over') || flat['battle_over']?.toString() == 'true';
  return {
    'battleOver': battleOver,
    'phase': pvpActionEvent(flat) ?? pvpString(flat, 'phase'),
    'yourTurn': pvpYourTurnOrNull(flat),
    'awaitingName': pvpString(flat, 'awaiting_name'),
    'isWinner': pvpIsWinnerFromMap(flat),
    'narrative': pvpString(flat, 'narrative'),
    'carryoverText': pvpString(flat, 'carryover_text'),
    'taunt': pvpString(flat, 'taunt'),
    'initiatorNarrative': pvpString(flat, 'initiator_narrative'),
    'prompt': pveString(flat, 'prompt'),
    'score': pvpJsonObject(flat, 'score'),
    'nextRound': pvpInt(flat, 'round') ?? pvpInt(flat, 'round_number'),
  };
}

/// Maps flat silent [pvp_battle_over] FCM (no GET yet) for staging outcome UI.
Map<String, dynamic> pvpBattleOverFromFcm(Map<String, dynamic> flat) {
  return {
    'battleOver': true,
    'phase': pvpActionEvent(flat) ?? pvpString(flat, 'phase'),
    'isWinner': pvpIsWinnerFromMap(flat),
    'narrative': pvpString(flat, 'narrative'),
    'carryoverText': pvpString(flat, 'carryover_text'),
    'taunt': pvpString(flat, 'taunt'),
    'score': pvpJsonObject(flat, 'score'),
  };
}
