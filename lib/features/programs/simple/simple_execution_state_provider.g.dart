// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'simple_execution_state_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SimpleExecutionStateNotifier)
final simpleExecutionStateNotifierProvider =
    SimpleExecutionStateNotifierProvider._();

final class SimpleExecutionStateNotifierProvider
    extends
        $NotifierProvider<
          SimpleExecutionStateNotifier,
          SimpleExecutionStateData
        > {
  SimpleExecutionStateNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'simpleExecutionStateNotifierProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$simpleExecutionStateNotifierHash();

  @$internal
  @override
  SimpleExecutionStateNotifier create() => SimpleExecutionStateNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SimpleExecutionStateData value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SimpleExecutionStateData>(value),
    );
  }
}

String _$simpleExecutionStateNotifierHash() =>
    r'c7ca70a8cb818d644df29b014af868e54cdd30c5';

abstract class _$SimpleExecutionStateNotifier
    extends $Notifier<SimpleExecutionStateData> {
  SimpleExecutionStateData build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<SimpleExecutionStateData, SimpleExecutionStateData>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SimpleExecutionStateData, SimpleExecutionStateData>,
              SimpleExecutionStateData,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
