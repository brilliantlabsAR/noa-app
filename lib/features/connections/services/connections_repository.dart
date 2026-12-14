import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/connections/models/story_connection.dart';

final _log = Logger('ConnectionsRepository');

/// Story connection routes under `/api/game/connections/`.
class ConnectionsRepository extends BaseRepository {
  ConnectionsRepository({required ApiClient apiClient}) : super(apiClient);

  /// The player's connections from the last 30 days, newest first (weaker
  /// ones never push and only show here). Reading the list marks nothing.
  Future<List<StoryConnection>> list() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.gameConnections,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        // A bare list arrives as `items`; an object as `connections`.
        final raw = data['connections'] ?? data['items'] ?? data['results'];
        return [
          if (raw is List)
            for (final row in raw) ?StoryConnection.fromJson(row),
        ];
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// One connection. Opening it marks it read, which is what allows the
  /// player's one message.
  Future<StoryConnection> fetch(String connectionId) async {
    _log.info('GET connection $connectionId');
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.gameConnection(connectionId),
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        final parsed = StoryConnection.fromDetailJson(data);
        if (parsed == null) {
          throw const FormatException('connection without connection_id');
        }
        return parsed;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// The player's one message (≤ 500 chars). Throws [ApiException] with the
  /// server's `errorCode` (e.g. `connection_content_refused`).
  Future<ConnectionMessage> sendMessage({
    required String connectionId,
    required String text,
  }) async {
    _log.info('POST connection message $connectionId');
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.gameConnectionMessage,
      data: {'connection_id': connectionId, 'text': text},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return ConnectionMessage.fromJson(data['message']) ??
            ConnectionMessage(id: '', text: text, channel: 'app');
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final connectionsRepositoryProvider = Provider<ConnectionsRepository>((ref) {
  return ConnectionsRepository(apiClient: ref.read(apiClientProvider));
});
