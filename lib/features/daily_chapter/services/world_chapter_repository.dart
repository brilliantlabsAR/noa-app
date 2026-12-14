import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/daily_chapter/models/world_chapter.dart';

/// Daily world chapter routes under `/api/game/world/chapters/`.
class WorldChapterRepository extends BaseRepository {
  WorldChapterRepository({required ApiClient apiClient}) : super(apiClient);

  /// The newest [limit] chapters (1–50), newest first.
  Future<List<WorldChapter>> fetchRecent({int limit = 10}) async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.worldChapters,
      queryParameters: {'limit': limit},
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        final raw = data['chapters'] ?? data['items'];
        return [
          if (raw is List)
            for (final row in raw) ?WorldChapter.fromJson(row),
        ];
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// The newest chapter (fresh image link), or null when there is none yet.
  Future<WorldChapter?> fetchLatest() async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.worldChapterLatest,
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        return WorldChapter.fromJson(data['chapter']);
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final worldChapterRepositoryProvider = Provider<WorldChapterRepository>((ref) {
  return WorldChapterRepository(apiClient: ref.read(apiClientProvider));
});
