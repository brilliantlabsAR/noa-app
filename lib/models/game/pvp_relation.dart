import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/models/game/pvp_answer_clock.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

/// Viewer-relative PvP state with one opponent (game-service `pvp.state`).
enum PvpRelationState {
  challengeReceived,
  challengeSent,
  yourTurn,
  waiting,

  /// Match finished; the viewer has not opened the result (server badges it
  /// until POST `.../seen/`).
  resultUnseen,
  none;

  static PvpRelationState? fromWire(String? raw) {
    return switch (raw?.trim()) {
      'challenge_received' => PvpRelationState.challengeReceived,
      'challenge_sent' => PvpRelationState.challengeSent,
      'your_turn' => PvpRelationState.yourTurn,
      'waiting' => PvpRelationState.waiting,
      'result_unseen' => PvpRelationState.resultUnseen,
      'none' => PvpRelationState.none,
      _ => null,
    };
  }
}

/// What the viewer can do with one opponent right now.
///
/// Built from the game service's per-viewer `pvp` object (GET challenge
/// state, friend pins) or from any PvP event's shared turn fields
/// (`challenger_id`, `defender_id`, `your_turn`, `phase`, `awaiting_*`).
class PvpRelation {
  const PvpRelation({
    required this.opponentId,
    required this.state,
    this.challengeId,
    this.sessionId,
    this.awaitingName,
    this.clock,
  });

  final String opponentId;
  final PvpRelationState state;
  final String? challengeId;
  final String? sessionId;
  final String? awaitingName;

  /// Quiz answer window, when one is running (null fields / absent = none).
  final PvpAnswerClock? clock;

  /// The viewer has something to do (map `!`).
  bool get isActionable =>
      state == PvpRelationState.challengeReceived ||
      state == PvpRelationState.yourTurn ||
      state == PvpRelationState.resultUnseen;

  /// The other participant must act; the viewer can only wait.
  bool get isWaiting =>
      state == PvpRelationState.waiting ||
      state == PvpRelationState.challengeSent;

  /// Event types that end the relation regardless of turn fields.
  static const _terminalTypes = {
    'challenge_declined',
    'challenge_result',
    GameFcmTypes.pvpBattleOver,
    GameFcmTypes.pvpChallengeDecline,
    GameFcmTypes.challengeCancelled,
    GameFcmTypes.challengeExpired,
  };

  /// True for a per-viewer `pvp` object (friend stats `lastChallengeData`
  /// since the gateway contract), as opposed to a notification payload.
  static bool isPvpObject(Map<String, dynamic>? raw) {
    if (raw == null || raw.containsKey('type')) {
      return false;
    }
    return PvpRelationState.fromWire(pvpString(raw, 'state')) != null &&
        (raw.containsKey('opponent_id') || raw.containsKey('challenge_id'));
  }

  /// From a game-service `pvp` object (`state`, `opponent_id`, …).
  static PvpRelation? fromPvpObject(Map<String, dynamic> pvp) {
    final state = PvpRelationState.fromWire(pvpString(pvp, 'state'));
    final opponentId = pvpString(pvp, 'opponent_id');
    if (state == null || opponentId == null || opponentId.isEmpty) {
      return null;
    }
    return PvpRelation(
      opponentId: opponentId,
      state: state,
      challengeId: pvpString(pvp, 'challenge_id'),
      sessionId: pvpString(pvp, 'session_id'),
      awaitingName: pvpString(pvp, 'awaiting_name'),
      clock: PvpAnswerClock.fromMap(pvp),
    );
  }

  /// From a PvP event's turn fields, seen by [viewerId].
  ///
  /// Null when the event does not name both participants (legacy payloads)
  /// or [viewerId] is not one of them.
  static PvpRelation? fromEvent(
    Map<String, dynamic> flat, {
    required String viewerId,
    String? type,
  }) {
    final nested = pvpJsonObject(flat, 'pvp');
    if (nested != null) {
      final fromObject = fromPvpObject(nested);
      if (fromObject != null) {
        return fromObject;
      }
    }
    // Names only the opponent: the result was opened on another device.
    if ((type ?? pvpString(flat, 'type')) == GameFcmTypes.challengeResultSeen) {
      final opponentId = pvpString(flat, 'opponent_id') ?? '';
      if (opponentId.isEmpty) {
        return null;
      }
      return PvpRelation(
        opponentId: opponentId,
        state: PvpRelationState.none,
        challengeId: pvpString(flat, 'challenge_id'),
        sessionId: pvpString(flat, 'session_id'),
      );
    }
    final challenger = pvpString(flat, 'challenger_id') ?? '';
    final defender = pvpString(flat, 'defender_id') ?? '';
    if (viewerId.isEmpty || challenger.isEmpty || defender.isEmpty) {
      return null;
    }
    final String opponentId;
    if (viewerId == challenger) {
      opponentId = defender;
    } else if (viewerId == defender) {
      opponentId = challenger;
    } else {
      return null;
    }
    final resolvedType = type ?? pvpString(flat, 'type');
    final phase = pvpString(flat, 'phase');
    // Every PvP push carries the viewer's `state` (turn fields); a finished
    // match says `result_unseen`, which is not "none" — the result still
    // waits to be opened.
    final wire = PvpRelationState.fromWire(pvpString(flat, 'state'));
    final PvpRelationState state;
    if (wire != null) {
      state = wire;
    } else if (_terminalTypes.contains(resolvedType) ||
        phase == 'over' ||
        pvpBool(flat, 'battle_over')) {
      state = PvpRelationState.none;
    } else if (!flat.containsKey('your_turn')) {
      return null;
    } else if (phase == 'pending') {
      state = viewerId == defender
          ? PvpRelationState.challengeReceived
          : PvpRelationState.challengeSent;
    } else {
      state = pvpBool(flat, 'your_turn')
          ? PvpRelationState.yourTurn
          : PvpRelationState.waiting;
    }
    return PvpRelation(
      opponentId: opponentId,
      state: state,
      challengeId: pvpString(flat, 'challenge_id'),
      sessionId: pvpString(flat, 'session_id'),
      awaitingName: pvpString(flat, 'awaiting_name'),
      clock: PvpAnswerClock.fromMap(flat),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PvpRelation &&
      other.opponentId == opponentId &&
      other.state == state &&
      other.challengeId == challengeId &&
      other.sessionId == sessionId &&
      other.awaitingName == awaitingName &&
      other.clock == clock;

  @override
  int get hashCode => Object.hash(
    opponentId,
    state,
    challengeId,
    sessionId,
    awaitingName,
    clock,
  );

  PvpRelation copyWith({
    PvpRelationState? state,
    String? awaitingName,
    PvpAnswerClock? clock,
    bool clearClock = false,
  }) {
    return PvpRelation(
      opponentId: opponentId,
      state: state ?? this.state,
      challengeId: challengeId,
      sessionId: sessionId,
      awaitingName: awaitingName ?? this.awaitingName,
      clock: clearClock ? null : (clock ?? this.clock),
    );
  }
}
