import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/features/shadow/models/shadow_npc.dart';

final _log = Logger('ShadowRepository');

/// Shadow NPC routes under `/api/game/shadow/`. Posts are game jobs (202);
/// the outcome arrives as `shadow_answer_result` / `shadow_name_result` /
/// `shadow_skip_result`.
class ShadowRepository extends BaseRepository {
  ShadowRepository({required ApiClient apiClient}) : super(apiClient);

  /// The waiting shadow, or null when none. Throws on transport errors so
  /// callers can keep what they show.
  Future<ShadowNpc?> fetchCurrent() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.shadowCurrent,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        final shadow = ShadowNpc.fromJson(data['shadow']);
        _log.info(
          'GET shadow/current → ${shadow == null ? 'none' : '${shadow.shadowId} ${shadow.status}'}',
        );
        return shadow;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// The player's free answer (1–1000 chars) with a fresh position: the pin
  /// goes there once named.
  Future<GameEnqueueResponse> answer({
    required String shadowId,
    required String answer,
    double? lat,
    double? long,
  }) {
    final sendLocation = lat != null && long != null;
    _log.info('POST shadow/answer shadow=$shadowId location=$sendLocation');
    return _post(ApiEndpoints.shadowAnswer, {
      'shadow_id': shadowId,
      'answer': answer,
      if (sendLocation) ...{'lat': lat, 'long': long},
    });
  }

  /// Its name (1–24 chars, at most 3 words). lat/long only matter when the
  /// answer came with no position.
  Future<GameEnqueueResponse> name({
    required String shadowId,
    required String name,
    double? lat,
    double? long,
  }) {
    _log.info('POST shadow/name shadow=$shadowId');
    return _post(ApiEndpoints.shadowName, {
      'shadow_id': shadowId,
      'name': name,
      if (lat != null && long != null) ...{'lat': lat, 'long': long},
    });
  }

  /// The player does not want this one; it counts toward the 2 a day.
  Future<GameEnqueueResponse> skip({required String shadowId}) {
    _log.info('POST shadow/skip shadow=$shadowId');
    return _post(ApiEndpoints.shadowSkip, {'shadow_id': shadowId});
  }

  Future<GameEnqueueResponse> _post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final r = await apiClient.post<Map<String, dynamic>>(
      endpoint,
      data: body,
      fromJson: (json) => json,
    );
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
}

final shadowRepositoryProvider = Provider<ShadowRepository>((ref) {
  return ShadowRepository(apiClient: ref.read(apiClientProvider));
});
