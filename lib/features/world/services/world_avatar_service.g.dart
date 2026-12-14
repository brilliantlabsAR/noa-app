// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'world_avatar_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(worldAvatarService)
final worldAvatarServiceProvider = WorldAvatarServiceProvider._();

final class WorldAvatarServiceProvider
    extends
        $FunctionalProvider<
          WorldAvatarService,
          WorldAvatarService,
          WorldAvatarService
        >
    with $Provider<WorldAvatarService> {
  WorldAvatarServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'worldAvatarServiceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$worldAvatarServiceHash();

  @$internal
  @override
  $ProviderElement<WorldAvatarService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  WorldAvatarService create(Ref ref) {
    return worldAvatarService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorldAvatarService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorldAvatarService>(value),
    );
  }
}

String _$worldAvatarServiceHash() =>
    r'732ff47418a863ecf1a8b78e693d22db7f9b8e74';
