import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/mappers/profile_patch_mapper.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/user_profile_detail.dart';

final _log = Logger('ProfileRepository');

/// User profile (`GET/PATCH /api/users/me/`, onboarding, delete).
class ProfileRepository extends BaseRepository {
  ProfileRepository({required ApiClient apiClient}) : super(apiClient);

  Future<Map<String, dynamic>>? _fetchCurrentUserInFlight;

  Future<UserProfileDetail> fetchCurrentUser({
    UserProfileDetail? mergeWith,
  }) async {
    final data = await fetchCurrentUserMap();
    return userProfileDetailFromApiJson(data, mergeWith: mergeWith);
  }

  /// Raw profile JSON (used for genesis narrative fields not yet on [UserProfileDetail]).
  Future<Map<String, dynamic>> fetchCurrentUserMap() async {
    final inFlight = _fetchCurrentUserInFlight;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _fetchCurrentUserMap();
    _fetchCurrentUserInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_fetchCurrentUserInFlight, future)) {
        _fetchCurrentUserInFlight = null;
      }
    }
  }

  Future<Map<String, dynamic>> _fetchCurrentUserMap() async {
    _log.info('Fetching current user profile');
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.userProfile,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final unwrapped = unwrapUserProfileApiJson(data);
        if (!userProfileJsonHasIdentity(unwrapped)) {
          throw ApiException.server(message: 'Incomplete user profile');
        }
        return unwrapped;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<UserProfileDetail> patchProfile(Map<String, dynamic> updates) async {
    if (updates.isEmpty) {
      return fetchCurrentUser();
    }

    final body = toProfilePatchBody(updates);
    _log.info('Patching profile: ${body.keys.join(', ')}');

    final response = await apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.userProfile,
      data: body,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return userProfileDetailFromApiJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<UserProfileDetail> patchOnboardingStep(int userOnboardingStep) async {
    _log.info('Patching onboarding step: $userOnboardingStep');

    final response = await apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.userProfileOnboarding,
      data: {'userOnboardingStep': userOnboardingStep},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        if (data.containsKey('user')) {
          return userProfileDetailFromApiJson(
            data['user'] as Map<String, dynamic>,
          );
        }
        return userProfileDetailFromApiJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Sized pose sprites for Halo / encounters (`GET /api/users/me/avatar-poses/`).
  Future<AvatarPosesResponse> fetchAvatarPoses() async {
    _log.info('Fetching avatar poses');
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.userAvatarPoses,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return AvatarPosesResponse.fromJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Today's total usage across every backend service
  /// (`GET /api/users/me/quota/`). Throws [ApiException] on failure.
  Future<Map<String, dynamic>> fetchQuota() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.userQuota,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Today's usage breakdown by area (`GET /api/users/me/usage/today/`).
  /// Throws the [ApiException] on 404 / 503 so the caller can tell them apart.
  Future<Map<String, dynamic>> fetchUsageToday() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.userUsageToday,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Permanently deletes the authenticated user account.
  Future<void> deleteAccount() async {
    _log.info('Deleting user account');
    final response = await apiClient.delete<Map<String, dynamic>>(
      ApiEndpoints.userAccountDelete,
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(apiClient: ref.read(apiClientProvider));
});
