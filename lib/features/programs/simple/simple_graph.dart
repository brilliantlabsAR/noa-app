import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';

import '../services/connectivity_validation_service.dart';

class SimpleNode {
  final String id;
  final String
  type; // canonical idName (e.g., 'httpApi', 'aiText', 'conditional')
  final String label;
  final Map<String, dynamic> config;
  final Offset position;
  final bool isSuggestion; // Whether this node is an AI suggestion
  final String? suggestionId; // ID of the associated AI suggestion
  final int? suggestionSequence; // Sequence number from AI suggestion

  // Nesting support
  final String? parentId; // ID of parent container node (null for root level)
  final String? containerBranch; // Which branch of parent container (e.g., 'loopBody', 'then', 'else')
  final bool isContainer; // Whether this node can contain other nodes
  final List<String> childIds; // IDs of child nodes (for container nodes)
  final int nestingLevel; // Visual nesting depth (0 = root level)
  final bool isCollapsed; // Whether container is collapsed in UI

  const SimpleNode({
    required this.id,
    required this.type,
    required this.label,
    this.config = const <String, dynamic>{},
    this.position = Offset.zero,
    this.isSuggestion = false,
    this.suggestionId,
    this.suggestionSequence,
    this.parentId,
    this.containerBranch,
    this.isContainer = false,
    this.childIds = const <String>[],
    this.nestingLevel = 0,
    this.isCollapsed = false,
  });

  SimpleNode copyWith({
    String? id,
    String? type,
    String? label,
    Map<String, dynamic>? config,
    Offset? position,
    bool? isSuggestion,
    String? suggestionId,
    int? suggestionSequence,
    String? parentId,
    String? containerBranch,
    bool? isContainer,
    List<String>? childIds,
    int? nestingLevel,
    bool? isCollapsed,
  }) => SimpleNode(
    id: id ?? this.id,
    type: type ?? this.type,
    label: label ?? this.label,
    config: config ?? this.config,
    position: position ?? this.position,
    isSuggestion: isSuggestion ?? this.isSuggestion,
    suggestionId: suggestionId ?? this.suggestionId,
    suggestionSequence: suggestionSequence ?? this.suggestionSequence,
    parentId: parentId ?? this.parentId,
    containerBranch: containerBranch ?? this.containerBranch,
    isContainer: isContainer ?? this.isContainer,
    childIds: childIds ?? this.childIds,
    nestingLevel: nestingLevel ?? this.nestingLevel,
    isCollapsed: isCollapsed ?? this.isCollapsed,
  );

  /// Validate this node's configuration against the schema
  NodeValidationResult validate() {
    return ProgramConstants.validateNodeConfig(type, config);
  }

  /// Get normalized configuration with defaults populated
  Map<String, dynamic> get normalizedConfig {
    return ProgramConstants.populateDefaults(type, config);
  }

  /// Check if this node type is supported
  bool get isSupported {
    return ProgramConstants.isCanonicalType(type);
  }

  /// Get required fields for this node type
  List<String> get requiredFields {
    return ProgramConstants.getRequiredFields(type);
  }

  /// Get optional fields for this node type
  List<String> get optionalFields {
    return ProgramConstants.getOptionalFields(type);
  }

  /// Check if a specific field value is valid
  bool isValidFieldValue(String field, dynamic value) {
    return ProgramConstants.isValidFieldValue(type, field, value);
  }

  /// Check if this node is at the root level (no parent)
  bool get isRootLevel => parentId == null;

  /// Check if this node is nested inside another node
  bool get isNested => parentId != null;

  /// Check if this node has children
  bool get hasChildren => childIds.isNotEmpty;

  /// Check if this node can accept children (container types)
  bool get canAcceptChildren => isContainer;

  /// Get the visual indent level for UI rendering
  int get visualIndentLevel => nestingLevel;

  /// Legacy flow-control containers removed; always false.
  bool get isLoopContainer => false;

  /// Legacy flow-control containers removed; always false.
  bool get isConditionalContainer => false;

  /// Legacy flow-control containers removed; no branches.
  List<String> get availableContainerBranches => const [];
}

class SimpleEdge {
  final String from;
  final String to;
  final String? fromPort;
  final String? toPort;
  const SimpleEdge({
    required this.from,
    required this.to,
    this.fromPort,
    this.toPort,
  });
}

class SimpleGraph {
  final List<SimpleNode> nodes;
  final List<SimpleEdge> edges;
  const SimpleGraph({
    this.nodes = const <SimpleNode>[],
    this.edges = const <SimpleEdge>[],
  });

  SimpleGraph copyWith({List<SimpleNode>? nodes, List<SimpleEdge>? edges}) =>
      SimpleGraph(nodes: nodes ?? this.nodes, edges: edges ?? this.edges);

  Map<String, SimpleNode> get byId => {for (final n in nodes) n.id: n};

  /// Get nodes organized by nesting level for hierarchical rendering
  Map<int, List<SimpleNode>> get nodesByNestingLevel {
    final result = <int, List<SimpleNode>>{};
    for (final node in nodes) {
      result.putIfAbsent(node.nestingLevel, () => []).add(node);
    }
    return result;
  }

  /// Get all root-level nodes (not nested inside other nodes)
  List<SimpleNode> get rootNodes {
    return nodes.where((node) => node.isRootLevel).toList();
  }

  /// Get all container nodes that can hold other nodes
  List<SimpleNode> get containerNodes {
    return nodes.where((node) => node.canAcceptChildren).toList();
  }

  /// Get children of a specific node
  List<SimpleNode> getChildren(String nodeId) {
    final node = byId[nodeId];
    if (node == null) return [];
    return node.childIds
        .map((id) => byId[id])
        .where((n) => n != null)
        .cast<SimpleNode>()
        .toList();
  }

  /// Get children in a specific branch of a container node
  List<SimpleNode> getChildrenInBranch(String containerId, String branch) {
    return nodes
        .where(
          (node) =>
              node.parentId == containerId && node.containerBranch == branch,
        )
        .toList();
  }

  /// Get the parent node of a given node
  SimpleNode? getParent(String nodeId) {
    final node = byId[nodeId];
    if (node?.parentId == null) return null;
    return byId[node!.parentId!];
  }

  /// Get all ancestors of a node (path to root)
  List<SimpleNode> getAncestors(String nodeId) {
    final ancestors = <SimpleNode>[];
    String? currentId = nodeId;

    while (currentId != null) {
      final parent = getParent(currentId);
      if (parent != null) {
        ancestors.add(parent);
        currentId = parent.id;
      } else {
        break;
      }
    }

    return ancestors;
  }

  /// Get all descendants of a node (all nested children)
  List<SimpleNode> getDescendants(String nodeId) {
    final descendants = <SimpleNode>[];
    final node = byId[nodeId];
    if (node == null) return descendants;

    void collectDescendants(SimpleNode parent) {
      for (final childId in parent.childIds) {
        final child = byId[childId];
        if (child != null) {
          descendants.add(child);
          collectDescendants(child);
        }
      }
    }

    collectDescendants(node);
    return descendants;
  }

  /// Check if a node can be moved into a container
  bool canMoveIntoContainer(String nodeId, String containerId, String branch) {
    final node = byId[nodeId];
    final container = byId[containerId];

    if (node == null || container == null) return false;
    if (!container.canAcceptChildren) return false;
    if (!container.availableContainerBranches.contains(branch)) return false;

    // Prevent moving a container into its own descendants
    final descendants = getDescendants(containerId);
    if (descendants.any((d) => d.id == nodeId)) return false;

    return true;
  }

  /// Get the visual order for rendering, respecting nesting relationships
  List<SimpleNode> get visualRenderOrder {
    final result = <SimpleNode>[];

    void addNodeAndChildren(SimpleNode node, int depth) {
      result.add(node);

      if (node.hasChildren && !node.isCollapsed) {
        // Group children by branch for containers with multiple branches
        if (node.isConditionalContainer) {
          // Add 'then' branch children first
          final thenChildren = getChildrenInBranch(node.id, 'then');
          for (final child in thenChildren) {
            addNodeAndChildren(child, depth + 1);
          }

          // Then 'else' branch children
          final elseChildren = getChildrenInBranch(node.id, 'else');
          for (final child in elseChildren) {
            addNodeAndChildren(child, depth + 1);
          }
        } else {
          // For loops and other single-branch containers
          final children = getChildren(node.id);
          for (final child in children) {
            addNodeAndChildren(child, depth + 1);
          }
        }
      }
    }

    // Start with root nodes in topological order
    final rootNodesInOrder = rootNodes;
    rootNodesInOrder.sort(
      (a, b) => topologicalOrder
          .indexOf(a.id)
          .compareTo(topologicalOrder.indexOf(b.id)),
    );

    for (final rootNode in rootNodesInOrder) {
      addNodeAndChildren(rootNode, 0);
    }

    return result;
  }

  List<String> get topologicalOrder {
    // Build adjacency and in-degree structures
    final out = <String, List<String>>{};
    final indeg = <String, int>{for (final n in nodes) n.id: 0};
    for (final e in edges) {
      out.putIfAbsent(e.from, () => <String>[]).add(e.to);
      indeg[e.to] = (indeg[e.to] ?? 0) + 1;
    }

    // Helper: sort a list of node IDs by their y position (ascending = top first)
    double yOf(String id) => nodes
        .firstWhere((n) => n.id == id, orElse: () => nodes.first)
        .position
        .dy;

    // Initial queue: nodes with no incoming edges that have outgoing edges,
    // OR if they are the only node. This prevents disconnected nodes from
    // mingling with the main connected graph.
    final startingNodes = indeg.entries
        .where((e) {
          if (e.value > 0) return false; // Has incoming edges

          // If it has outgoing edges, it's a valid root
          if ((out[e.key] ?? []).isNotEmpty) return true;

          // If it's a completely disconnected node, we only include it here if it's
          // one of the "core" triggers or if the graph has very few edges.
          // Easiest heuristic: don't include completely disconnected nodes in the queue
          // unless they are explicitly placed high up. They will be swept up in the
          // disconnectedNodes phase anyway.
          return false;
        })
        .map((e) => e.key)
        .toList();

    // If startingNodes is empty but there are nodes, grab the node highest up (lowest y)
    // with indegree 0 to jumpstart the algorithm.
    if (startingNodes.isEmpty && nodes.isNotEmpty) {
      final potentialRoots = indeg.entries
          .where((e) => e.value == 0)
          .map((e) => e.key)
          .toList();
      if (potentialRoots.isNotEmpty) {
        potentialRoots.sort((a, b) => yOf(a).compareTo(yOf(b)));
        startingNodes.add(potentialRoots.first);
      }
    }

    final queue = <String>[
      ...startingNodes..sort((a, b) => yOf(a).compareTo(yOf(b))),
    ];

    final order = <String>[];
    while (queue.isNotEmpty) {
      final u = queue.removeAt(0);
      order.add(u);
      // Collect newly freed successors and sort by y before appending to queue
      final freed = <String>[];
      for (final v in out[u] ?? const <String>[]) {
        indeg[v] = (indeg[v] ?? 0) - 1;
        if ((indeg[v] ?? 0) == 0) {
          freed.add(v);
        }
      }
      freed.sort((a, b) => yOf(a).compareTo(yOf(b)));
      queue.addAll(freed);
    }

    // GHOST NODE FIX: Always include all nodes, even disconnected ones
    // Place disconnected nodes (like ghost nodes) at the end
    final connectedNodes = order.toSet();
    final allNodeIds = nodes.map((n) => n.id).toSet();
    final disconnectedNodes = allNodeIds.difference(connectedNodes).toList();

    // Sort disconnected nodes: ghost nodes first (by sequence), then regular by y
    disconnectedNodes.sort((a, b) {
      final nodeA = nodes.firstWhere((n) => n.id == a);
      final nodeB = nodes.firstWhere((n) => n.id == b);

      // Ghost nodes come first
      if (nodeA.isSuggestion && !nodeB.isSuggestion) return -1;
      if (!nodeA.isSuggestion && nodeB.isSuggestion) return 1;

      // For ghost nodes, sort by sequence number if available
      if (nodeA.isSuggestion && nodeB.isSuggestion) {
        final seqA = nodeA.suggestionSequence ?? 0;
        final seqB = nodeB.suggestionSequence ?? 0;
        if (seqA != seqB) return seqA.compareTo(seqB);
      }

      // Regular disconnected nodes: sort by y position
      return nodeA.position.dy.compareTo(nodeB.position.dy);
    });

    final finalOrder = [...order, ...disconnectedNodes];
    // print('TOPOLOGICAL ORDER:');
    // for (final id in finalOrder) {
    //   final n = nodes.firstWhere((n) => n.id == id);
    //   print(
    //     '  - $id (type: ${n.type}, y: ${n.position.dy}, isDisconnected: ${disconnectedNodes.contains(id)})',
    //   );
    // }

    return finalOrder;
  }

  /// Validate the entire graph structure and node configurations
  GraphValidationResult validate() {
    final errors = <String>[];
    final warnings = <String>[];
    final nodeValidations = <String, NodeValidationResult>{};

    // Validate each node
    for (final node in nodes) {
      final validation = node.validate();
      nodeValidations[node.id] = validation;

      if (!validation.isValid) {
        errors.addAll(validation.errors.map((e) => '${node.id}: $e'));
      }
      warnings.addAll(validation.warnings.map((w) => '${node.id}: $w'));
    }

    // Validate graph structure
    final nodeIds = nodes.map((n) => n.id).toSet();
    for (final edge in edges) {
      if (!nodeIds.contains(edge.from)) {
        errors.add('Edge references non-existent source node: ${edge.from}');
      }
      if (!nodeIds.contains(edge.to)) {
        errors.add('Edge references non-existent target node: ${edge.to}');
      }
    }

    // Check for cycles (if needed)
    if (_hasCycles()) {
      warnings.add('Graph contains cycles which may cause infinite loops');
    }

    // Check for disconnected nodes
    final connectedNodes = <String>{};
    for (final edge in edges) {
      connectedNodes.add(edge.from);
      connectedNodes.add(edge.to);
    }
    final disconnectedNodes = nodeIds.difference(connectedNodes);
    if (disconnectedNodes.isNotEmpty && nodes.length > 1) {
      warnings.add('Disconnected nodes found: ${disconnectedNodes.join(', ')}');
    }

    return GraphValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      warnings: warnings,
      nodeValidations: nodeValidations,
    );
  }

  /// Enhanced validation that includes connectivity validation
  /// This requires a WidgetRef to access Riverpod providers
  EnhancedGraphValidationResult validateWithConnectivity(WidgetRef ref) {
    final basicValidation = validate();

    // Get connectivity validation service
    final connectivityService = ref.read(
      connectivityValidationServiceProvider.notifier,
    );

    // Create node type map for connectivity validation
    final nodeTypeMap = <String, String>{
      for (final node in nodes) node.id: node.type,
    };

    // Validate connectivity for all nodes
    final connectivityResults = connectivityService.validateNodes(nodeTypeMap);
    final connectivityIssues = connectivityResults
        .where((r) => r.hasIssue)
        .toList();

    // Combine validation results
    final allErrors = List<String>.from(basicValidation.errors);
    final allWarnings = List<String>.from(basicValidation.warnings);

    // Add connectivity errors and warnings
    for (final issue in connectivityIssues) {
      if (issue.isError) {
        allErrors.add('${issue.nodeId}: ${issue.message}');
      } else if (issue.isWarning) {
        allWarnings.add('${issue.nodeId}: ${issue.message}');
      }
    }

    return EnhancedGraphValidationResult(
      isValid: allErrors.isEmpty,
      errors: allErrors,
      warnings: allWarnings,
      nodeValidations: basicValidation.nodeValidations,
      connectivityResults: connectivityResults,
      hasConnectivityIssues: connectivityIssues.isNotEmpty,
    );
  }

  /// Get nodes that require connectivity
  List<SimpleNode> get nodesRequiringConnectivity {
    const connectivityRequiredTypes = {'deviceControl'};
    return nodes
        .where((node) => connectivityRequiredTypes.contains(node.type))
        .toList();
  }

  /// Get quick connectivity summary for the graph
  ConnectivitySummary getConnectivitySummary(WidgetRef ref) {
    final connectivityService = ref.read(
      connectivityValidationServiceProvider.notifier,
    );
    final nodesRequiringConn = nodesRequiringConnectivity;

    if (nodesRequiringConn.isEmpty) {
      return const ConnectivitySummary(
        totalNodes: 0,
        connectedNodes: 0,
        disconnectedNodes: 0,
        requiresConnection: false,
      );
    }

    final nodeTypeMap = <String, String>{
      for (final node in nodesRequiringConn) node.id: node.type,
    };

    final results = connectivityService.validateNodes(nodeTypeMap);
    final connectedCount = results.where((r) => r.isValid).length;

    return ConnectivitySummary(
      totalNodes: nodesRequiringConn.length,
      connectedNodes: connectedCount,
      disconnectedNodes: nodesRequiringConn.length - connectedCount,
      requiresConnection: true,
    );
  }

  /// Check if graph has cycles
  bool _hasCycles() {
    final visited = <String>{};
    final inStack = <String>{};

    bool dfs(String nodeId) {
      if (inStack.contains(nodeId)) {
        return true;
      } // Back edge found
      if (visited.contains(nodeId)) {
        return false;
      } // Already processed

      visited.add(nodeId);
      inStack.add(nodeId);

      for (final edge in edges.where((e) => e.from == nodeId)) {
        if (dfs(edge.to)) return true;
      }

      inStack.remove(nodeId);
      return false;
    }

    for (final node in nodes) {
      if (!visited.contains(node.id) && dfs(node.id)) {
        return true;
      }
    }

    return false;
  }

  /// Get nodes that have validation errors
  List<SimpleNode> get invalidNodes {
    return nodes.where((node) => !node.validate().isValid).toList();
  }

  /// Get summary of validation issues
  String get validationSummary {
    final validation = validate();
    if (validation.isValid) return 'Graph is valid';

    final buffer = StringBuffer();
    buffer.writeln('Graph validation failed:');
    for (final error in validation.errors) {
      buffer.writeln('  ❌ $error');
    }
    for (final warning in validation.warnings) {
      buffer.writeln('  ⚠️  $warning');
    }
    return buffer.toString();
  }
}

/// Result of graph validation including node-level results
class GraphValidationResult {
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;
  final Map<String, NodeValidationResult> nodeValidations;

  const GraphValidationResult({
    required this.isValid,
    required this.errors,
    required this.warnings,
    required this.nodeValidations,
  });

  /// Get all validation issues as a formatted string
  String get summary {
    if (isValid) return 'Graph is valid';

    final buffer = StringBuffer();
    buffer.writeln('Graph validation issues:');

    if (errors.isNotEmpty) {
      buffer.writeln('Errors:');
      for (final error in errors) {
        buffer.writeln('  ❌ $error');
      }
    }

    if (warnings.isNotEmpty) {
      buffer.writeln('Warnings:');
      for (final warning in warnings) {
        buffer.writeln('  ⚠️  $warning');
      }
    }

    return buffer.toString();
  }

  /// Get nodes with validation errors
  List<String> get invalidNodeIds {
    return nodeValidations.entries
        .where((entry) => !entry.value.isValid)
        .map((entry) => entry.key)
        .toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'isValid': isValid,
      'errors': errors,
      'warnings': warnings,
      'nodeValidations': nodeValidations.map((k, v) => MapEntry(k, v.toJson())),
    };
  }
}

/// Enhanced graph validation result that includes connectivity validation
class EnhancedGraphValidationResult extends GraphValidationResult {
  final List<NodeConnectivityResult> connectivityResults;
  final bool hasConnectivityIssues;

  const EnhancedGraphValidationResult({
    required super.isValid,
    required super.errors,
    required super.warnings,
    required super.nodeValidations,
    required this.connectivityResults,
    required this.hasConnectivityIssues,
  });

  /// Get nodes with connectivity issues
  List<NodeConnectivityResult> get nodesWithConnectivityIssues {
    return connectivityResults.where((r) => r.hasIssue).toList();
  }

  /// Get connectivity summary
  String get connectivitySummary {
    if (connectivityResults.isEmpty) {
      return 'No connectivity requirements';
    }

    final totalRequired = connectivityResults.length;
    final connected = connectivityResults.where((r) => r.isValid).length;
    final disconnected = totalRequired - connected;

    if (disconnected == 0) {
      return 'All $totalRequired nodes connected';
    } else {
      return '$disconnected of $totalRequired nodes disconnected';
    }
  }

  @override
  Map<String, dynamic> toJson() {
    final json = super.toJson();
    json['connectivityResults'] = connectivityResults
        .map(
          (r) => {
            'nodeId': r.nodeId,
            'nodeType': r.nodeType,
            'isValid': r.isValid,
            'message': r.message,
            'severity': r.severity.name,
          },
        )
        .toList();
    json['hasConnectivityIssues'] = hasConnectivityIssues;
    return json;
  }
}

/// Summary of connectivity status for a graph
class ConnectivitySummary {
  final int totalNodes;
  final int connectedNodes;
  final int disconnectedNodes;
  final bool requiresConnection;

  const ConnectivitySummary({
    required this.totalNodes,
    required this.connectedNodes,
    required this.disconnectedNodes,
    required this.requiresConnection,
  });

  bool get allConnected => totalNodes > 0 && disconnectedNodes == 0;
  bool get hasIssues => disconnectedNodes > 0;
  double get connectionPercentage =>
      totalNodes > 0 ? connectedNodes / totalNodes : 1.0;

  String get statusMessage {
    if (!requiresConnection) {
      return 'No connectivity requirements';
    }
    if (allConnected) {
      return 'All devices connected';
    }
    if (disconnectedNodes == totalNodes) {
      return 'All devices disconnected';
    }
    return '$connectedNodes of $totalNodes devices connected';
  }
}
