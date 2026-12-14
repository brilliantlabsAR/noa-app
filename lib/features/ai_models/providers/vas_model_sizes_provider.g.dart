// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vas_model_sizes_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Hugging Face–backed download size estimates for login disclosure UI.

@ProviderFor(VasModelSizes)
final vasModelSizesProvider = VasModelSizesProvider._();

/// Hugging Face–backed download size estimates for login disclosure UI.
final class VasModelSizesProvider
    extends $NotifierProvider<VasModelSizes, VasModelSizeState> {
  /// Hugging Face–backed download size estimates for login disclosure UI.
  VasModelSizesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vasModelSizesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vasModelSizesHash();

  @$internal
  @override
  VasModelSizes create() => VasModelSizes();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VasModelSizeState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VasModelSizeState>(value),
    );
  }
}

String _$vasModelSizesHash() => r'0b90c35396b3e230ba7d825ad0a0a6425ed6dbb8';

/// Hugging Face–backed download size estimates for login disclosure UI.

abstract class _$VasModelSizes extends $Notifier<VasModelSizeState> {
  VasModelSizeState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<VasModelSizeState, VasModelSizeState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<VasModelSizeState, VasModelSizeState>,
              VasModelSizeState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
