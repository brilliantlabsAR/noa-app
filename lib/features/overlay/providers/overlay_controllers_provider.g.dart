// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'overlay_controllers_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider that manages OverlayPortalController instances for the two overlay layers

@ProviderFor(OverlayControllers)
final overlayControllersProvider = OverlayControllersProvider._();

/// Provider that manages OverlayPortalController instances for the two overlay layers
final class OverlayControllersProvider
    extends $NotifierProvider<OverlayControllers, OverlayControllersState> {
  /// Provider that manages OverlayPortalController instances for the two overlay layers
  OverlayControllersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'overlayControllersProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$overlayControllersHash();

  @$internal
  @override
  OverlayControllers create() => OverlayControllers();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OverlayControllersState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OverlayControllersState>(value),
    );
  }
}

String _$overlayControllersHash() =>
    r'6bec3e9d7fb8bfd1e6f366eee5f9044662e298ed';

/// Provider that manages OverlayPortalController instances for the two overlay layers

abstract class _$OverlayControllers extends $Notifier<OverlayControllersState> {
  OverlayControllersState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<OverlayControllersState, OverlayControllersState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OverlayControllersState, OverlayControllersState>,
              OverlayControllersState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Provider for the non-blocking overlays layer controller

@ProviderFor(overlayController)
final overlayControllerProvider = OverlayControllerProvider._();

/// Provider for the non-blocking overlays layer controller

final class OverlayControllerProvider
    extends
        $FunctionalProvider<
          OverlayPortalController,
          OverlayPortalController,
          OverlayPortalController
        >
    with $Provider<OverlayPortalController> {
  /// Provider for the non-blocking overlays layer controller
  OverlayControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'overlayControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$overlayControllerHash();

  @$internal
  @override
  $ProviderElement<OverlayPortalController> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  OverlayPortalController create(Ref ref) {
    return overlayController(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OverlayPortalController value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OverlayPortalController>(value),
    );
  }
}

String _$overlayControllerHash() => r'a4b685b4649a454062e07b42efe5085557f279d5';

/// Provider for the blocking modals layer controller

@ProviderFor(modalController)
final modalControllerProvider = ModalControllerProvider._();

/// Provider for the blocking modals layer controller

final class ModalControllerProvider
    extends
        $FunctionalProvider<
          OverlayPortalController,
          OverlayPortalController,
          OverlayPortalController
        >
    with $Provider<OverlayPortalController> {
  /// Provider for the blocking modals layer controller
  ModalControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modalControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modalControllerHash();

  @$internal
  @override
  $ProviderElement<OverlayPortalController> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  OverlayPortalController create(Ref ref) {
    return modalController(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OverlayPortalController value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OverlayPortalController>(value),
    );
  }
}

String _$modalControllerHash() => r'b15af33172d3afaabf1792868cee0adfc1372ebb';
