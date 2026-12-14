import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/models/api/app_version_check_response.dart';

/// Unauthenticated version-check against the public app endpoint.
class AppUpdateRepository {
  AppUpdateRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Returns parsed response on success; `null` on network/HTTP/parse failure
  /// so callers can fail open.
  Future<AppVersionCheckResponse?> checkVersion({
    required String platform,
    required String currentVersion,
    required int currentBuild,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.appVersionCheck,
        queryParameters: {
          'platform': platform,
          'current_version': currentVersion,
          'build': currentBuild,
        },
      );

      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        return null;
      }

      final data = response.data;
      if (data == null) {
        return null;
      }

      return AppVersionCheckResponse.fromJson(data);
    } on DioException {
      return null;
    } catch (_) {
      return null;
    }
  }
}

final appUpdateRepositoryProvider = Provider<AppUpdateRepository>((ref) {
  final apiClient = ref.read(apiClientProvider);
  return AppUpdateRepository(dio: apiClient.dio);
});
