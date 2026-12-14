// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'simple_execution_results_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider to store the results of node executions in the simple editor

@ProviderFor(SimpleExecutionResults)
final simpleExecutionResultsProvider = SimpleExecutionResultsProvider._();

/// Provider to store the results of node executions in the simple editor
final class SimpleExecutionResultsProvider
    extends $NotifierProvider<SimpleExecutionResults, Map<String, dynamic>> {
  /// Provider to store the results of node executions in the simple editor
  SimpleExecutionResultsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'simpleExecutionResultsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$simpleExecutionResultsHash();

  @$internal
  @override
  SimpleExecutionResults create() => SimpleExecutionResults();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, dynamic> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, dynamic>>(value),
    );
  }
}

String _$simpleExecutionResultsHash() =>
    r'8a595bc7f6800102291bf40e6a4731af797c7f91';

/// Provider to store the results of node executions in the simple editor

abstract class _$SimpleExecutionResults
    extends $Notifier<Map<String, dynamic>> {
  Map<String, dynamic> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Map<String, dynamic>, Map<String, dynamic>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Map<String, dynamic>, Map<String, dynamic>>,
              Map<String, dynamic>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Per-node execution result — editors watch only their node, not the full map.

@ProviderFor(simpleExecutionResult)
final simpleExecutionResultProvider = SimpleExecutionResultFamily._();

/// Per-node execution result — editors watch only their node, not the full map.

final class SimpleExecutionResultProvider
    extends $FunctionalProvider<dynamic, dynamic, dynamic>
    with $Provider<dynamic> {
  /// Per-node execution result — editors watch only their node, not the full map.
  SimpleExecutionResultProvider._({
    required SimpleExecutionResultFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'simpleExecutionResultProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$simpleExecutionResultHash();

  @override
  String toString() {
    return r'simpleExecutionResultProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<dynamic> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  dynamic create(Ref ref) {
    final argument = this.argument as String;
    return simpleExecutionResult(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(dynamic value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<dynamic>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SimpleExecutionResultProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$simpleExecutionResultHash() =>
    r'c97808a989785b20327f7b78cc80aee66f5f616d';

/// Per-node execution result — editors watch only their node, not the full map.

final class SimpleExecutionResultFamily extends $Family
    with $FunctionalFamilyOverride<dynamic, String> {
  SimpleExecutionResultFamily._()
    : super(
        retry: null,
        name: r'simpleExecutionResultProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Per-node execution result — editors watch only their node, not the full map.

  SimpleExecutionResultProvider call(String nodeId) =>
      SimpleExecutionResultProvider._(argument: nodeId, from: this);

  @override
  String toString() => r'simpleExecutionResultProvider';
}
