import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/models/friend_search_user.dart';

/// Visual pattern derived from cluster [count] (rules chart tiers).
enum MapClusterTier {
  /// 1 user — solo (usually arrives in `users`, not clusters).
  solo,

  /// 2–50 users — pair / small group.
  pair,

  /// 51–100 users — city cluster.
  city,

  /// 100+ users — major hub.
  hub,
}

extension MapClusterTierX on MapClusterTier {
  static MapClusterTier fromCount(int count) {
    if (count <= 1) {
      return MapClusterTier.solo;
    }
    if (count <= MapClusterConstants.pairMaxCount) {
      return MapClusterTier.pair;
    }
    if (count <= MapClusterConstants.cityMaxCount) {
      return MapClusterTier.city;
    }
    return MapClusterTier.hub;
  }
}

/// One global viewport cluster from `global_map_users.clusters`.
class MapPresenceCluster {
  final String cellId;
  final int count;
  final double latitude;
  final double longitude;
  final List<FriendSearchUser> representatives;

  /// Server cells a phone-merged pile was built from (empty = just
  /// [cellId]). The "+N" list pages through each of them.
  final List<String> memberCellIds;

  /// Everyone the phone knows is in a merged pile (solos and server
  /// representatives, not capped like [representatives]).
  final List<FriendSearchUser> knownMembers;

  const MapPresenceCluster({
    required this.cellId,
    required this.count,
    required this.latitude,
    required this.longitude,
    this.representatives = const [],
    this.memberCellIds = const [],
    this.knownMembers = const [],
  });

  MapClusterTier get tier => MapClusterTierX.fromCount(count);

  /// Server cells whose people are in this pile. A pile made only of solos
  /// has none: its [knownMembers] are everyone.
  List<String> get serverCellIds {
    if (memberCellIds.isNotEmpty) {
      return memberCellIds;
    }
    return cellId.startsWith(syntheticCellPrefix) ? const [] : [cellId];
  }

  /// [cellId] prefix of a pile the phone made from solos only.
  static const String syntheticCellPrefix = 'coincident_';

  factory MapPresenceCluster.fromJson(Map<String, dynamic> json) {
    final center = json['center'];
    double lat = 0;
    double lng = 0;
    if (center is Map) {
      lat =
          (center['latitude'] as num?)?.toDouble() ??
          (center['lat'] as num?)?.toDouble() ??
          0;
      lng =
          (center['longitude'] as num?)?.toDouble() ??
          (center['long'] as num?)?.toDouble() ??
          (center['lng'] as num?)?.toDouble() ??
          0;
    } else {
      lat = (json['latitude'] as num?)?.toDouble() ?? 0;
      lng = (json['longitude'] as num?)?.toDouble() ?? 0;
    }

    final repsRaw = json['representatives'] ?? json['users'];
    final reps = <FriendSearchUser>[];
    if (repsRaw is List) {
      for (final row in repsRaw) {
        if (row is! Map) {
          continue;
        }
        final user = FriendSearchUser.fromJson(row.cast<String, dynamic>());
        if (user.userId.isEmpty || user.isNpc) {
          continue;
        }
        reps.add(user);
      }
    }

    final countRaw = json['count'];
    final count = countRaw is num ? countRaw.toInt() : reps.length;

    final cellId =
        (json['cellId'] as String?)?.trim() ??
        '${lat.toStringAsFixed(4)}_${lng.toStringAsFixed(4)}';

    return MapPresenceCluster(
      cellId: cellId,
      count: count < 0 ? 0 : count,
      latitude: lat,
      longitude: lng,
      representatives: reps,
    );
  }

  Map<String, dynamic> toJson() => {
    'cellId': cellId,
    'count': count,
    'center': {'latitude': latitude, 'longitude': longitude},
    'representatives': [for (final u in representatives) u.toPresenceJson()],
  };

  bool containsUser(String userId) {
    return representatives.any((u) => u.userId == userId);
  }
}
