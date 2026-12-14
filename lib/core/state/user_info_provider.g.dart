// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_info_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Central current-user **identity chrome** (email / name / avatar / id).
///
/// Durable full profile lives in [CachedUserProfileStore] (MMKV). This notifier
/// holds a lean in-memory slice so XP/stats updates do not rebuild settings HUD.
///
/// **Reads:** watch [userInfoProvider] (or the thin selectors below).
/// **Writes:** existing login / restore / `profile.setProfile` / PATCH paths
/// call [UserInfo.applyFromProfile] — do not remove those API calls.

@ProviderFor(UserInfo)
final userInfoProvider = UserInfoProvider._();

/// Central current-user **identity chrome** (email / name / avatar / id).
///
/// Durable full profile lives in [CachedUserProfileStore] (MMKV). This notifier
/// holds a lean in-memory slice so XP/stats updates do not rebuild settings HUD.
///
/// **Reads:** watch [userInfoProvider] (or the thin selectors below).
/// **Writes:** existing login / restore / `profile.setProfile` / PATCH paths
/// call [UserInfo.applyFromProfile] — do not remove those API calls.
final class UserInfoProvider
    extends $NotifierProvider<UserInfo, CachedUserIdentity?> {
  /// Central current-user **identity chrome** (email / name / avatar / id).
  ///
  /// Durable full profile lives in [CachedUserProfileStore] (MMKV). This notifier
  /// holds a lean in-memory slice so XP/stats updates do not rebuild settings HUD.
  ///
  /// **Reads:** watch [userInfoProvider] (or the thin selectors below).
  /// **Writes:** existing login / restore / `profile.setProfile` / PATCH paths
  /// call [UserInfo.applyFromProfile] — do not remove those API calls.
  UserInfoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userInfoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userInfoHash();

  @$internal
  @override
  UserInfo create() => UserInfo();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CachedUserIdentity? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CachedUserIdentity?>(value),
    );
  }
}

String _$userInfoHash() => r'08ce192dab55bbe149305afc889966737734c8cf';

/// Central current-user **identity chrome** (email / name / avatar / id).
///
/// Durable full profile lives in [CachedUserProfileStore] (MMKV). This notifier
/// holds a lean in-memory slice so XP/stats updates do not rebuild settings HUD.
///
/// **Reads:** watch [userInfoProvider] (or the thin selectors below).
/// **Writes:** existing login / restore / `profile.setProfile` / PATCH paths
/// call [UserInfo.applyFromProfile] — do not remove those API calls.

abstract class _$UserInfo extends $Notifier<CachedUserIdentity?> {
  CachedUserIdentity? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<CachedUserIdentity?, CachedUserIdentity?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<CachedUserIdentity?, CachedUserIdentity?>,
              CachedUserIdentity?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Current user id from [userInfoProvider], else null.

@ProviderFor(currentUserId)
final currentUserIdProvider = CurrentUserIdProvider._();

/// Current user id from [userInfoProvider], else null.

final class CurrentUserIdProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// Current user id from [userInfoProvider], else null.
  CurrentUserIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentUserIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentUserIdHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return currentUserId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$currentUserIdHash() => r'035c7c3878932c3b359159281fbc5747e1eeaa30';

/// Display name for chrome (`Player` when empty).

@ProviderFor(currentUserDisplayName)
final currentUserDisplayNameProvider = CurrentUserDisplayNameProvider._();

/// Display name for chrome (`Player` when empty).

final class CurrentUserDisplayNameProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// Display name for chrome (`Player` when empty).
  CurrentUserDisplayNameProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentUserDisplayNameProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentUserDisplayNameHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return currentUserDisplayName(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$currentUserDisplayNameHash() =>
    r'f4f6219e622c595f61e308f92112842b0be0554b';

/// Email for settings / account chrome (may be empty while logged in).

@ProviderFor(currentUserEmail)
final currentUserEmailProvider = CurrentUserEmailProvider._();

/// Email for settings / account chrome (may be empty while logged in).

final class CurrentUserEmailProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// Email for settings / account chrome (may be empty while logged in).
  CurrentUserEmailProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentUserEmailProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentUserEmailHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return currentUserEmail(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$currentUserEmailHash() => r'4a4c0048ce590ed9916dfeb4f7a29f4ee46772f1';

/// Avatar URL for HUD / Halo (null when unset).

@ProviderFor(currentUserAvatarUrl)
final currentUserAvatarUrlProvider = CurrentUserAvatarUrlProvider._();

/// Avatar URL for HUD / Halo (null when unset).

final class CurrentUserAvatarUrlProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// Avatar URL for HUD / Halo (null when unset).
  CurrentUserAvatarUrlProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentUserAvatarUrlProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentUserAvatarUrlHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return currentUserAvatarUrl(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$currentUserAvatarUrlHash() =>
    r'2d721946d445bb00c39af2b4a48557b8d950ec41';
