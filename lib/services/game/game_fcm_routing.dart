import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/game/game_fcm_payload.dart'
    show flattenGameFcmData, gameJobRequestId;

/// Which authoritative GET (or POST+GET) to run after a game FCM / realtime signal.
enum GameFetchTarget { nonCombatPveSession, pvpChallenge, none }

/// Minimal routing fields from a game FCM or inbox payload — not narrative/session content.
///
/// FCM and push notifications mean "the async job finished"; always follow with the
/// appropriate [GameFetchTarget] GET. Future realtime events may send only [eventId]
/// plus [type] to select the fetch target.
class GameFcmRouting {
  const GameFcmRouting({
    this.sessionId,
    this.challengeId,
    this.jobRequestId,
    this.profileSlug,
    this.challengerId,
    this.defenderId,
    this.eventId,
  });

  final String? sessionId;
  final String? challengeId;
  final int? jobRequestId;
  final String? profileSlug;
  final String? challengerId;
  final String? defenderId;

  /// Future: opaque id from realtime bus → maps to [GameFetchTarget] + resource id.
  final String? eventId;

  static GameFcmRouting fromRaw(Map<String, dynamic> raw) {
    final flat = flattenGameFcmData(raw);

    final sessionId = _string(flat['session_id']);
    final challengeId = _string(flat['challenge_id']);

    final jobRequestId = gameJobRequestId(flat);

    final profileSlug = _string(flat['profile_slug']);

    return GameFcmRouting(
      sessionId: sessionId,
      challengeId: challengeId,
      jobRequestId: jobRequestId,
      profileSlug: profileSlug,
      challengerId: _string(flat['challenger_id']),
      defenderId: _string(flat['defender_id']),
      eventId: _string(flat['event_id']),
    );
  }

  /// Legacy minimal payload (prefer [pveGameInboxPayloadFromFcm] for game inbox).
  Map<String, dynamic> toPayloadMap({String? type}) {
    return {
      if (type != null && type.isNotEmpty) 'type': type,
      if (sessionId != null) 'session_id': sessionId,
      if (challengeId != null) 'challenge_id': challengeId,
      if (profileSlug != null) 'profile_slug': profileSlug,
      if (challengerId != null) 'challenger_id': challengerId,
      if (defenderId != null) 'defender_id': defenderId,
      if (jobRequestId != null) 'job_request_id': jobRequestId,
      if (eventId != null) 'event_id': eventId,
    };
  }

  /// GET to run after [fcmType] (completion signal only).
  static GameFetchTarget fetchTargetForFcmType(String? fcmType) {
    switch (fcmType) {
      case GameFcmTypes.nonCombatPveEncounterStarted:
      case GameFcmTypes.nonCombatPveRoundResult:
        return GameFetchTarget.nonCombatPveSession;
      case GameFcmTypes.pvpChallengeAccepted:
      case GameFcmTypes.pvpChallengeDecline:
      case GameFcmTypes.pvpActionComplete:
      case GameFcmTypes.pvpBattleOver:
        return GameFetchTarget.pvpChallenge;
      default:
        return GameFetchTarget.none;
    }
  }

  static String? _string(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }
}
