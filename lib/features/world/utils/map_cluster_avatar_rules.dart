import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/models/friend_search_user.dart';

/// Cluster layout helpers (size ladder, inject, slot cap).
///
/// Reps come from backend; we only cap/order and optionally inject search.
abstract final class MapClusterAvatarRules {
  MapClusterAvatarRules._();

  /// Largest → smallest for drawing (index 0 = biggest).
  ///
  /// Backend owns representative composition; client only caps/orders/injects.
  static List<FriendSearchUser> visibleAvatars({
    required MapPresenceCluster cluster,
    String? selectedUserId,
    FriendSearchUser? injectSelected,
    int maxSlots = MapClusterConstants.maxVisibleAvatars,
  }) {
    final byId = <String, FriendSearchUser>{};
    for (final u in cluster.representatives) {
      if (u.isNpc || u.userId.isEmpty) {
        continue;
      }
      byId[u.userId] = u;
    }

    final inject = injectSelected;
    if (inject != null && inject.userId.isNotEmpty && !inject.isNpc) {
      byId[inject.userId] = inject;
    }

    if (byId.isEmpty) {
      return const [];
    }

    final slots = maxSlots.clamp(1, MapClusterConstants.maxVisibleAvatars);

    // Keep backend representative order.
    final pickedIds = <String>[];
    for (final u in cluster.representatives) {
      if (pickedIds.length >= slots) {
        break;
      }
      if (u.isNpc || u.userId.isEmpty) {
        continue;
      }
      if (pickedIds.contains(u.userId)) {
        continue;
      }
      pickedIds.add(u.userId);
    }

    // Selected / search inject: include even when not among reps (temp +1).
    final forceId = (inject != null && inject.userId.isNotEmpty)
        ? inject.userId
        : selectedUserId?.trim();
    if (forceId != null &&
        forceId.isNotEmpty &&
        byId.containsKey(forceId) &&
        !pickedIds.contains(forceId)) {
      if (pickedIds.length >= slots) {
        pickedIds.removeLast();
      }
      pickedIds.add(forceId);
    }

    final visible = [
      for (final id in pickedIds)
        if (byId[id] != null) byId[id]!,
    ];

    // Selected/injected first (largest); else bump best rank for size ladder.
    visible.sort((a, b) {
      if (forceId != null && forceId.isNotEmpty) {
        if (a.userId == forceId && b.userId != forceId) {
          return -1;
        }
        if (b.userId == forceId && a.userId != forceId) {
          return 1;
        }
      }
      return _compareRank(a.rank, b.rank);
    });

    return visible;
  }

  /// Lower rank number wins (1 = top). Nulls last.
  static int _compareRank(int? a, int? b) {
    if (a == null && b == null) {
      return 0;
    }
    if (a == null) {
      return 1;
    }
    if (b == null) {
      return -1;
    }
    return a.compareTo(b);
  }

  /// Faces per tier: solo 1, any pile up to
  /// [MapClusterConstants.maxVisibleAvatars]. The server picks how many
  /// representatives a pile gets (1, 2, 3–5 → 3, 6–20 → 4, 21+ → 5 on
  /// build 104+), so every one it sends is drawn; a pile merged on the phone
  /// shows as many as it holds.
  static int maxVisibleForTier(MapClusterTier tier) {
    switch (tier) {
      case MapClusterTier.solo:
        return 1;
      case MapClusterTier.pair:
      case MapClusterTier.city:
      case MapClusterTier.hub:
        return MapClusterConstants.maxVisibleAvatars;
    }
  }

  /// Scale for avatar at [index] within [visible] (0 = largest).
  static double sizeScaleForIndex(int index, int visibleCount) {
    if (visibleCount <= 1) {
      return 1.0;
    }
    const scales = MapClusterConstants.avatarSizeScales;
    if (index < 0) {
      return scales.last;
    }
    if (index >= scales.length) {
      return scales.last;
    }
    return scales[index];
  }
}
