// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'model_prefetch_running_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Drives UI rebuilds when the prefetch loop starts or stops.

@ProviderFor(ModelPrefetchRunning)
final modelPrefetchRunningProvider = ModelPrefetchRunningProvider._();

/// Drives UI rebuilds when the prefetch loop starts or stops.
final class ModelPrefetchRunningProvider
    extends $NotifierProvider<ModelPrefetchRunning, bool> {
  /// Drives UI rebuilds when the prefetch loop starts or stops.
  ModelPrefetchRunningProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modelPrefetchRunningProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modelPrefetchRunningHash();

  @$internal
  @override
  ModelPrefetchRunning create() => ModelPrefetchRunning();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$modelPrefetchRunningHash() =>
    r'b900e364c25046d78c33f949cf7b5b1fa733f94c';

/// Drives UI rebuilds when the prefetch loop starts or stops.

abstract class _$ModelPrefetchRunning extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
