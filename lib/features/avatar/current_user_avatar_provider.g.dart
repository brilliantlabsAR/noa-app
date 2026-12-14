// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_user_avatar_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Legacy Appwrite avatar record (skipped when a CDN URL exists).

@ProviderFor(CurrentUserAvatarNotifier)
final currentUserAvatarNotifierProvider = CurrentUserAvatarNotifierProvider._();

/// Legacy Appwrite avatar record (skipped when a CDN URL exists).
final class CurrentUserAvatarNotifierProvider
    extends $AsyncNotifierProvider<CurrentUserAvatarNotifier, UserAvatar?> {
  /// Legacy Appwrite avatar record (skipped when a CDN URL exists).
  CurrentUserAvatarNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentUserAvatarNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentUserAvatarNotifierHash();

  @$internal
  @override
  CurrentUserAvatarNotifier create() => CurrentUserAvatarNotifier();
}

String _$currentUserAvatarNotifierHash() =>
    r'519a08a2f80ded03834a6e94db3bd8e1226a83d8';

/// Legacy Appwrite avatar record (skipped when a CDN URL exists).

abstract class _$CurrentUserAvatarNotifier extends $AsyncNotifier<UserAvatar?> {
  FutureOr<UserAvatar?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<UserAvatar?>, UserAvatar?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<UserAvatar?>, UserAvatar?>,
              AsyncValue<UserAvatar?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Cached medium avatar bytes.
///
/// Disk + [NoaAvatarCache] under `avatarId@version` (not the signed URL).

@ProviderFor(CachedAvatarBytes)
final cachedAvatarBytesProvider = CachedAvatarBytesProvider._();

/// Cached medium avatar bytes.
///
/// Disk + [NoaAvatarCache] under `avatarId@version` (not the signed URL).
final class CachedAvatarBytesProvider
    extends $AsyncNotifierProvider<CachedAvatarBytes, Uint8List?> {
  /// Cached medium avatar bytes.
  ///
  /// Disk + [NoaAvatarCache] under `avatarId@version` (not the signed URL).
  CachedAvatarBytesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'cachedAvatarBytesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$cachedAvatarBytesHash();

  @$internal
  @override
  CachedAvatarBytes create() => CachedAvatarBytes();
}

String _$cachedAvatarBytesHash() => r'c0eb8a49d12ede048acbe79f46c899f5c32147da';

/// Cached medium avatar bytes.
///
/// Disk + [NoaAvatarCache] under `avatarId@version` (not the signed URL).

abstract class _$CachedAvatarBytes extends $AsyncNotifier<Uint8List?> {
  FutureOr<Uint8List?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<Uint8List?>, Uint8List?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<Uint8List?>, Uint8List?>,
              AsyncValue<Uint8List?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Cached happy-bust bytes from the poses API.

@ProviderFor(CachedHappyBurstAvatarBytes)
final cachedHappyBurstAvatarBytesProvider =
    CachedHappyBurstAvatarBytesProvider._();

/// Cached happy-bust bytes from the poses API.
final class CachedHappyBurstAvatarBytesProvider
    extends $AsyncNotifierProvider<CachedHappyBurstAvatarBytes, Uint8List?> {
  /// Cached happy-bust bytes from the poses API.
  CachedHappyBurstAvatarBytesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'cachedHappyBurstAvatarBytesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$cachedHappyBurstAvatarBytesHash();

  @$internal
  @override
  CachedHappyBurstAvatarBytes create() => CachedHappyBurstAvatarBytes();
}

String _$cachedHappyBurstAvatarBytesHash() =>
    r'778f2176d7dba9fb54b88a3849f5710255ac5f3b';

/// Cached happy-bust bytes from the poses API.

abstract class _$CachedHappyBurstAvatarBytes
    extends $AsyncNotifier<Uint8List?> {
  FutureOr<Uint8List?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<Uint8List?>, Uint8List?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<Uint8List?>, Uint8List?>,
              AsyncValue<Uint8List?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
