import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/game_repository.dart';

/// Provider for game session APIs (PvE/PvP/genesis enqueue only).
final gameGatewayServiceProvider = Provider<GameGatewayService>((ref) {
  return GameGatewayService(ref.watch(gameRepositoryProvider));
});

class GameGatewayException implements Exception {
  final String message;
  final int? statusCode;
  final String? responseBody;

  const GameGatewayException(
    this.message, {
    this.statusCode,
    this.responseBody,
  });

  @override
  String toString() {
    final status = statusCode != null ? ' (HTTP $statusCode)' : '';
    return 'GameGatewayException$status: $message';
  }
}

/// Facade for `/api/game/*` endpoints. XP/level: use profile only.
class GameGatewayService {
  final GameRepository _gameRepository;

  const GameGatewayService(this._gameRepository);

  /// Turns an NPC invite down. Classic PvC (challenge / accept / move) is
  /// removed — NPC encounters are non-combat only.
  Future<Map<String, dynamic>> declineNpcInvite({
    required String profileSlug,
    int? inAppNotificationId,
  }) async {
    final r = await _gameRepository.pveDecline(
      profileSlug: profileSlug,
      inAppNotificationId: inAppNotificationId,
    );
    return {'success': r.success, 'message': r.message};
  }

  Future<Map<String, dynamic>> submitNonCombatPveAction({
    required String sessionId,
    required String playerResponse,
    int? inAppNotificationId,
  }) async {
    final r = await _gameRepository.nonCombatPveAction(
      sessionId: sessionId,
      playerResponse: playerResponse,
      inAppNotificationId: inAppNotificationId,
    );
    return {'success': r.success, 'message': r.message, 'sessionId': sessionId};
  }

  Future<Map<String, dynamic>> getNonCombatPveSession(String sessionId) async {
    return _gameRepository.getNonCombatPveSession(sessionId);
  }

  Future<Map<String, dynamic>> createPvpChallenge({
    required String defenderId,
  }) {
    return _gameRepository.pvpCreateChallenge(defenderId: defenderId);
  }

  Future<Map<String, dynamic>> respondPvpChallenge({
    required String challengeId,
    required String response,
    int? inAppNotificationId,
  }) async {
    final r = await _gameRepository.pvpRespond(
      challengeId: challengeId,
      response: response,
      inAppNotificationId: inAppNotificationId,
    );
    return {
      'success': r.success,
      'message': r.message,
      'ok': r.success,
      'challengeId': challengeId,
    };
  }

  /// PvP authoritative state — always `GET /api/game/pvp/challenge/{id}/`.
  Future<Map<String, dynamic>> getPvpChallengeById({
    required String challengeId,
  }) {
    return _gameRepository.getPvpChallenge(challengeId);
  }

  Future<Map<String, dynamic>> submitPvpQuizAnswer({
    required String challengeId,
    required String sessionId,
    required int roundNumber,
    required int optionIndex,
    required String clientMoveId,
  }) {
    return _gameRepository.pvpQuizAnswer(
      challengeId: challengeId,
      sessionId: sessionId,
      roundNumber: roundNumber,
      optionIndex: optionIndex,
      clientMoveId: clientMoveId,
    );
  }
}
