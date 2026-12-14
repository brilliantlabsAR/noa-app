import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_response.dart';

/// Abstract base class for feature-level repositories.
///
/// Each feature's data layer should extend this to get consistent
/// error handling and response parsing.
///
/// Example:
/// ```dart
/// class ProfileRepository extends BaseRepository {
///   ProfileRepository(super.apiClient);
///
///   Future<ApiResponse<Profile>> getProfile() {
///     return apiClient.get('/profile/me', fromJson: Profile.fromJson);
///   }
/// }
/// ```
abstract class BaseRepository {
  final ApiClient apiClient;

  const BaseRepository(this.apiClient);

  /// Parse a paginated response into typed items.
  Future<ApiResponse<ApiPaginatedResponse<T>>> fetchPaginated<T>(
    String path, {
    required T Function(Map<String, dynamic>) fromJson,
    Map<String, dynamic>? queryParameters,
  }) {
    return apiClient.getPaginated<T>(
      path,
      fromJson: fromJson,
      queryParameters: queryParameters,
    );
  }
}
