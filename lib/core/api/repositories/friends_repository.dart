import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/mappers/friend_api_mapper.dart';
import 'package:noa/core/api/mappers/friend_stats_mapper.dart';
import 'package:noa/models/api/friend_stats_detail.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('FriendsRepository');

/// User discovery, friend actions, and location.
class FriendsRepository extends BaseRepository {
  FriendsRepository({required ApiClient apiClient}) : super(apiClient);

  /// `GET /api/game/users/search/?query=` — no discover-list fallback.
  Future<List<FriendSearchUser>> searchGameUsers(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      return const [];
    }
    _log.fine('Searching game users query="$trimmed"');

    final response = await apiClient.get<dynamic>(
      ApiEndpoints.gameUsersSearch,
      queryParameters: {'query': trimmed},
    );
    switch (response) {
      case ApiSuccess(:final data):
        return parseUserSearchPage(data).users;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// One user by id (`GET /api/users/{userId}/`).
  Future<FriendSearchUser> fetchDiscoverUser(String userId) async {
    _log.fine('Fetching discover user $userId');
    final response = await apiClient.get<dynamic>(
      ApiEndpoints.userDiscover(userId),
    );

    switch (response) {
      case ApiSuccess(:final data):
        return parseDiscoverUserJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<String> sendFriendRequest(String receiverId) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.friendsRequest,
      data: {'receiverId': receiverId, 'receiver_id': receiverId},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data['requestId']?.toString() ??
            data['request_id']?.toString() ??
            data['id']?.toString() ??
            '';
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> respondToFriendRequest(
    String requestId, {
    required bool accept,
  }) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.friendsRequestRespond(requestId),
      data: {'action': accept ? 'accept' : 'reject', 'accept': accept},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> acceptFriendRequest(String requestId) {
    return respondToFriendRequest(requestId, accept: true);
  }

  Future<void> rejectFriendRequest(String requestId) {
    return respondToFriendRequest(requestId, accept: false);
  }

  /// Sender withdraws a pending request (sender only; both users get
  /// `friend_request_cancelled`).
  Future<void> cancelFriendRequest(String requestId) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.friendsRequestRespond(requestId),
      data: {'action': 'cancel'},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<FriendStatsDetail> fetchFriendStats(String friendId) async {
    _log.fine('Fetching friend stats for $friendId');
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.friendStats(friendId),
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return friendStatsDetailFromJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// The caller's accepted friends (`GET /api/friends/`, all of them: no
  /// `page_size` → one unpaginated page).
  Future<List<FriendSearchUser>> fetchFriends() async {
    final response = await apiClient.get<dynamic>(ApiEndpoints.friendsList);
    switch (response) {
      case ApiSuccess(:final data):
        return parseUserSearchPage(data).users;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Pending friend requests (both directions) and blocked users from
  /// `GET /api/friends/?include=pending_requests,blocked_users`. A backend
  /// without the lists returns them empty.
  Future<FriendExtrasResult> fetchFriendExtras() async {
    final response = await apiClient.get<dynamic>(
      ApiEndpoints.friendsList,
      queryParameters: const {'include': 'pending_requests,blocked_users'},
    );
    switch (response) {
      case ApiSuccess(:final data):
        return parseFriendExtras(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> friendAction({
    required String userId,
    required String action,
    String? reason,
  }) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.friendsAction(userId),
      data: {
        'action': action,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> updateLocation(double latitude, double longitude) async {
    final response = await apiClient.put<Map<String, dynamic>>(
      ApiEndpoints.userLocation,
      data: {'latitude': latitude, 'longitude': longitude},
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final friendsRepositoryProvider = Provider<FriendsRepository>((ref) {
  return FriendsRepository(apiClient: ref.read(apiClientProvider));
});

/// Friend requests waiting on either side, and users the caller blocked.
class FriendExtrasResult {
  const FriendExtrasResult({
    this.received = const [],
    this.sent = const [],
    this.blocked = const [],
  });

  final List<FriendSearchUser> received;
  final List<FriendSearchUser> sent;
  final List<FriendSearchUser> blocked;
}

FriendExtrasResult parseFriendExtras(Object? data) {
  if (data is! Map) {
    return const FriendExtrasResult();
  }
  List<FriendSearchUser> rows(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    return [
      for (final item in raw)
        if (item is Map)
          FriendSearchUser.fromJson(Map<String, dynamic>.from(item)),
    ].where((u) => u.userId.isNotEmpty).toList(growable: false);
  }

  final pending = rows(data['pending_requests']);
  return FriendExtrasResult(
    received: [
      for (final u in pending)
        if (u.relationship == FriendRequestStatus.pendingReceived) u,
    ],
    sent: [
      for (final u in pending)
        if (u.relationship == FriendRequestStatus.pendingSent) u,
    ],
    blocked: rows(data['blocked_users']),
  );
}
