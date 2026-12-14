// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'simple_graph_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SimpleGraphNotifier)
final simpleGraphNotifierProvider = SimpleGraphNotifierFamily._();

final class SimpleGraphNotifierProvider
    extends $NotifierProvider<SimpleGraphNotifier, SimpleGraph> {
  SimpleGraphNotifierProvider._({
    required SimpleGraphNotifierFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'simpleGraphNotifierProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$simpleGraphNotifierHash();

  @override
  String toString() {
    return r'simpleGraphNotifierProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  SimpleGraphNotifier create() => SimpleGraphNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SimpleGraph value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SimpleGraph>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SimpleGraphNotifierProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$simpleGraphNotifierHash() =>
    r'c0c70f7b9a7731a717939fe8d1a9548b9b8415f5';

final class SimpleGraphNotifierFamily extends $Family
    with
        $ClassFamilyOverride<
          SimpleGraphNotifier,
          SimpleGraph,
          SimpleGraph,
          SimpleGraph,
          String
        > {
  SimpleGraphNotifierFamily._()
    : super(
        retry: null,
        name: r'simpleGraphNotifierProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  SimpleGraphNotifierProvider call(String programId) =>
      SimpleGraphNotifierProvider._(argument: programId, from: this);

  @override
  String toString() => r'simpleGraphNotifierProvider';
}

abstract class _$SimpleGraphNotifier extends $Notifier<SimpleGraph> {
  late final _$args = ref.$arg as String;
  String get programId => _$args;

  SimpleGraph build(String programId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SimpleGraph, SimpleGraph>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SimpleGraph, SimpleGraph>,
              SimpleGraph,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
