// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Authenticated user id — central [userInfoProvider], then session fallback.
///
/// Prefer watching [currentUserIdProvider] / [userInfoProvider] for new code.

@ProviderFor(userId)
final userIdProvider = UserIdProvider._();

/// Authenticated user id — central [userInfoProvider], then session fallback.
///
/// Prefer watching [currentUserIdProvider] / [userInfoProvider] for new code.

final class UserIdProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// Authenticated user id — central [userInfoProvider], then session fallback.
  ///
  /// Prefer watching [currentUserIdProvider] / [userInfoProvider] for new code.
  UserIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userIdHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return userId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$userIdHash() => r'd2a187db9344822f28fa559207425c2d63fad7c7';

/// Re-export: display name lives on [currentUserDisplayNameProvider] in
/// `user_info_provider.dart` (MMKV-backed, equality-gated).
/// Single source of truth for `GET /api/users/me/` ([UserProfileDetail]).
///
/// Cold start: hydrates **full** profile from [CachedUserProfileStore] (MMKV).
/// Write: [ProfileManager] (PATCH) or [Profile.setProfile] after login / restore
/// — MMKV updated only when the payload actually changes.

@ProviderFor(Profile)
final profileProvider = ProfileProvider._();

/// Re-export: display name lives on [currentUserDisplayNameProvider] in
/// `user_info_provider.dart` (MMKV-backed, equality-gated).
/// Single source of truth for `GET /api/users/me/` ([UserProfileDetail]).
///
/// Cold start: hydrates **full** profile from [CachedUserProfileStore] (MMKV).
/// Write: [ProfileManager] (PATCH) or [Profile.setProfile] after login / restore
/// — MMKV updated only when the payload actually changes.
final class ProfileProvider
    extends $AsyncNotifierProvider<Profile, UserProfileDetail?> {
  /// Re-export: display name lives on [currentUserDisplayNameProvider] in
  /// `user_info_provider.dart` (MMKV-backed, equality-gated).
  /// Single source of truth for `GET /api/users/me/` ([UserProfileDetail]).
  ///
  /// Cold start: hydrates **full** profile from [CachedUserProfileStore] (MMKV).
  /// Write: [ProfileManager] (PATCH) or [Profile.setProfile] after login / restore
  /// — MMKV updated only when the payload actually changes.
  ProfileProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'profileProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$profileHash();

  @$internal
  @override
  Profile create() => Profile();
}

String _$profileHash() => r'7f2c74f8a038c9c7c7622462544b7773d2b9d64b';

/// Re-export: display name lives on [currentUserDisplayNameProvider] in
/// `user_info_provider.dart` (MMKV-backed, equality-gated).
/// Single source of truth for `GET /api/users/me/` ([UserProfileDetail]).
///
/// Cold start: hydrates **full** profile from [CachedUserProfileStore] (MMKV).
/// Write: [ProfileManager] (PATCH) or [Profile.setProfile] after login / restore
/// — MMKV updated only when the payload actually changes.

abstract class _$Profile extends $AsyncNotifier<UserProfileDetail?> {
  FutureOr<UserProfileDetail?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<UserProfileDetail?>, UserProfileDetail?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<UserProfileDetail?>, UserProfileDetail?>,
              AsyncValue<UserProfileDetail?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Profile PATCH / onboarding / delete — updates [profileProvider] after each call.

@ProviderFor(ProfileManager)
final profileManagerProvider = ProfileManagerProvider._();

/// Profile PATCH / onboarding / delete — updates [profileProvider] after each call.
final class ProfileManagerProvider
    extends $NotifierProvider<ProfileManager, void> {
  /// Profile PATCH / onboarding / delete — updates [profileProvider] after each call.
  ProfileManagerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'profileManagerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$profileManagerHash();

  @$internal
  @override
  ProfileManager create() => ProfileManager();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$profileManagerHash() => r'edcc30b64954619e39255e077e0a55a044f470e5';

/// Profile PATCH / onboarding / delete — updates [profileProvider] after each call.

abstract class _$ProfileManager extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
