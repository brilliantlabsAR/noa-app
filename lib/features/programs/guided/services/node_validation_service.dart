import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/programs/constants/node_validation_strings.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// A single human-readable error with an actionable hint.
class NodeErrorGuidance {
  final String field;
  final String humanMessage;
  final String actionableHint;

  const NodeErrorGuidance({
    required this.field,
    required this.humanMessage,
    required this.actionableHint,
  });
}

class NodeValidationService {
  NodeValidationService._();

  static NodeValidationResult validate(SimpleNode node) {
    final normalized = ProgramConstants.normalizeNodePayload(
      node.type,
      node.config,
    );
    return ProgramConstants.validateNodeConfig(
      normalized.type,
      normalized.config,
    );
  }

  /// Validate every node in [nodes] and return a map keyed by node id.
  static Map<String, NodeValidationResult> validateAll(List<SimpleNode> nodes) {
    final results = <String, NodeValidationResult>{};
    for (final node in nodes) {
      results[node.id] = validate(node);
    }
    return results;
  }

  /// Returns true when all nodes in [nodes] are valid.
  static bool allValid(List<SimpleNode> nodes) {
    for (final node in nodes) {
      if (!validate(node).isValid) {
        return false;
      }
    }
    return true;
  }

  /// Returns the first invalid node in topological order, or null if all valid.
  static SimpleNode? firstInvalid(SimpleGraph graph) {
    final order = graph.topologicalOrder;
    for (final id in order) {
      final node = graph.byId[id];
      if (node == null) {
        continue;
      }
      if (!validate(node).isValid) {
        return node;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Human-readable error mapping
  // ---------------------------------------------------------------------------

  /// Convert a raw validation error string into plain English that a
  /// non-technical user can understand.
  static String humanReadableError(String rawError) {
    // Normalise: strip node id prefix (e.g. "abc123: url is required")
    final cleaned = rawError.contains(':')
        ? rawError.substring(rawError.indexOf(':') + 1).trim()
        : rawError.trim();

    // Field-specific friendly messages
    for (final entry in _fieldMessages.entries) {
      if (cleaned.toLowerCase().contains(entry.key)) {
        return entry.value;
      }
    }

    // Generic fallback
    return NodeValidationStrings.genericError;
  }

  /// Return actionable guidance for a node's first validation error.
  static List<NodeErrorGuidance> getGuidance(SimpleNode node) {
    final result = validate(node);
    if (result.isValid) {
      return [];
    }

    final guidance = <NodeErrorGuidance>[];
    for (final error in result.errors) {
      final field = _extractField(error);
      guidance.add(
        NodeErrorGuidance(
          field: field,
          humanMessage: humanReadableError(error),
          actionableHint: _actionHint(field, node.type),
        ),
      );
    }
    return guidance;
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  static String _extractField(String rawError) {
    // Patterns like "url is required" or "url: must be a valid URL"
    final lower = rawError.toLowerCase();
    for (final field in NodeValidationStrings.fieldMessages.keys) {
      if (lower.contains(field)) {
        return field;
      }
    }
    return NodeValidationStrings.unknownField;
  }

  static String _actionHint(String field, String nodeType) {
    return switch (field) {
      'url' => NodeValidationStrings.hintUrl,
      'targetlang' => NodeValidationStrings.hintTargetLang,
      'prompt' => NodeValidationStrings.hintPrompt,
      'category' => NodeValidationStrings.hintCategory,
      'api_key' || 'apikey' => NodeValidationStrings.hintApiKey,
      'webhook' => NodeValidationStrings.hintWebhook,
      'message' => NodeValidationStrings.hintMessage,
      'text source' || 'textinputpath' => NodeValidationStrings.hintTtsText,
      _ => NodeValidationStrings.genericActionHint,
    };
  }

  // Delegate to the central registry — no duplication.
  static Map<String, String> get _fieldMessages =>
      NodeValidationStrings.fieldMessages;
}
