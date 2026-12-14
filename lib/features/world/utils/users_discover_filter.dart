import 'package:noa/models/friend_search_user.dart';

/// Applies FCM / optimistic relationship patches before map search filtering.
List<FriendSearchUser> applyDiscoverRelationshipOverrides(
  List<FriendSearchUser> users,
  Map<String, FriendRequestStatus> overrides,
) {
  if (overrides.isEmpty) {
    return users;
  }
  return users
      .map((u) {
        final override = overrides[u.userId];
        if (override == null) {
          return u;
        }
        return u.withRelationship(override);
      })
      .toList(growable: false);
}

/// Client-side filter for the cached `GET /api/users/` list.
List<FriendSearchUser> filterUsersDiscover(
  List<FriendSearchUser> users,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) {
    return users;
  }

  // Name only: the server searches `name` and username now carries it.
  return users.where((u) => u.displayName.toLowerCase().contains(q)).toList();
}
