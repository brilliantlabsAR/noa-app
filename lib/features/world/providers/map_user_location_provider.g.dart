// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'map_user_location_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Live user position for map recenter (Home/Local follow-user).

@ProviderFor(MapUserLocationNotifier)
final mapUserLocationNotifierProvider = MapUserLocationNotifierProvider._();

/// Live user position for map recenter (Home/Local follow-user).
final class MapUserLocationNotifierProvider
    extends $NotifierProvider<MapUserLocationNotifier, AsyncValue<Position?>> {
  /// Live user position for map recenter (Home/Local follow-user).
  MapUserLocationNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mapUserLocationNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mapUserLocationNotifierHash();

  @$internal
  @override
  MapUserLocationNotifier create() => MapUserLocationNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<Position?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<Position?>>(value),
    );
  }
}

String _$mapUserLocationNotifierHash() =>
    r'a14d48f5e934096de26673b5669efb25e4a32c83';

/// Live user position for map recenter (Home/Local follow-user).

abstract class _$MapUserLocationNotifier
    extends $Notifier<AsyncValue<Position?>> {
  AsyncValue<Position?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<Position?>, AsyncValue<Position?>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<Position?>, AsyncValue<Position?>>,
              AsyncValue<Position?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
