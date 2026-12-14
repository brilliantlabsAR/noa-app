part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Template, expression and context variable resolution.
extension on SimpleProgramExecutor {
  /// Scans every string config value for `{{expression}}` patterns and resolves
  /// them against [executionResults] and [context].
  ///
  /// Resolution order for `expression`:
  ///  1. Direct key in [context] or [executionResults].
  ///  2. Dot-notation: `nodeLabel.key` – finds the most-recent result whose
  ///     node label starts with `nodeLabel` (case-insensitive) and reads `key`.
  SimpleNode _applyTemplates(
    SimpleNode node,
    SimpleGraph graph,
    Map<String, dynamic> executionResults,
    Map<String, dynamic> context,
  ) {
    final newConfig = Map<String, dynamic>.from(node.config);
    bool changed = false;
    final unresolved = <String>{};

    newConfig.forEach((k, v) {
      if (v is String && v.contains('{{') && v.contains('}}')) {
        // Use type-preserving resolver: pure {{expr}} keeps native type (bytes, map…)
        // while mixed "text {{expr}} text" stays a String.
        final resolved = _resolveTemplateValue(
          v,
          graph,
          executionResults,
          context,
          unresolved,
        );
        if (resolved != v) {
          newConfig[k] = resolved;
          changed = true;
        }
      }
    });

    if (unresolved.isEmpty) {
      _unresolvedTemplates.remove(node.id);
    } else {
      _unresolvedTemplates[node.id] = unresolved;
    }

    return changed ? node.copyWith(config: newConfig) : node;
  }

  String _resolveTemplateString(
    String raw,
    SimpleGraph graph,
    Map<String, dynamic> executionResults,
    Map<String, dynamic> context,
    Set<String> unresolved,
  ) {
    return raw.replaceAllMapped(_templateRegex, (match) {
      final expr = match.group(1)!.trim();
      final value = _resolveExpression(expr, graph, executionResults, context);
      if (value == null) {
        unresolved.add(match.group(0)!);
        return match.group(0)!; // leave unresolved
      }
      return NodeResultMedia.formatForTemplateInterpolation(value);
    });
  }

  /// Like [_resolveTemplateString] but preserves the native type when the
  /// entire string is a single `{{expression}}` template.
  ///
  /// - Pure template: `"{{Camera.imageBytes}}"` → returns actual `Uint8List`
  /// - Embedded template: `"prefix {{var}} suffix"` → returns interpolated `String`
  dynamic _resolveTemplateValue(
    String raw,
    SimpleGraph graph,
    Map<String, dynamic> executionResults,
    Map<String, dynamic> context,
    Set<String> unresolved,
  ) {
    final trimmed = raw.trim();
    // Check if the whole value is a single {{...}} expression
    final pureMatch = RegExp(r'^\{\{([^}]+)\}\}$').firstMatch(trimmed);
    if (pureMatch != null) {
      final expr = pureMatch.group(1)!.trim();
      final value = _resolveExpression(expr, graph, executionResults, context);
      if (value != null) {
        return value; // preserve native type (Uint8List, List, Map, …)
      }
      unresolved.add(trimmed);
      return raw; // unresolved — keep original string
    }
    // Mixed string interpolation — must stay a String
    return _resolveTemplateString(
      raw,
      graph,
      executionResults,
      context,
      unresolved,
    );
  }

  dynamic _resolveExpression(
    String expr,
    SimpleGraph graph,
    Map<String, dynamic> executionResults,
    Map<String, dynamic> context,
  ) {
    // 1. Direct context / executionResults lookup
    if (context.containsKey(expr)) return context[expr];
    if (executionResults.containsKey(expr)) return executionResults[expr];

    // 2. Dot-notation: saveAs / context keys (e.g. api_response.body.message).
    final parts = expr.split('.');
    if (parts.length >= 2) {
      final rootKey = parts[0];
      if (context.containsKey(rootKey)) {
        final fromContext = _deepGet(context[rootKey], parts.sublist(1));
        if (fromContext != null) {
          return fromContext;
        }
      }

      // 3. Dot-notation: first segment is nodeLabel/id, rest is a deep path.
      //    e.g. "API Call.response.data.items.0.name"
      final prefix = rootKey.toLowerCase();

      // Search nodes whose label or id starts with prefix (last match wins)
      dynamic resolved;
      for (final id in graph.topologicalOrder) {
        final n = graph.byId[id];
        if (n == null) continue;
        final labelMatch =
            n.label.toLowerCase().startsWith(prefix) ||
            id.toLowerCase().startsWith(prefix);
        if (labelMatch && executionResults.containsKey(id)) {
          final result = executionResults[id];
          // Traverse remaining path segments
          final value = _deepGet(result, parts.sublist(1));
          if (value != null) resolved = value;
        }
      }
      if (resolved != null) return resolved;

      // Also check context with full dot key
      if (context.containsKey(expr)) return context[expr];
    }

    return null;
  }

  /// Reads `node.config['contextVarsSend']` (a `Map<String, bool>`) and
  /// injects the *enabled* upstream variables into [globalContext] so they are
  /// available to the node executor. Variables toggled off are excluded.
  ///
  /// If `contextVarsSend` is absent, all upstream vars are injected (default
  /// behaviour, backward-compatible).
  void _applyContextVarsSend(
    SimpleNode node,
    SimpleGraph graph,
    Map<String, dynamic> executionResults,
    Map<String, dynamic> globalContext,
  ) {
    final raw = node.config[NodeFieldKeys.contextVarsSend];
    // No send-map configured → no-op (normal pipeline handles context)
    if (raw is! Map) return;

    final sendMap = Map<String, dynamic>.from(raw);

    // Find the most-recent upstream result (same logic as ContextVarSendSection)
    final order = graph.topologicalOrder;
    final myIndex = order.indexOf(node.id);
    if (myIndex <= 0) return;

    for (int i = myIndex - 1; i >= 0; i--) {
      final candidateId = order[i];
      final result = executionResults[candidateId];
      if (result is! Map || result.isEmpty) continue;

      result.forEach((k, v) {
        final key = k.toString();
        final enabled = sendMap[key] != false; // default true if not in map
        if (enabled) {
          globalContext[key] = v;
          _log.info(
            '_applyContextVarsSend: injecting "$key" into context for node ${node.id}',
          );
        } else {
          // Explicitly remove if it was previously set and now toggled off
          globalContext.remove(key);
          _log.info(
            '_applyContextVarsSend: excluding "$key" from context for node ${node.id}',
          );
        }
      });
      break; // Only the most-recent upstream node
    }
  }
}
