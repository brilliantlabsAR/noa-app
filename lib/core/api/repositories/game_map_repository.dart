import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/constants/realtime_types.dart';

final _log = Logger('GameMapRepository');

/// HTTP enqueue for map Kafka jobs (`POST /api/game/map/*`).
///
/// Used when the realtime socket is not authenticated. 202 means Kafka
/// accepted the request — results still arrive over WebSocket.
class GameMapRepository extends BaseRepository {
  GameMapRepository({required ApiClient apiClient}) : super(apiClient);

  Future<void> enqueueUsersList(Map<String, dynamic> body) {
    return _postQueued(ApiEndpoints.gameMapUsers, body);
  }

  Future<void> enqueueLocation(Map<String, dynamic> body) {
    return _postQueued(ApiEndpoints.gameMapLocation, body);
  }

  Future<void> enqueueActivityFinished(Map<String, dynamic> body) {
    return _postQueued(ApiEndpoints.gameActivityFinished, body);
  }

  Future<void> _postQueued(String path, Map<String, dynamic> body) async {
    _log.fine('POST $path map=${body[RealtimePayloadKeys.map]}');
    final response = await apiClient.post<Map<String, dynamic>>(
      path,
      data: body,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        _ensureQueued(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  void _ensureQueued(Map<String, dynamic> data) {
    final type = data['type']?.toString() ?? '';
    if (type == RealtimeAckTypes.gameEventFailed) {
      final code = data['code']?.toString() ?? 'publish_failed';
      throw ApiException.server(message: code, statusCode: 503);
    }
  }
}

final gameMapRepositoryProvider = Provider<GameMapRepository>((ref) {
  return GameMapRepository(apiClient: ref.read(apiClientProvider));
});
