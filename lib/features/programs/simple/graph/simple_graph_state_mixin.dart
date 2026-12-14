part of 'package:noa/features/programs/simple/simple_graph_provider.dart';

/// Fields shared by [SimpleGraphNotifier] and its part mixins.
mixin _SimpleGraphStateMixin on _$SimpleGraphNotifier {
  // Coordination flags
  bool _isCoordinatedWithQueue = false;

  // Enhanced error handling and monitoring
  int _consecutiveFailures = 0;

  final int _maxConsecutiveFailures = 5;

  final Duration _operationTimeout = const Duration(seconds: 15);

  bool _isDisposed = false;

  final List<String> _errorLog = [];

  DateTime? _lastHealthCheck;

  // Implemented in this class or its other part mixins.
  String get userId;
  void enableQueueCoordination();
  void disableQueueCoordination();
  void resetCoordinationWithRecovery();
  Future<void> moveNodeIntoContainer(
    String nodeId,
    String containerId,
    String branch, {
    int? insertIndex,
  });
  Future<String> addNode({
    required String type,
    String? label,
    Map<String, dynamic>? config,
    bool isSuggestion = false,
    String? suggestionId,
    int? suggestionSequence,
    String? parentId,
    String? containerBranch,
    int? nestingLevel,
  });
  void removeNode(String nodeId);
  void updateNode(
    String nodeId,
    Map<String, dynamic> patch, {
    bool persist = true,
  });
  void _writeLinearEdges();
  List<SimpleNode> get ghostNodes;
  bool _validateProviderState(String operation);
  Future<T> _executeWithTimeout<T>(
    Future<T> Function() operation,
    Duration timeout,
    String operationName,
  );
  void _incrementFailureCount();
  void _resetFailureCount();
  void _logError(String message, dynamic error, Map<String, dynamic> context);
}
