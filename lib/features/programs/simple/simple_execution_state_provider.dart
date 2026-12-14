import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'simple_program_executor.dart';

part 'simple_execution_state_provider.g.dart';

const _sentinel = Object();

/// Execution state for simple program editor
enum SimpleExecutionState { idle, running, completed, error }

/// Execution state data
class SimpleExecutionStateData {
  final SimpleExecutionState state;
  final String? programId;
  final String? error;
  final String? currentlyRunningNodeId;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  const SimpleExecutionStateData({
    required this.state,
    this.programId,
    this.error,
    this.currentlyRunningNodeId,
    this.startedAt,
    this.finishedAt,
  });

  SimpleExecutionStateData copyWith({
    SimpleExecutionState? state,
    String? programId,
    String? error,
    Object? currentlyRunningNodeId = _sentinel,
    DateTime? startedAt,
    DateTime? finishedAt,
  }) {
    return SimpleExecutionStateData(
      state: state ?? this.state,
      programId: programId ?? this.programId,
      error: error ?? this.error,
      currentlyRunningNodeId: currentlyRunningNodeId == _sentinel
          ? this.currentlyRunningNodeId
          : currentlyRunningNodeId as String?,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
    );
  }

  bool get isRunning => state == SimpleExecutionState.running;
  bool get isIdle => state == SimpleExecutionState.idle;
  bool get hasError => state == SimpleExecutionState.error;
  bool get isCompleted => state == SimpleExecutionState.completed;
}

@riverpod
class SimpleExecutionStateNotifier extends _$SimpleExecutionStateNotifier {
  @override
  SimpleExecutionStateData build() {
    return const SimpleExecutionStateData(state: SimpleExecutionState.idle);
  }

  void startExecution(String programId) {
    state = state.copyWith(
      state: SimpleExecutionState.running,
      programId: programId,
      startedAt: DateTime.now(),
      error: null,
      finishedAt: null,
    );
  }

  void completeExecution() {
    state = state.copyWith(
      state: SimpleExecutionState.completed,
      finishedAt: DateTime.now(),
      currentlyRunningNodeId: null,
    );
  }

  void failExecution(String error) {
    state = state.copyWith(
      state: SimpleExecutionState.error,
      error: error,
      finishedAt: DateTime.now(),
      currentlyRunningNodeId: null,
    );
  }

  void resetExecution() {
    state = const SimpleExecutionStateData(state: SimpleExecutionState.idle);
  }

  void stopExecution() {
    // Signal the executor to cancel immediately — it will call completeExecution()
    // from its finally block when the async chain exits.
    ref.read(simpleProgramExecutorProvider).cancelExecution();

    // Also update state now so the UI switches back to idle immediately.
    state = state.copyWith(
      state: SimpleExecutionState.idle,
      finishedAt: DateTime.now(),
      currentlyRunningNodeId: null,
    );
  }

  void setCurrentNode(String? nodeId) {
    state = state.copyWith(currentlyRunningNodeId: nodeId);
  }
}
