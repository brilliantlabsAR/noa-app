import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/core/storage/cached_user_profile_store.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';

// Memoized MMKV read — decoding the profile JSON on every dependent rebuild
// is wasted work. Keyed by current user id so login/logout/account switch
// always re-reads.
UserProfileDetail? _memoCachedProfile;
String? _memoUserKey;
bool _memoPrimed = false;

UserProfileDetail? _readCachedProfileMemoized(String? currentUserId) {
  if (_memoPrimed && _memoUserKey == currentUserId) {
    return _memoCachedProfile;
  }
  _memoCachedProfile = CachedUserProfileStore.read();
  _memoUserKey = currentUserId;
  _memoPrimed = true;
  return _memoCachedProfile;
}

bool _belongsToCurrentUser(String profileUserId, String? currentUserId) {
  if (currentUserId == null || currentUserId.isEmpty) {
    // Logged out (or identity not hydrated yet) — never trust a profile.
    return false;
  }
  // Legacy caches may miss userId; identity match is enforced at write time.
  if (profileUserId.isEmpty) {
    return true;
  }
  return profileUserId == currentUserId;
}

/// Pure gate resolution — [readCachedProfile] is injected so unit tests never
/// touch the MMKV-backed store.
///
/// Every candidate is guarded by [currentUserId] so an A→B account switch can
/// never expose User A's hatched portrait to User B.
UserProfileDetail? resolveHatchedGateProfile({
  required String? currentUserId,
  required UserProfileDetail? liveProfile,
  required UserProfileDetail? Function() readCachedProfile,
  required CachedUserIdentity? identity,
}) {
  if (liveProfile != null &&
      _belongsToCurrentUser(liveProfile.userId, currentUserId)) {
    return liveProfile;
  }
  final cached = readCachedProfile();
  if (cached != null && _belongsToCurrentUser(cached.userId, currentUserId)) {
    return cached;
  }
  if (identity == null || identity.userId != currentUserId) {
    return null;
  }
  if (!cachedPortraitLooksNamedHatched(
    avatarUrl: identity.avatarUrl,
    avatarName: identity.resolvedNamedPortraitName,
    isUserOnboarded: identity.isUserOnboarded,
  )) {
    return null;
  }
  return identity.toMinimalProfile();
}

/// Profile used to decide embryo vs hatched portrait.
///
/// [profileProvider] is a Future, so the first frame is null even when MMKV
/// already has a named returning user. Read cache / identity synchronously.
UserProfileDetail? readHatchedGateProfile(Ref ref) {
  final currentUserId = ref.watch(currentUserIdProvider);
  return resolveHatchedGateProfile(
    currentUserId: currentUserId,
    liveProfile: ref.watch(profileProvider).value,
    readCachedProfile: () => _readCachedProfileMemoized(currentUserId),
    identity: ref.watch(userInfoProvider),
  );
}

final hatchedGateProfileProvider = Provider<UserProfileDetail?>((ref) {
  return readHatchedGateProfile(ref);
});
