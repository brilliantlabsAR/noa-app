import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'simple_execution_results_provider.g.dart';

/// Provider to store the results of node executions in the simple editor
@riverpod
class SimpleExecutionResults extends _$SimpleExecutionResults {
  @override
  Map<String, dynamic> build() {
    return {};
  }

  /// Update the result for a specific node
  void updateResult(String nodeId, dynamic result) {
    // print('SimpleExecutionResults: updateResult for $nodeId: keys=${result is Map ? result.keys : "not map"}');
    state = {...state, nodeId: result};
  }

  /// Clear all results
  void clearAll() {
    state = {};
  }

  /// Clear results for a specific node
  void clearForNode(String nodeId) {
    if (state.containsKey(nodeId)) {
      final newState = Map<String, dynamic>.from(state);
      newState.remove(nodeId);
      state = newState;
    }
  }
}

/// Per-node execution result — editors watch only their node, not the full map.
@riverpod
dynamic simpleExecutionResult(Ref ref, String nodeId) {
  return ref.watch(
    simpleExecutionResultsProvider.select((results) => results[nodeId]),
  );
}
