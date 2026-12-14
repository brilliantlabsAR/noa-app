// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'model_registry_notifier.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Centralized registry that owns downloading, initialising, and tracking every
/// on-device ML model.
///
/// ### Usage
///
/// ```dart
/// // Load a model (waits if already loading, no-op if already ready).
/// await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.vad);
///
/// // Read status of a specific model reactively.
/// final status = ref.watch(modelStatusProvider(ModelId.tts));
///
/// // Load multiple models in parallel.
/// await ref.read(modelRegistryProvider.notifier).ensureAllReady([
///   ModelId.vad, ModelId.wakeWord,
/// ]);
/// ```
///
/// ### Adding a model
/// Edit `model_configs.dart` only — no changes needed here.

@ProviderFor(ModelRegistry)
final modelRegistryProvider = ModelRegistryProvider._();

/// Centralized registry that owns downloading, initialising, and tracking every
/// on-device ML model.
///
/// ### Usage
///
/// ```dart
/// // Load a model (waits if already loading, no-op if already ready).
/// await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.vad);
///
/// // Read status of a specific model reactively.
/// final status = ref.watch(modelStatusProvider(ModelId.tts));
///
/// // Load multiple models in parallel.
/// await ref.read(modelRegistryProvider.notifier).ensureAllReady([
///   ModelId.vad, ModelId.wakeWord,
/// ]);
/// ```
///
/// ### Adding a model
/// Edit `model_configs.dart` only — no changes needed here.
final class ModelRegistryProvider
    extends $NotifierProvider<ModelRegistry, ModelRegistryState> {
  /// Centralized registry that owns downloading, initialising, and tracking every
  /// on-device ML model.
  ///
  /// ### Usage
  ///
  /// ```dart
  /// // Load a model (waits if already loading, no-op if already ready).
  /// await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.vad);
  ///
  /// // Read status of a specific model reactively.
  /// final status = ref.watch(modelStatusProvider(ModelId.tts));
  ///
  /// // Load multiple models in parallel.
  /// await ref.read(modelRegistryProvider.notifier).ensureAllReady([
  ///   ModelId.vad, ModelId.wakeWord,
  /// ]);
  /// ```
  ///
  /// ### Adding a model
  /// Edit `model_configs.dart` only — no changes needed here.
  ModelRegistryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modelRegistryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modelRegistryHash();

  @$internal
  @override
  ModelRegistry create() => ModelRegistry();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ModelRegistryState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ModelRegistryState>(value),
    );
  }
}

String _$modelRegistryHash() => r'2c41d2e18da31589d0478c3e8bbd91b204f196d5';

/// Centralized registry that owns downloading, initialising, and tracking every
/// on-device ML model.
///
/// ### Usage
///
/// ```dart
/// // Load a model (waits if already loading, no-op if already ready).
/// await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.vad);
///
/// // Read status of a specific model reactively.
/// final status = ref.watch(modelStatusProvider(ModelId.tts));
///
/// // Load multiple models in parallel.
/// await ref.read(modelRegistryProvider.notifier).ensureAllReady([
///   ModelId.vad, ModelId.wakeWord,
/// ]);
/// ```
///
/// ### Adding a model
/// Edit `model_configs.dart` only — no changes needed here.

abstract class _$ModelRegistry extends $Notifier<ModelRegistryState> {
  ModelRegistryState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ModelRegistryState, ModelRegistryState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ModelRegistryState, ModelRegistryState>,
              ModelRegistryState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Watches the [ModelStatus] for a single [ModelId].
///
/// ```dart
/// final status = ref.watch(modelStatusProvider(ModelId.vad));
/// if (status.isReady) { ... }
/// ```

@ProviderFor(modelStatus)
final modelStatusProvider = ModelStatusFamily._();

/// Watches the [ModelStatus] for a single [ModelId].
///
/// ```dart
/// final status = ref.watch(modelStatusProvider(ModelId.vad));
/// if (status.isReady) { ... }
/// ```

final class ModelStatusProvider
    extends $FunctionalProvider<ModelStatus, ModelStatus, ModelStatus>
    with $Provider<ModelStatus> {
  /// Watches the [ModelStatus] for a single [ModelId].
  ///
  /// ```dart
  /// final status = ref.watch(modelStatusProvider(ModelId.vad));
  /// if (status.isReady) { ... }
  /// ```
  ModelStatusProvider._({
    required ModelStatusFamily super.from,
    required ModelId super.argument,
  }) : super(
         retry: null,
         name: r'modelStatusProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$modelStatusHash();

  @override
  String toString() {
    return r'modelStatusProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<ModelStatus> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ModelStatus create(Ref ref) {
    final argument = this.argument as ModelId;
    return modelStatus(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ModelStatus value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ModelStatus>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ModelStatusProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$modelStatusHash() => r'97fc59a7364e764e4e64e960f59f888d0948c9b4';

/// Watches the [ModelStatus] for a single [ModelId].
///
/// ```dart
/// final status = ref.watch(modelStatusProvider(ModelId.vad));
/// if (status.isReady) { ... }
/// ```

final class ModelStatusFamily extends $Family
    with $FunctionalFamilyOverride<ModelStatus, ModelId> {
  ModelStatusFamily._()
    : super(
        retry: null,
        name: r'modelStatusProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Watches the [ModelStatus] for a single [ModelId].
  ///
  /// ```dart
  /// final status = ref.watch(modelStatusProvider(ModelId.vad));
  /// if (status.isReady) { ... }
  /// ```

  ModelStatusProvider call(ModelId id) =>
      ModelStatusProvider._(argument: id, from: this);

  @override
  String toString() => r'modelStatusProvider';
}
