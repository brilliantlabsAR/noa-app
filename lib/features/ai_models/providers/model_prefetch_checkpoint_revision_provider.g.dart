// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'model_prefetch_checkpoint_revision_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Bumped when disk prefetch checkpoints change so [modelPrefetchUiProvider]
/// rebuilds without watching [modelPrefetchCoordinatorProvider] (avoids
/// circular invalidation from the coordinator loop).

@ProviderFor(ModelPrefetchCheckpointRevision)
final modelPrefetchCheckpointRevisionProvider =
    ModelPrefetchCheckpointRevisionProvider._();

/// Bumped when disk prefetch checkpoints change so [modelPrefetchUiProvider]
/// rebuilds without watching [modelPrefetchCoordinatorProvider] (avoids
/// circular invalidation from the coordinator loop).
final class ModelPrefetchCheckpointRevisionProvider
    extends $NotifierProvider<ModelPrefetchCheckpointRevision, int> {
  /// Bumped when disk prefetch checkpoints change so [modelPrefetchUiProvider]
  /// rebuilds without watching [modelPrefetchCoordinatorProvider] (avoids
  /// circular invalidation from the coordinator loop).
  ModelPrefetchCheckpointRevisionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modelPrefetchCheckpointRevisionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modelPrefetchCheckpointRevisionHash();

  @$internal
  @override
  ModelPrefetchCheckpointRevision create() => ModelPrefetchCheckpointRevision();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$modelPrefetchCheckpointRevisionHash() =>
    r'e2546b7c6f6c680b84c9aaceae43b0d3e31a5bc3';

/// Bumped when disk prefetch checkpoints change so [modelPrefetchUiProvider]
/// rebuilds without watching [modelPrefetchCoordinatorProvider] (avoids
/// circular invalidation from the coordinator loop).

abstract class _$ModelPrefetchCheckpointRevision extends $Notifier<int> {
  int build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<int, int>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<int, int>,
              int,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
