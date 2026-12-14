import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/world/services/profile_detail_cache.dart';
import 'package:noa/models/user_wave.dart';

final _log = Logger('UserWaveRepository');

/// A "says hi" wave at any player, friend or not.
class UserWaveRepository extends BaseRepository {
  UserWaveRepository({required ApiClient apiClient}) : super(apiClient);

  /// Throws [ApiException]: 429 `wave_too_soon` (already waved; wait),
  /// 403 (one side blocked the other), 404 (unknown player).
  Future<UserWaveState> wave(String userId) async {
    _log.fine('POST wave');
    try {
      final response = await apiClient.post<Map<String, dynamic>>(
        ApiEndpoints.gameUserWave(userId),
        data: const <String, dynamic>{},
        fromJson: (json) => json,
      );
      switch (response) {
        case ApiSuccess(:final data):
          final inner = data['data'];
          return UserWaveState.afterWave(
            inner is Map ? inner.cast<String, dynamic>() : data,
          );
        case ApiError(:final exception):
          _log.info(
            'wave failed status=${exception.statusCode} '
            'code=${exception.errorCode}',
          );
          throw exception;
      }
    } finally {
      // Whatever the answer, a saved card for this player (even one read
      // while this was in flight) no longer has the right wave state.
      ProfileDetailCache.invalidate(userId);
    }
  }
}

final userWaveRepositoryProvider = Provider<UserWaveRepository>((ref) {
  return UserWaveRepository(apiClient: ref.read(apiClientProvider));
});
