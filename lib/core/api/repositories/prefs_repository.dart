import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/mappers/agent_pref_mapper.dart';
import 'package:noa/models/records/agent.dart';

/// Agent preference catalog from Django (`/api/pref/agents/`).
class PrefsRepository extends BaseRepository {
  PrefsRepository({required ApiClient apiClient}) : super(apiClient);

  Future<List<AgentRecord>> fetchAgents({bool includeInactive = false}) async {
    final response = await apiClient.get<dynamic>(
      ApiEndpoints.prefAgents,
      queryParameters: {'include_inactive': includeInactive},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final rows = _extractRows(data)
          ..sort(
            (a, b) => (a['sort_order'] as num? ?? 0).compareTo(
              b['sort_order'] as num? ?? 0,
            ),
          );
        final agents = <AgentRecord>[];
        for (final row in rows) {
          agents.add(AgentRecord.fromJson(normalizeAgentPrefRow(row)));
        }
        return agents;
      case ApiError(:final exception):
        throw exception;
    }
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
          data['agents'] as List<dynamic>? ??
          data['items'] as List<dynamic>? ??
          data['data'] as List<dynamic>? ??
          const [];
      return list
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    }
    return const [];
  }
}

final prefsRepositoryProvider = Provider<PrefsRepository>((ref) {
  return PrefsRepository(apiClient: ref.read(apiClientProvider));
});
