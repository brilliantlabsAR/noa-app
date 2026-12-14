import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

/// Turn fields from `challenge_round_resolved` / `challenge_turn_conflict`.
///
/// FCM flattens nested values to strings; [normalizePvpInboxPayload] handles
/// the envelope, this only reads the turn fields.
class PvpTurnSignal {
  const PvpTurnSignal({
    this.challengeId,
    this.sessionId,
    this.yourTurn = false,
    this.awaitingName,
    this.narrative,
    this.carryoverText,
    this.prompt,
    this.code,
    this.body,
    this.challengerId,
    this.defenderId,
    this.round,
    this.phase,
  });

  factory PvpTurnSignal.fromFlat(Map<String, dynamic> flat) {
    final normalized = normalizePvpInboxPayload(flat);
    return PvpTurnSignal(
      challengeId: pvpString(normalized, 'challenge_id'),
      sessionId: pvpString(normalized, 'session_id'),
      yourTurn: pvpBool(normalized, 'your_turn'),
      awaitingName: pvpString(normalized, 'awaiting_name'),
      narrative: pvpString(normalized, 'narrative'),
      carryoverText: pvpString(normalized, 'carryover_text'),
      prompt: pvpString(normalized, 'prompt'),
      code: pvpString(normalized, 'code'),
      body: pvpString(normalized, 'body'),
      challengerId: pvpString(normalized, 'challenger_id'),
      defenderId: pvpString(normalized, 'defender_id'),
      round: pvpInt(normalized, 'round') ?? pvpInt(normalized, 'round_number'),
      phase: pvpTurnPhase(normalized),
    );
  }

  /// `challenge_turn_conflict.code` values that mean the match cannot be
  /// played any more (not a wait).
  static const closingConflictCodes = {
    'match_over',
    'session_closed',
    'challenge_not_playable',
  };

  final String? challengeId;
  final String? sessionId;
  final bool yourTurn;
  final String? awaitingName;
  final String? narrative;
  final String? carryoverText;
  final String? prompt;

  /// `challenge_turn_conflict.code` (`not_your_turn`, `duplicate_move`, …).
  final String? code;

  /// Push body when the event carries one (e.g. "@x cancelled the challenge.").
  final String? body;
  final String? challengerId;
  final String? defenderId;

  /// Server round this event describes — echoed back with the next move so a
  /// move composed on a stale screen is refused (`stale_round`).
  final int? round;

  /// Server turn phase (`initiator_turn` | `responder_turn` | …), echoed with
  /// [round]. Null when the payload predates the field.
  final String? phase;

  bool get closesMatch => closingConflictCodes.contains(code);

  /// True when the signal names the active challenge (preferred) or session.
  /// A signal without either id never matches.
  bool matches({String? activeChallengeId, String? activeSessionId}) {
    final challenge = challengeId?.trim() ?? '';
    final active = activeChallengeId?.trim() ?? '';
    if (challenge.isNotEmpty && active.isNotEmpty) {
      return challenge == active;
    }
    final session = sessionId?.trim() ?? '';
    final activeSession = activeSessionId?.trim() ?? '';
    if (session.isNotEmpty && activeSession.isNotEmpty) {
      return session == activeSession;
    }
    return false;
  }
}
