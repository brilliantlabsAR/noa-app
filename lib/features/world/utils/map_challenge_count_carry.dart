import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/models/friend_search_user.dart';

/// Global faces (build 117+) leave `challengeCount` out for a friend when the
/// game service gave no state. The parser reads that as 0, which would clear
/// the "!"; the friend keeps the last value the phone had instead.
abstract final class MapChallengeCountCarry {
  MapChallengeCountCarry._();

  /// User ids of raw user rows with no `challengeCount`. [clusters] rows
  /// add their `representatives`.
  static Set<String> missingIn({List? users, List? clusters}) {
    final out = <String>{};
    void scan(Iterable rows) {
      for (final row in rows) {
        if (row is! Map ||
            row.containsKey('challengeCount') ||
            row.containsKey('challenge_count')) {
          continue;
        }
        final id = (row['userId'] ?? row['user_id'] ?? row['id'])
            ?.toString()
            .trim();
        if (id != null && id.isNotEmpty) {
          out.add(id);
        }
      }
    }

    scan(users ?? const []);
    for (final cluster in clusters ?? const []) {
      if (cluster is! Map) {
        continue;
      }
      final reps = cluster['representatives'] ?? cluster['users'];
      if (reps is List) {
        scan(reps);
      }
    }
    return out;
  }

  /// Last known counts by user id, from the stored Global users and piles.
  static Map<String, int> known(
    List<FriendSearchUser> users,
    List<MapPresenceCluster> clusters,
  ) {
    return {
      for (final c in clusters)
        for (final u in c.representatives) u.userId: u.challengeCount,
      for (final u in users) u.userId: u.challengeCount,
    };
  }

  /// [users] with the last known count for each id in [missing].
  static List<FriendSearchUser> users(
    List<FriendSearchUser> users,
    Set<String> missing,
    Map<String, int> last,
  ) {
    if (missing.isEmpty) {
      return users;
    }
    return [
      for (final u in users)
        switch (last[u.userId]) {
          final count? when missing.contains(u.userId) => u.withChallengeCount(
            count,
          ),
          _ => u,
        },
    ];
  }

  /// [clusters] with the last known count on each representative in
  /// [missing].
  static List<MapPresenceCluster> clusters(
    List<MapPresenceCluster> clusters,
    Set<String> missing,
    Map<String, int> last,
  ) {
    if (missing.isEmpty) {
      return clusters;
    }
    return [
      for (final c in clusters)
        MapPresenceCluster(
          cellId: c.cellId,
          count: c.count,
          latitude: c.latitude,
          longitude: c.longitude,
          representatives: users(c.representatives, missing, last),
          memberCellIds: c.memberCellIds,
          knownMembers: c.knownMembers,
        ),
    ];
  }
}
