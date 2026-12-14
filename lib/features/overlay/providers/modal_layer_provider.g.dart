// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'modal_layer_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider for managing blocking modals with priority enforcement

@ProviderFor(ModalLayer)
final modalLayerProvider = ModalLayerProvider._();

/// Provider for managing blocking modals with priority enforcement
final class ModalLayerProvider
    extends $NotifierProvider<ModalLayer, ModalLayerState> {
  /// Provider for managing blocking modals with priority enforcement
  ModalLayerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modalLayerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modalLayerHash();

  @$internal
  @override
  ModalLayer create() => ModalLayer();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ModalLayerState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ModalLayerState>(value),
    );
  }
}

String _$modalLayerHash() => r'b2920318e6d16c0168438918f1f7c5da413c10ca';

/// Provider for managing blocking modals with priority enforcement

abstract class _$ModalLayer extends $Notifier<ModalLayerState> {
  ModalLayerState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ModalLayerState, ModalLayerState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ModalLayerState, ModalLayerState>,
              ModalLayerState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
