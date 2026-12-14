// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'overlay_layer_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider that manages non-blocking overlay layers for the application.
///
/// This provider handles multiple concurrent overlays using a Set to track
/// which overlay types are currently visible. Overlays are non-blocking and
/// can coexist simultaneously.

@ProviderFor(GlobalOverlayLayer)
final globalOverlayLayerProvider = GlobalOverlayLayerProvider._();

/// Provider that manages non-blocking overlay layers for the application.
///
/// This provider handles multiple concurrent overlays using a Set to track
/// which overlay types are currently visible. Overlays are non-blocking and
/// can coexist simultaneously.
final class GlobalOverlayLayerProvider
    extends $NotifierProvider<GlobalOverlayLayer, Set<OverlayType>> {
  /// Provider that manages non-blocking overlay layers for the application.
  ///
  /// This provider handles multiple concurrent overlays using a Set to track
  /// which overlay types are currently visible. Overlays are non-blocking and
  /// can coexist simultaneously.
  GlobalOverlayLayerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'globalOverlayLayerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$globalOverlayLayerHash();

  @$internal
  @override
  GlobalOverlayLayer create() => GlobalOverlayLayer();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<OverlayType> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<OverlayType>>(value),
    );
  }
}

String _$globalOverlayLayerHash() =>
    r'97f15a2b59cb6581bdd5c41c0636c9b7a6480885';

/// Provider that manages non-blocking overlay layers for the application.
///
/// This provider handles multiple concurrent overlays using a Set to track
/// which overlay types are currently visible. Overlays are non-blocking and
/// can coexist simultaneously.

abstract class _$GlobalOverlayLayer extends $Notifier<Set<OverlayType>> {
  Set<OverlayType> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Set<OverlayType>, Set<OverlayType>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<OverlayType>, Set<OverlayType>>,
              Set<OverlayType>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
