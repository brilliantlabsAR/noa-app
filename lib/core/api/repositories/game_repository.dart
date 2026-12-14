import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/game/avatar_influences.dart';
import 'package:noa/models/game/player_npc_summary.dart';

final _log = Logger('GameRepository');

/// Immediate HTTP response from async game enqueue endpoints.
class GameEnqueueResponse {
  final bool success;
  final String message;

  /// Server refusal code on `success: false` (e.g. `question_unavailable`).
  final String? code;

  const GameEnqueueResponse({
    required this.success,
    required this.message,
    this.code,
  });
}

/// Django game REST (non-combat NPC, NPC invite decline, PvP).
class GameRepository extends BaseRepository {
  GameRepository({required ApiClient apiClient}) : super(apiClient);

  Future<GameEnqueueResponse> _parseEnqueue(
    ApiResponse<Map<String, dynamic>> r,
  ) async {
    switch (r) {
      case ApiSuccess(:final data):
        return GameEnqueueResponse(
          success: data['success'] as bool? ?? true,
          message:
              data['message'] as String? ?? data['detail'] as String? ?? 'OK',
          code: data['code'] as String?,
        );
      case ApiError(:final exception):
        throw exception;
    }
  }

  static int? parseInAppNotificationId(String? id) {
    if (id == null) {
      return null;
    }
    final trimmed = id.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return int.tryParse(trimmed);
  }

  static Map<String, dynamic> _postBody(
    Map<String, dynamic> fields, {
    int? inAppNotificationId,
  }) {
    final body = Map<String, dynamic>.from(fields);
    if (inAppNotificationId != null) {
      body['in_app_notification_id'] = inAppNotificationId;
    }
    return body;
  }

  // ── PvE ───────────────────────────────────────────────────────────────────

  /// Turns an NPC invite down (`response: decline`). The route keeps its PvE
  /// name; classic PvC (challenge / accept / move / session) is removed, so
  /// this is the only call left on it.
  Future<GameEnqueueResponse> pveDecline({
    required String profileSlug,
    int? inAppNotificationId,
  }) async {
    _log.info('POST pve respond profile=$profileSlug response=decline');
    final apiResponse = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.pveResponse,
      data: _postBody({
        'profile_slug': profileSlug,
        'response': 'decline',
      }, inAppNotificationId: inAppNotificationId),
      fromJson: (json) => json,
    );
    return _parseEnqueue(apiResponse);
  }

  // ── Non-combat PvE ────────────────────────────────────────────────────────

  Future<GameEnqueueResponse> nonCombatPveStart({
    required String profileSlug,
    int? inAppNotificationId,
    double? lat,
    double? long,
  }) async {
    _log.info(
      'POST non-combat PvE start profile=$profileSlug '
      'location=${lat != null && long != null}',
    );
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.nonCombatPveStart,
      data: _postBody({
        'profile_slug': profileSlug,
        // Where the player stood at the tap. The server checks reach against
        // the pin itself; without it, it falls back to its stored dwell.
        if (lat != null && long != null) ...{'lat': lat, 'long': long},
      }, inAppNotificationId: inAppNotificationId),
      fromJson: (json) => json,
    );
    return _parseEnqueue(response);
  }

  Future<GameEnqueueResponse> nonCombatPveAction({
    required String sessionId,
    required String playerResponse,
    int? inAppNotificationId,
  }) async {
    _log.fine('POST non-combat PvE action session=$sessionId');
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.nonCombatPveAction,
      data: _postBody({
        'session_id': sessionId,
        'player_response': playerResponse,
      }, inAppNotificationId: inAppNotificationId),
      fromJson: (json) => json,
    );
    return _parseEnqueue(response);
  }

  /// The caller's created NPCs, newest first. Throws on failure so the
  /// Attributes page can show a retry.
  Future<List<PlayerNpcSummary>> fetchMyPlayerNpcs() async {
    _log.info('fetchMyPlayerNpcs: GET ${ApiEndpoints.playerNpcMine}');

    try {
      final response = await apiClient.get<Map<String, dynamic>>(
        ApiEndpoints.playerNpcMine,
        fromJson: (json) => json,
      );

      switch (response) {
        case ApiSuccess(:final data):
          final raw = data['npcs'];

          final npcs = [
            if (raw is List)
              for (final item in raw)
                if (item is Map)
                  PlayerNpcSummary.fromJson(item.cast<String, dynamic>()),
          ];
          _log.info('fetchMyPlayerNpcs: ${npcs.length} row(s)');
          for (final npc in npcs) {
            if (npc.generationStatus.toLowerCase() == 'failed') {
              _log.warning(
                'fetchMyPlayerNpcs: "${npc.name}" failed: '
                '${npc.generationError ?? '(no reason)'}',
              );
            }
          }
          return npcs;

        case ApiError(:final exception):
          _log.warning(
            'fetchMyPlayerNpcs: ${ApiEndpoints.playerNpcMine} failed: $exception',
          );
          throw exception;
      }
    } catch (e) {
      _log.warning(
        'fetchMyPlayerNpcs: ${ApiEndpoints.playerNpcMine} failed: $e',
      );
      rethrow;
    }
  }

  /// What shapes the caller's avatar (Attributes). Throws on failure: the
  /// page then hides the section.
  Future<AvatarInfluences> fetchAvatarInfluences() async {
    _log.info('fetchAvatarInfluences: GET ${ApiEndpoints.avatarInfluences}');
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.avatarInfluences,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        final influences = AvatarInfluences.fromJson(data);
        _log.info(
          'fetchAvatarInfluences: ${influences.daily.length} day(s), '
          '${influences.evolutions.length} evolution(s), '
          'hatch=${influences.hatch != null}',
        );
        return influences;
      case ApiError(:final exception):
        _log.warning('fetchAvatarInfluences failed: $exception');
        throw exception;
    }
  }

  /// Deletes one of the caller's created NPCs. Throws on failure so the card
  /// can keep itself open and show the error.
  Future<void> deletePlayerNpc(String npcId) async {
    final path = ApiEndpoints.playerNpcDelete(npcId);
    _log.info('deletePlayerNpc: DELETE $path');
    final response = await apiClient.delete<Map<String, dynamic>>(
      path,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        _log.warning('deletePlayerNpc: $path failed: $exception');
        throw exception;
    }
  }

  /// Poses of a PvP opponent (user id) or an NPC (character id) for the Halo
  /// portrait and ending. Null on any failure — callers fall back to the
  /// standard image; nothing waits on this.
  Future<AvatarPosesResponse?> fetchEntityAvatarPoses({
    required String entityId,
  }) async {
    try {
      final response = await apiClient.get<Map<String, dynamic>>(
        ApiEndpoints.entityAvatarPoses,
        queryParameters: {'id': entityId},
        fromJson: (json) => json,
      );
      switch (response) {
        case ApiSuccess(:final data):
          return AvatarPosesResponse.fromJson(data);
        case ApiError(:final exception):
          _log.fine('entity avatar poses unavailable: $exception');
          return null;
      }
    } catch (e) {
      _log.fine('entity avatar poses failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> getNonCombatPveSession(String sessionId) async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.nonCombatPveSession(sessionId),
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  // ── Genesis ───────────────────────────────────────────────────────────────

  Future<GameEnqueueResponse> genesisInteract({
    required int onboardingStep,
    String? userResponse,
    int? inAppNotificationId,
  }) async {
    _log.info('POST genesis interact step=$onboardingStep');
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.genesisInteract,
      data: _postBody({
        'onboarding_step': onboardingStep,
        if (userResponse != null && userResponse.trim().isNotEmpty)
          'user_response': userResponse.trim(),
      }, inAppNotificationId: inAppNotificationId),
      fromJson: (json) => json,
    );
    return _parseEnqueue(response);
  }

  // ── PvP ───────────────────────────────────────────────────────────────────

  /// Every challenge is a quiz: only the defender is sent; the server writes
  /// the invite.
  Future<Map<String, dynamic>> pvpCreateChallenge({
    required String defenderId,
    int? inAppNotificationId,
  }) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.pvpChallengeCreate,
      data: _postBody({
        'defender_id': defenderId,
      }, inAppNotificationId: inAppNotificationId),
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<GameEnqueueResponse> pvpRespond({
    required String challengeId,
    required String response,
    int? inAppNotificationId,
  }) async {
    final apiResponse = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.pvpChallengeRespond,
      data: _postBody({
        'challenge_id': challengeId,
        'response': response,
      }, inAppNotificationId: inAppNotificationId),
      fromJson: (json) => json,
    );
    return _parseEnqueue(apiResponse);
  }

  Future<Map<String, dynamic>> getOpenState() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.gameOpenState,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<Map<String, dynamic>> getPvpChallenge(String challengeId) async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.pvpChallenge(challengeId),
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `POST /api/game/pvp/challenge/answer/` — one quiz answer. Synchronous:
  /// the response carries the updated quiz fields. A refusal (409) throws;
  /// the caller re-reads the match instead of retrying.
  Future<Map<String, dynamic>> pvpQuizAnswer({
    required String challengeId,
    required String sessionId,
    required int roundNumber,
    required int optionIndex,
    required String clientMoveId,
  }) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.pvpChallengeAnswer,
      data: {
        'challenge_id': challengeId,
        'session_id': sessionId,
        'round_number': roundNumber,
        // Index into the options exactly as served, never the text.
        'option_index': optionIndex,
        'client_move_id': clientMoveId,
      },
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `POST /api/game/pvp/challenge/{id}/seen/` — clears the caller's
  /// `result_unseen` badge for a finished match. Idempotent.
  Future<void> markPvpChallengeSeen(String challengeId) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.pvpChallengeSeen(challengeId),
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final gameRepositoryProvider = Provider<GameRepository>((ref) {
  return GameRepository(apiClient: ref.read(apiClientProvider));
});
