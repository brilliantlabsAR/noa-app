import 'package:noa/models/friend_search_user.dart';

/// Max rows the user search lists show.
const int userSearchResultLimit = 20;

/// Match tier for [query] against a user's name (case-insensitive; the
/// server searches `name` only, 2026-10-07): 0 = starts with, 1 = contains,
/// 2 = no local match.
int userSearchMatchTier(FriendSearchUser user, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) {
    return 0;
  }
  final name = user.displayName.toLowerCase();
  if (name.startsWith(q)) {
    return 0;
  }
  if (name.contains(q)) {
    return 1;
  }
  return 2;
}

int _compareAlphabetical(FriendSearchUser a, FriendSearchUser b) {
  final byName = a.displayName.toLowerCase().compareTo(
    b.displayName.toLowerCase(),
  );
  if (byName != 0) {
    return byName;
  }
  // Names are not unique; the id keeps the order stable.
  return a.userId.compareTo(b.userId);
}

/// Sorts [users]: starts-with first, then contains, then the rest (server
/// matches on fields we do not see), each tier alphabetical.
List<FriendSearchUser> rankUsersByQuery(
  List<FriendSearchUser> users,
  String query,
) {
  final tiers = <String, int>{
    for (final u in users) u.userId: userSearchMatchTier(u, query),
  };
  final sorted = [...users];
  sorted.sort((a, b) {
    final byTier = tiers[a.userId]!.compareTo(tiers[b.userId]!);
    if (byTier != 0) {
      return byTier;
    }
    return _compareAlphabetical(a, b);
  });
  return sorted;
}

/// Local friend filter: keeps friends whose name contains
/// [query], ranked starts-with first. Empty query returns [friends] as-is.
List<FriendSearchUser> filterFriendsByQuery(
  List<FriendSearchUser> friends,
  String query,
) {
  if (query.trim().isEmpty) {
    return friends;
  }
  final matches = [
    for (final f in friends)
      if (userSearchMatchTier(f, query) < 2) f,
  ];
  return rankUsersByQuery(matches, query);
}

/// Friends first, then server results not already listed (by userId), ranked
/// starts-with first. Capped at [limit].
List<FriendSearchUser> mergeFriendAndServerResults({
  required List<FriendSearchUser> friendMatches,
  required List<FriendSearchUser> serverUsers,
  required String query,
  int limit = userSearchResultLimit,
}) {
  final seen = <String>{for (final f in friendMatches) f.userId};
  final others = <FriendSearchUser>[];
  for (final u in serverUsers) {
    if (seen.add(u.userId)) {
      others.add(u);
    }
  }
  return [
    ...friendMatches,
    ...rankUsersByQuery(others, query),
  ].take(limit).toList(growable: false);
}
