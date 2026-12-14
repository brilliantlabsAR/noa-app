// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'map_zoom_level_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(MapZoomLevelNotifier)
final mapZoomLevelNotifierProvider = MapZoomLevelNotifierProvider._();

final class MapZoomLevelNotifierProvider
    extends $NotifierProvider<MapZoomLevelNotifier, MapZoomLevel> {
  MapZoomLevelNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mapZoomLevelNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mapZoomLevelNotifierHash();

  @$internal
  @override
  MapZoomLevelNotifier create() => MapZoomLevelNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MapZoomLevel value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MapZoomLevel>(value),
    );
  }
}

String _$mapZoomLevelNotifierHash() =>
    r'4c74a6756b4a8fa15e36bd1ca6e1b65c590cf037';

abstract class _$MapZoomLevelNotifier extends $Notifier<MapZoomLevel> {
  MapZoomLevel build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MapZoomLevel, MapZoomLevel>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MapZoomLevel, MapZoomLevel>,
              MapZoomLevel,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
