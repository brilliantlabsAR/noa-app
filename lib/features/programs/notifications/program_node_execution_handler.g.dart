// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'program_node_execution_handler.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Completes pending cloud node execution waits from WebSocket
/// (`programNodeExecution` / `program_node_execution`).

@ProviderFor(programNodeExecutionCoordinator)
final programNodeExecutionCoordinatorProvider =
    ProgramNodeExecutionCoordinatorProvider._();

/// Completes pending cloud node execution waits from WebSocket
/// (`programNodeExecution` / `program_node_execution`).

final class ProgramNodeExecutionCoordinatorProvider
    extends
        $FunctionalProvider<
          ProgramNodeExecutionCoordinator,
          ProgramNodeExecutionCoordinator,
          ProgramNodeExecutionCoordinator
        >
    with $Provider<ProgramNodeExecutionCoordinator> {
  /// Completes pending cloud node execution waits from WebSocket
  /// (`programNodeExecution` / `program_node_execution`).
  ProgramNodeExecutionCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'programNodeExecutionCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$programNodeExecutionCoordinatorHash();

  @$internal
  @override
  $ProviderElement<ProgramNodeExecutionCoordinator> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ProgramNodeExecutionCoordinator create(Ref ref) {
    return programNodeExecutionCoordinator(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProgramNodeExecutionCoordinator value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProgramNodeExecutionCoordinator>(
        value,
      ),
    );
  }
}

String _$programNodeExecutionCoordinatorHash() =>
    r'8033cac8f5f2e1bc1b0f97f0063ffd117ff69d77';
