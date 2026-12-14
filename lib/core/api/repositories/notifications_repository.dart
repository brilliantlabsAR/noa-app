import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';

/// In-app notification mutations (`PATCH .../read/`, `DELETE`). Rows normally
/// come from WS / FCM; [listUnread] only recovers saved game invites after an
/// app restart (see `NotificationsList.restoreGameInvites`).
class NotificationsRepository extends BaseRepository {
  NotificationsRepository({required ApiClient apiClient}) : super(apiClient);

  /// `GET /api/notifications/` — newest unread, not-dismissed rows (one page).
  Future<List<Map<String, dynamic>>> listUnread({int pageSize = 30}) async {
    final response = await apiClient.get<dynamic>(
      ApiEndpoints.notifications,
      queryParameters: {'page_size': pageSize},
    );

    switch (response) {
      case ApiSuccess(:final data):
        final rows = data is Map<String, dynamic> ? data['results'] : data;
        if (rows is! List) {
          return const [];
        }
        return rows
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> markAsRead(String notificationId) async {
    final response = await apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.notificationMarkRead(notificationId),
      data: const {},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Tells the server a friend activity alert was opened (push or toast).
  Future<void> reportFriendActivityOpened(String alertId) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.friendActivityOpened(alertId),
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `notify_friend_activity` from the player's notification settings.
  Future<bool> fetchNotifyFriendActivity() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.notificationSettings,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data['notify_friend_activity'] != false;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Saves `notify_friend_activity`; returns the value the server stored.
  Future<bool> setNotifyFriendActivity(bool enabled) async {
    final response = await apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.notificationSettings,
      data: {'notify_friend_activity': enabled},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        final stored = data['notify_friend_activity'];
        return stored is bool ? stored : enabled;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `halo_daily_post` (default true): one public post a day on Halo.
  Future<bool> fetchHaloDailyPost() async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.notificationSettings,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data['halo_daily_post'] != false;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Saves `halo_daily_post`; returns the value the server stored.
  Future<bool> setHaloDailyPost(bool enabled) async {
    final response = await apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.notificationSettings,
      data: {'halo_daily_post': enabled},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        final stored = data['halo_daily_post'];
        return stored is bool ? stored : enabled;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>((
  ref,
) {
  final apiClient = ref.read(apiClientProvider);
  return NotificationsRepository(apiClient: apiClient);
});
