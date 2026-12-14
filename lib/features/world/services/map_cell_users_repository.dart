import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('MapCellUsersRepository');

/// One page of `GET /api/game/map/cells/{cellId}/users/`.
class MapCellUsersPage {
  const MapCellUsersPage({
    required this.cellId,
    required this.count,
    required this.users,
    required this.hasNext,
  });

  static const int defaultPageSize = 20;

  final String cellId;

  /// Everyone in the cell, not just this page.
  final int count;
  final List<FriendSearchUser> users;
  final bool hasNext;

  factory MapCellUsersPage.fromJson(Map<String, dynamic> json) {
    final rows = json['results'];
    final users = <FriendSearchUser>[];
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) {
          continue;
        }
        final user = FriendSearchUser.fromJson(row.cast<String, dynamic>());
        if (user.userId.isEmpty || user.isNpc) {
          continue;
        }
        users.add(user);
      }
    }
    final count = json['count'];
    final next = json['next'];
    return MapCellUsersPage(
      cellId: json['cellId']?.toString() ?? '',
      count: count is num ? count.toInt() : users.length,
      users: users,
      hasNext: next != null && next.toString().isNotEmpty,
    );
  }
}

/// The "+N" list behind a Global map pile (build 104+, friends first).
class MapCellUsersRepository extends BaseRepository {
  MapCellUsersRepository({required ApiClient apiClient}) : super(apiClient);

  /// Throws [ApiException]: 400 `invalid_cell_id`, 403
  /// `app_update_required`, 401 when signed out.
  Future<MapCellUsersPage> page(
    String cellId, {
    required int page,
    int pageSize = MapCellUsersPage.defaultPageSize,
  }) async {
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.gameMapCellUsers(cellId),
      queryParameters: {'page': page, 'page_size': pageSize},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return MapCellUsersPage.fromJson(data);
      case ApiError(:final exception):
        _log.info(
          'GET cell users $cellId page=$page failed '
          'status=${exception.statusCode} code=${exception.errorCode}',
        );
        throw exception;
    }
  }
}

final mapCellUsersRepositoryProvider = Provider<MapCellUsersRepository>((ref) {
  return MapCellUsersRepository(apiClient: ref.read(apiClientProvider));
});
