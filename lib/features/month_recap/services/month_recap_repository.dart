import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/month_recap/models/month_recap.dart';

/// Month recap routes under `/api/game/month/`.
class MonthRecapRepository extends BaseRepository {
  MonthRecapRepository({required ApiClient apiClient}) : super(apiClient);

  /// The newest recap, or null before the first one.
  Future<MonthRecap?> fetchLatest() async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.monthLatest,
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        return MonthRecap.fromJson(data['recap']);
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final monthRecapRepositoryProvider = Provider<MonthRecapRepository>((ref) {
  return MonthRecapRepository(apiClient: ref.read(apiClientProvider));
});
