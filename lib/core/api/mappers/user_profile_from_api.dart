import 'package:noa/models/api/user_profile_detail.dart';

/// Nested wrappers used by some `/users/me/` and PATCH responses.
const _nestedProfileKeys = ['user', 'data', 'profile'];

/// True when JSON has a user id or email (not an empty/timeout body).
bool userProfileJsonHasIdentity(Map<String, dynamic> json) {
  final id = json['userId'] ?? json['user_id'] ?? json['id'];
  if (id != null && id.toString().trim().isNotEmpty) {
    return true;
  }
  final email = json['email'];
  return email != null && email.toString().trim().isNotEmpty;
}

/// True when a parsed profile is usable (not Freezed defaults from `{}`).
bool userProfileDetailHasIdentity(UserProfileDetail profile) {
  return profile.userId.trim().isNotEmpty || profile.email.trim().isNotEmpty;
}

/// Unwraps `{ user: { ... } }` when the top-level map has no identity fields.
Map<String, dynamic> unwrapUserProfileApiJson(Map<String, dynamic> json) {
  if (userProfileJsonHasIdentity(json)) {
    return json;
  }
  for (final key in _nestedProfileKeys) {
    final nested = json[key];
    if (nested is Map) {
      final map = Map<String, dynamic>.from(nested);
      if (userProfileJsonHasIdentity(map)) {
        return map;
      }
    }
  }
  return json;
}

T _keepIfAbsent<T>(
  Map<String, dynamic> json,
  String key,
  T incoming,
  T cached,
) {
  return json.containsKey(key) ? incoming : cached;
}

/// Builds [UserProfileDetail] from API JSON.
///
/// Slow/empty payloads omit fields; Freezed then defaults `isUserOnboarded` to
/// false and `plan` to `free`. When [mergeWith] is set, omitted keys keep the
/// cached values so splash cannot rewind onboarding or fake a tier change.
UserProfileDetail userProfileDetailFromApiJson(
  Map<String, dynamic> json, {
  UserProfileDetail? mergeWith,
}) {
  final unwrapped = unwrapUserProfileApiJson(json);
  if (mergeWith != null && !userProfileJsonHasIdentity(unwrapped)) {
    return mergeWith;
  }

  final result = UserProfileDetail.fromJson(unwrapped);
  if (mergeWith == null) {
    return result;
  }

  return result.copyWith(
    userId: result.userId.trim().isNotEmpty ? result.userId : mergeWith.userId,
    email: result.email.trim().isNotEmpty ? result.email : mergeWith.email,
    isUserOnboarded:
        mergeWith.isUserOnboarded ||
        _keepIfAbsent(
          unwrapped,
          'isUserOnboarded',
          result.isUserOnboarded,
          mergeWith.isUserOnboarded,
        ),
    isGenesisCompleted:
        mergeWith.isGenesisCompleted ||
        _keepIfAbsent(
          unwrapped,
          'isGenesisCompleted',
          result.isGenesisCompleted,
          mergeWith.isGenesisCompleted,
        ),
    userOnboardingStep: _keepIfAbsent(
      unwrapped,
      'userOnboardingStep',
      result.userOnboardingStep,
      mergeWith.userOnboardingStep,
    ),
    plan: _keepIfAbsent(unwrapped, 'plan', result.plan, mergeWith.plan),
    planExpiry: _keepIfAbsent(
      unwrapped,
      'planExpiry',
      result.planExpiry,
      mergeWith.planExpiry,
    ),
    level: _keepIfAbsent(unwrapped, 'level', result.level, mergeWith.level),
    characterBio: _keepIfAbsent(
      unwrapped,
      'character_bio',
      result.characterBio,
      _keepIfAbsent(
        unwrapped,
        'characterBio',
        result.characterBio,
        mergeWith.characterBio,
      ),
    ),
    growth: _keepIfAbsent(unwrapped, 'growth', result.growth, mergeWith.growth),
    growthPointsToNextLevel: _keepIfAbsent(
      unwrapped,
      'growthPointsToNextLevel',
      result.growthPointsToNextLevel,
      mergeWith.growthPointsToNextLevel,
    ),
    rank: _keepIfAbsent(unwrapped, 'rank', result.rank, mergeWith.rank),
  );
}

/// Keeps character bio / growth when a PATCH response omits them.
///
/// [isUserOnboarded] and [isGenesisCompleted] are monotonic: a completed
/// tutorial or hatch is never rewound by a partial `/users/me/` payload that
/// defaulted those flags to false.
UserProfileDetail mergeProfileDetail(
  UserProfileDetail previous,
  UserProfileDetail next,
) {
  return next.copyWith(
    isUserOnboarded: previous.isUserOnboarded || next.isUserOnboarded,
    isGenesisCompleted: previous.isGenesisCompleted || next.isGenesisCompleted,
    characterBio: next.characterBio.trim().isNotEmpty
        ? next.characterBio
        : previous.characterBio,
    growth: next.growth ?? previous.growth,
    growthPointsToNextLevel:
        next.growthPointsToNextLevel ?? previous.growthPointsToNextLevel,
    rank: next.rank ?? previous.rank,
    avatarImages: next.avatarImages ?? previous.avatarImages,
    userId: next.userId.trim().isNotEmpty ? next.userId : previous.userId,
    email: next.email.trim().isNotEmpty ? next.email : previous.email,
    plan: next.plan.trim().isNotEmpty ? next.plan : previous.plan,
  );
}
