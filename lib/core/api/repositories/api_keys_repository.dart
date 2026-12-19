import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/programs/models/personal_api_key.dart';
import 'package:noa/models/api_key.dart';

/// User API keys for program integrations (`/api/user/api-keys/`).
class ApiKeysRepository extends BaseRepository {
  ApiKeysRepository({required ApiClient apiClient}) : super(apiClient);

  Future<ApiKey?> fetchActiveKey() async {
    final response = await apiClient.get<dynamic>(
      ApiEndpoints.userApiKeys,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final rows = _extractRows(data);
        for (final row in rows) {
          final active = row['active'] as bool? ?? true;
          if (active) {
            return _parseKey(row);
          }
        }
        return null;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<ApiKey> createKey() async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.userApiKeys,
      data: const {},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return _parseKey(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> deleteKey(String keyId) async {
    final response = await apiClient.delete<Map<String, dynamic>>(
      ApiEndpoints.userApiKeyDetail(keyId),
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Current named-key contract: `{id, name, prefix, createdAt, lastUsedAt}`.
  Future<List<PersonalApiKey>> listNamedKeys() async {
    final response = await apiClient.get<dynamic>(
      ApiEndpoints.userApiKeys,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return _extractRows(data).map(PersonalApiKey.fromJson).toList();
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Creates a named key. Full [PersonalApiKey.apiKey] is returned only here.
  Future<PersonalApiKey> createNamedKey({required String name}) async {
    final trimmed = name.trim();
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.userApiKeys,
      data: {'name': trimmed.isEmpty ? 'Mini-app webhook' : trimmed},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return PersonalApiKey.fromJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Gives key [id] new secret text and returns it once in
  /// [PersonalApiKey.apiKey]; the old text stops working at once. Same id,
  /// so webhooks on the key keep working; no new key counts toward the limit.
  /// 404 `api_key_not_found` when the key is not the user's or is revoked.
  Future<PersonalApiKey> rotateKey(int id) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.userApiKeyRotate(id.toString()),
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return PersonalApiKey.fromJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  ApiKey _parseKey(Map<String, dynamic> json) {
    return ApiKey.fromJson({
      r'$id': json['id'] ?? json[r'$id'] ?? '',
      'apiKey': json['apiKey'] ?? '',
      'userId': json['userId'] ?? '',
      'active': json['active'] ?? true,
      'hits': json['hits'] ?? 0,
      'lastUsed': json['lastUsed'],
      r'$createdAt': json['createdAt'],
      r'$updatedAt': json['updatedAt'],
    });
  }

  List<Map<String, dynamic>> _extractRows(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    }
    if (data is Map<String, dynamic>) {
      final list =
          data['results'] as List<dynamic>? ??
          data['items'] as List<dynamic>? ??
          data['keys'] as List<dynamic>? ??
          const [];
      return list
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    }
    return const [];
  }
}

final apiKeysRepositoryProvider = Provider<ApiKeysRepository>((ref) {
  return ApiKeysRepository(apiClient: ref.read(apiClientProvider));
});
