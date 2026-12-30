import 'package:flutter_riverpod/legacy.dart';
import 'package:noa/features/world/services/friend_relationship_store.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';

/// Lightweight patch map: userId → [FriendRequestStatus] from this session's
/// own actions and the server's friend events, merged into marker builds at
/// paint time. Memory only: after a restart the server's rows and the
/// recovery read are the truth, never a saved copy.
final friendRelationshipOverridesProvider =
    StateProvider<Map<String, FriendRequestStatus>>((ref) {
      ref.keepAlive();
      FriendRelationshipStore.clearLegacyOverrides();
      return const {};
    });

/// Lightweight patch map: userId → pendingChallengeId.
///
/// Written when a PvP challenge arrives. Cleared when accepted/declined/resolved.
/// Merged into viewport markers at paint time.
final friendChallengeOverridesProvider =
    StateProvider.autoDispose<Map<String, String?>>((ref) => {});

/// Builds map markers from a user list + FCM relationship/challenge overrides.
///
/// Presence rows always carry GPS coordinates; rows without them are skipped
/// rather than invented. Same-pin Global stacks are grouped later by
/// [MapCoincidentGroups].
List<FriendLocation> buildFriendLocationsFromUsers(
  List<FriendSearchUser> users, {
  required Map<String, FriendRequestStatus> overrides,
  required Map<String, String?> challengeOverrides,
}) {
  return [
    for (final u in users)
      if (u.latitude != null && u.longitude != null)
        friendLocationFromSearchUser(
          u,
          overrides: overrides,
          challengeOverrides: challengeOverrides,
        ),
  ];
}

/// Build a [FriendLocation] from a presence / search / cluster representative.
///
/// [latitude] / [longitude] override the row's own coordinates (cluster cell).
FriendLocation friendLocationFromSearchUser(
  FriendSearchUser u, {
  double? latitude,
  double? longitude,
  Map<String, FriendRequestStatus>? overrides,
  Map<String, String?>? challengeOverrides,
}) {
  final relationship = overrides?[u.userId] ?? u.relationship;
  final hasChallengeOverride =
      challengeOverrides?.containsKey(u.userId) ?? false;
  final pendingChallengeId = hasChallengeOverride
      ? challengeOverrides![u.userId]
      : null;
  final username = u.username.trim();
  final avatarName = u.avatarName?.trim() ?? '';
  final npcSlug = u.isNpc
      ? (username.isNotEmpty
            ? username
            : (avatarName.isNotEmpty ? avatarName : null))
      : null;
  return FriendLocation(
    userId: u.userId,
    name: u.displayName,
    avatar: u.avatar,
    avatarId: u.avatarId,
    avatarVersion: u.avatarVersion,
    avatarThumb: u.avatarThumb,
    avatarThumbId: u.avatarThumbId,
    pendingShadowId: u.pendingShadowId,
    latitude: latitude ?? u.latitude ?? 0,
    longitude: longitude ?? u.longitude ?? 0,
    isActive: true,
    relationship: relationship,
    pendingChallengeId: pendingChallengeId,
    challengeCount: u.challengeCount,
    hasLivePost: u.hasLivePost,
    isGenesisCompleted: u.isGenesisCompleted,
    genesisOnboardingStep: u.genesisOnboardingStep,
    friendRequestId: u.friendRequestId,
    growth: u.growth,
    rank: u.rank,
    wins: u.wins,
    losses: u.losses,
    isNpc: u.isNpc,
    isUserCreatedNpc: u.isUserCreatedNpc,
    npcCreatorId: u.npcCreatorId,
    profileSlug: npcSlug,
  );
}
