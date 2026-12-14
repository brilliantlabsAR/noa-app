/// Structured graph validation result for pre-run and publish flows.
class GraphValidationIssue {
  final String nodeId;
  final int stepIndex;
  final String field;
  final String message;
  final String suggestion;

  const GraphValidationIssue({
    required this.nodeId,
    required this.stepIndex,
    required this.field,
    required this.message,
    required this.suggestion,
  });

  String get displayMessage {
    final step = stepIndex >= 0 ? 'Step ${stepIndex + 1}' : 'Step ?';
    return '$step · $message';
  }

  String get fullMessage => '$displayMessage\n$suggestion';
}
