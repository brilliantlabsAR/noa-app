// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'avatar_poses_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Avatar poses from the poses API.
///
/// Halo currently uses [AvatarPosesResponse.happyBustMediumUrl] only.

@ProviderFor(AvatarPoses)
final avatarPosesProvider = AvatarPosesProvider._();

/// Avatar poses from the poses API.
///
/// Halo currently uses [AvatarPosesResponse.happyBustMediumUrl] only.
final class AvatarPosesProvider
    extends $AsyncNotifierProvider<AvatarPoses, AvatarPosesResponse?> {
  /// Avatar poses from the poses API.
  ///
  /// Halo currently uses [AvatarPosesResponse.happyBustMediumUrl] only.
  AvatarPosesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'avatarPosesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$avatarPosesHash();

  @$internal
  @override
  AvatarPoses create() => AvatarPoses();
}

String _$avatarPosesHash() => r'77bc465a605cb7e15f8e5ea9667d342ab4f3aa2e';

/// Avatar poses from the poses API.
///
/// Halo currently uses [AvatarPosesResponse.happyBustMediumUrl] only.

abstract class _$AvatarPoses extends $AsyncNotifier<AvatarPosesResponse?> {
  FutureOr<AvatarPosesResponse?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<AvatarPosesResponse?>, AvatarPosesResponse?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<AvatarPosesResponse?>,
                AvatarPosesResponse?
              >,
              AsyncValue<AvatarPosesResponse?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
