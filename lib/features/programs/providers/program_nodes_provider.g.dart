// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'program_nodes_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ProgramNodesNotifier)
final programNodesNotifierProvider = ProgramNodesNotifierProvider._();

final class ProgramNodesNotifierProvider
    extends $NotifierProvider<ProgramNodesNotifier, ProgramNodesState> {
  ProgramNodesNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'programNodesNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$programNodesNotifierHash();

  @$internal
  @override
  ProgramNodesNotifier create() => ProgramNodesNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProgramNodesState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProgramNodesState>(value),
    );
  }
}

String _$programNodesNotifierHash() =>
    r'94ecc6da4c9c56b8406071d22cb020b6aeaf2586';

abstract class _$ProgramNodesNotifier extends $Notifier<ProgramNodesState> {
  ProgramNodesState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ProgramNodesState, ProgramNodesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ProgramNodesState, ProgramNodesState>,
              ProgramNodesState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
