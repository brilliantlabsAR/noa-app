import 'package:noa/models/friend_search_user.dart';

/// Parses paginated user discovery / friend list payloads from Django REST.
({List<FriendSearchUser> users, String? cursor}) parseUserSearchPage(
  dynamic data,
) {
  final List<dynamic> rawList;
  String? cursor;

  if (data is List) {
    rawList = data;
  } else if (data is Map<String, dynamic>) {
    rawList =
        data['users'] as List<dynamic>? ??
        data['results'] as List<dynamic>? ??
        data['items'] as List<dynamic>? ??
        const [];
    cursor =
        data['cursor'] as String? ??
        data['next_cursor'] as String? ??
        (data['next'] is String ? data['next'] as String : null);
  } else {
    rawList = const [];
  }

  final users = rawList
      .whereType<Map>()
      .map((row) => FriendSearchUser.fromJson(row.cast<String, dynamic>()))
      .where((u) => u.userId.isNotEmpty)
      .toList(growable: false);

  return (users: users, cursor: cursor);
}

/// Parses `GET /api/users/{userId}/` (flat user object or `{user: ...}` wrapper).
FriendSearchUser parseDiscoverUserJson(dynamic data) {
  if (data is Map) {
    final map = data.cast<String, dynamic>();
    final nested = map['user'] ?? map['result'] ?? map['data'];
    if (nested is Map) {
      final user = nested.cast<String, dynamic>();
      // `wave` is about the viewer, so it may sit beside the user object.
      if (user['wave'] == null && map['wave'] != null) {
        return FriendSearchUser.fromJson({...user, 'wave': map['wave']});
      }
      return FriendSearchUser.fromJson(user);
    }
    return FriendSearchUser.fromJson(map);
  }
  throw const FormatException(
    'Expected user object from GET /api/users/{{id}}/',
  );
}
