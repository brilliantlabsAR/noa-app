import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/programs/models/program_webhook.dart';

final _log = Logger('ProgramWebhooksRepository');

/// Program-owner webhook URL CRUD (`/api/programs/{id}/webhooks/`).
class ProgramWebhooksRepository {
  ProgramWebhooksRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<List<ProgramWebhook>> listWebhooks(String programId) async {
    final response = await _apiClient.get<dynamic>(
      ApiEndpoints.programWebhooks(programId),
    );
    switch (response) {
      case ApiSuccess(:final data):
        return _rows(data).map(ProgramWebhook.fromJson).toList();
      case ApiError(:final exception):
        _log.warning('List webhooks failed: $exception');
        throw exception;
    }
  }

  Future<ProgramWebhook> createWebhook({
    required String programId,
    required String name,
    required String nodeId,
    required int apiKeyId,
    bool enabled = true,
  }) async {
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programWebhooks(programId),
      data: {
        'name': name,
        'nodeId': nodeId,
        'apiKeyId': apiKeyId,
        'enabled': enabled,
      },
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return ProgramWebhook.fromJson(data);
      case ApiError(:final exception):
        _log.warning('Create webhook failed: $exception');
        throw exception;
    }
  }

  Future<ProgramWebhook> patchWebhook({
    required String programId,
    required String webhookId,
    String? name,
    bool? enabled,
    int? apiKeyId,
  }) async {
    final body = <String, dynamic>{
      'name': ?name,
      'enabled': ?enabled,
      'apiKeyId': ?apiKeyId,
    };
    final response = await _apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.programWebhookDetail(programId, webhookId),
      data: body,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return ProgramWebhook.fromJson(data);
      case ApiError(:final exception):
        _log.warning('Patch webhook failed: $exception');
        throw exception;
    }
  }

  Future<void> deleteWebhook({
    required String programId,
    required String webhookId,
  }) async {
    final response = await _apiClient.delete<dynamic>(
      ApiEndpoints.programWebhookDetail(programId, webhookId),
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        _log.warning('Delete webhook failed: $exception');
        throw exception;
    }
  }

  List<Map<String, dynamic>> _rows(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    }
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final list =
          map['items'] as List<dynamic>? ??
          map['results'] as List<dynamic>? ??
          const [];
      return list
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    }
    return const [];
  }
}

final programWebhooksRepositoryProvider = Provider<ProgramWebhooksRepository>((
  ref,
) {
  return ProgramWebhooksRepository(apiClient: ref.read(apiClientProvider));
});
