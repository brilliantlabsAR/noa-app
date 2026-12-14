import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';

/// Hide the opponent NPC / PvP user from map + Home rings while a match runs.
abstract final class EncounterMapHideRules {
  EncounterMapHideRules._();

  /// Canonical lower-case keys from encounter state.
  static Set<String> keysFrom({
    String? pvpOpponentId,
    String? pveProfileSlug,
    String? opponentName,
  }) {
    final keys = <String>{};
    void add(String? raw) {
      final t = raw?.trim().toLowerCase();
      if (t == null || t.isEmpty) {
        return;
      }
      keys.add(t);
    }

    add(pvpOpponentId);
    add(pveProfileSlug);
    final name = opponentName?.trim();
    if (name != null && name.isNotEmpty) {
      add(name);
      add(name.toLowerCase().replaceAll(' ', '_'));
    }
    return keys;
  }

  static bool matchesUser({
    required Set<String> keys,
    required String userId,
    String? name,
    String? username,
    String? avatarName,
  }) {
    if (keys.isEmpty) {
      return false;
    }
    for (final key in keys) {
      if (userId.trim().toLowerCase() == key) {
        return true;
      }
      final u = username?.trim().toLowerCase();
      if (u != null && u.isNotEmpty && u == key) {
        return true;
      }
      final a = avatarName?.trim().toLowerCase();
      if (a != null && a.isNotEmpty && a == key) {
        return true;
      }
      final n = name?.trim().toLowerCase();
      if (n != null && n.isNotEmpty && n == key) {
        return true;
      }
    }
    return false;
  }

  static bool matchesFriend(FriendLocation friend, Set<String> keys) {
    return matchesUser(keys: keys, userId: friend.userId, name: friend.name);
  }

  static bool matchesSearchUser(FriendSearchUser user, Set<String> keys) {
    return matchesUser(
      keys: keys,
      userId: user.userId,
      name: user.name,
      username: user.username,
      avatarName: user.avatarName,
    );
  }

  static List<FriendLocation> filterFriends(
    List<FriendLocation> friends,
    Set<String> keys,
  ) {
    if (keys.isEmpty) {
      return friends;
    }
    return friends
        .where((f) => !matchesFriend(f, keys))
        .toList(growable: false);
  }

  /// Drop hidden reps; keep cluster if others remain or count stays useful.
  static List<MapPresenceCluster> filterClusters(
    List<MapPresenceCluster> clusters,
    Set<String> keys,
  ) {
    if (keys.isEmpty) {
      return clusters;
    }
    final out = <MapPresenceCluster>[];
    for (final c in clusters) {
      final reps = [
        for (final u in c.representatives)
          if (!matchesSearchUser(u, keys)) u,
      ];
      if (reps.isEmpty && c.representatives.isNotEmpty) {
        // Entire visible fan was the opponent — omit marker.
        continue;
      }
      if (reps.length == c.representatives.length) {
        out.add(c);
        continue;
      }
      out.add(
        MapPresenceCluster(
          cellId: c.cellId,
          count: (c.count - (c.representatives.length - reps.length))
              .clamp(reps.length, c.count)
              .toInt(),
          latitude: c.latitude,
          longitude: c.longitude,
          representatives: reps,
        ),
      );
    }
    return out;
  }
}
