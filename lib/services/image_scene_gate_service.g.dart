// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'image_scene_gate_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// MobileCLIP scene gate + Embedding Gemma caption embedding, on iOS and
/// Android devices that can run the VLM ([ImageSceneGateCapability]).
///
/// What runs follows the [VlmPipelineTier] (default `captionClipGemma`).
/// [prepareForConnect] loads the models the tier needs; the gate and embed
/// paths also load them on first use.

@ProviderFor(ImageSceneGateService)
final imageSceneGateServiceProvider = ImageSceneGateServiceProvider._();

/// MobileCLIP scene gate + Embedding Gemma caption embedding, on iOS and
/// Android devices that can run the VLM ([ImageSceneGateCapability]).
///
/// What runs follows the [VlmPipelineTier] (default `captionClipGemma`).
/// [prepareForConnect] loads the models the tier needs; the gate and embed
/// paths also load them on first use.
final class ImageSceneGateServiceProvider
    extends $NotifierProvider<ImageSceneGateService, ImageSceneGateSnapshot> {
  /// MobileCLIP scene gate + Embedding Gemma caption embedding, on iOS and
  /// Android devices that can run the VLM ([ImageSceneGateCapability]).
  ///
  /// What runs follows the [VlmPipelineTier] (default `captionClipGemma`).
  /// [prepareForConnect] loads the models the tier needs; the gate and embed
  /// paths also load them on first use.
  ImageSceneGateServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'imageSceneGateServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$imageSceneGateServiceHash();

  @$internal
  @override
  ImageSceneGateService create() => ImageSceneGateService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImageSceneGateSnapshot value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImageSceneGateSnapshot>(value),
    );
  }
}

String _$imageSceneGateServiceHash() =>
    r'49f642eea751530a81f8dbde8000edc4aaf02d7d';

/// MobileCLIP scene gate + Embedding Gemma caption embedding, on iOS and
/// Android devices that can run the VLM ([ImageSceneGateCapability]).
///
/// What runs follows the [VlmPipelineTier] (default `captionClipGemma`).
/// [prepareForConnect] loads the models the tier needs; the gate and embed
/// paths also load them on first use.

abstract class _$ImageSceneGateService
    extends $Notifier<ImageSceneGateSnapshot> {
  ImageSceneGateSnapshot build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<ImageSceneGateSnapshot, ImageSceneGateSnapshot>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ImageSceneGateSnapshot, ImageSceneGateSnapshot>,
              ImageSceneGateSnapshot,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
