import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/program_webhooks_repository.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/core/utils/unique_id.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/programs/providers/ai_suggestions_provider.dart';
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
import 'package:noa/features/programs/providers/program_sync_service.dart';
import 'package:noa/features/programs/providers/unsaved_changes_provider.dart';
import 'package:noa/models/records/program_nodes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'simple_graph.dart';

part 'graph/simple_graph_health_mixin.dart';
part 'graph/simple_graph_state_mixin.dart';
part 'graph/simple_graph_suggestions_mixin.dart';
part 'simple_graph_provider.g.dart';

final _log = Logger('SimpleGraphNotifier');

// Keep old name available for callsites: simpleGraphProvider(programId)
// The generated provider family is `simpleGraphNotifierProvider`.
final simpleGraphProvider = simpleGraphNotifierProvider;

@riverpod
class SimpleGraphNotifier extends _$SimpleGraphNotifier
    with
        _SimpleGraphStateMixin,
        _SimpleGraphSuggestionsMixin,
        _SimpleGraphHealthMixin {
  @override
  SimpleGraph build(String programId) {
    // Initialize with existing nodes if available
    final existingNodes = ref.read(nodesByProgramProvider(programId));
    SimpleGraph initialGraph = const SimpleGraph();

    if (existingNodes.isNotEmpty) {
      final simpleNodes = _convertProgramNodes(existingNodes);
      if (simpleNodes.isNotEmpty) {
        // Create temporary graph to get topological order (default order)
        final tempGraph = SimpleGraph(nodes: simpleNodes);

        // Calculate initial edges based on this order
        final initialEdges = _calculateLinearEdges(
          tempGraph.topologicalOrder,
          const [],
        );

        initialGraph = _normalizeGraphNodes(
          tempGraph.copyWith(edges: initialEdges),
        );
      }
    }

    // Set up listener for existing nodes from API
    ref.listen(nodesByProgramProvider(programId), (previous, next) {
      if (previous != next &&
          next.isNotEmpty &&
          state.nodes.where((n) => !n.isSuggestion).isEmpty) {
        loadProgramNodes(next);
      }
    });

    // Trigger initial load of existing nodes
    Future.microtask(() async {
      // A plain read with no listener can dispose this before the microtask.
      if (!ref.mounted) {
        return;
      }
      // If we initialized with nodes, ensure edges are correct/synced
      // (They should be correct from build, but this ensures consistency)
      if (initialGraph.nodes.isNotEmpty && state.edges.isEmpty) {
        _writeLinearEdges();
      }
      unawaited(_restoreOpenclawTokens());

      try {
        await ref
            .read(programNodesNotifierProvider.notifier)
            .syncFromRemote(programId);
      } catch (e) {
        _log.warning('Failed to load initial nodes from API: $e');
      }
    });

    return initialGraph;
  }

  // Getter for sync service
  ProgramSyncService get sync {
    return ref.read(programSyncServiceProvider);
  }

  // Getter for userId
  @override
  String get userId {
    return ref.read(userIdProvider) ?? '';
  }

  void hydrate(SimpleGraph g) {
    if (_isDisposed) {
      _log.warning('Attempted to hydrate disposed provider');
      return;
    }
    state = _normalizeGraphNodes(g);
  }

  /// Repairs legacy VibeCode type ids (e.g. "save file") on the live graph.
  void repairLegacyNodeTypes() {
    if (_isDisposed || !ref.mounted) {
      return;
    }
    final repaired = _normalizeGraphNodes(state);
    if (!identical(repaired, state)) {
      state = repaired;
      _writeLinearEdges();
    }
  }

  /// Mark provider as disposed to prevent operations on disposed provider
  void markDisposed() {
    _isDisposed = true;
    _log.info('Provider marked as disposed');
  }

  /// Check if provider is in a valid state for operations
  bool get isValidForOperations => !_isDisposed && ref.mounted;

  // --- COORDINATION METHODS ---
  /// Enable coordination with Queue System to prevent duplicate ghost node creation
  @override
  void enableQueueCoordination() {
    final wasCoordinated = _isCoordinatedWithQueue;
    _isCoordinatedWithQueue = true;

    if (!wasCoordinated) {
      _log.info(
        'Queue coordination enabled - Sync System will defer createNode ghost creation to Queue System',
      );
      _logOperation('Queue coordination enabled', {
        'previousState': wasCoordinated,
        'currentGhostNodes': ghostNodes.length,
        'consecutiveFailures': _consecutiveFailures,
      });
    }
  }

  /// Disable coordination with Queue System
  @override
  void disableQueueCoordination() {
    final wasCoordinated = _isCoordinatedWithQueue;
    _isCoordinatedWithQueue = false;

    if (wasCoordinated) {
      _log.info(
        'Queue coordination disabled - Sync System will handle createNode ghost creation',
      );
      _logOperation('Queue coordination disabled', {
        'previousState': wasCoordinated,
        'currentGhostNodes': ghostNodes.length,
        'consecutiveFailures': _consecutiveFailures,
      });
    }
  }

  /// Enhanced coordination reset with error recovery
  @override
  void resetCoordinationWithRecovery() {
    _log.info('Resetting coordination state with error recovery');

    // Capture current state for logging
    final currentState = {
      'wasCoordinated': _isCoordinatedWithQueue,
      'ghostNodeCount': ghostNodes.length,
      'consecutiveFailures': _consecutiveFailures,
      'errorLogSize': _errorLog.length,
    };

    try {
      // Reset coordination state
      disableQueueCoordination();

      // Reset failure count if not too high
      if (_consecutiveFailures < _maxConsecutiveFailures) {
        _resetFailureCount();
      }

      _logOperation('Coordination reset completed', {
        'previousState': currentState,
        'newFailureCount': _consecutiveFailures,
      });
    } catch (e) {
      _logError('Failed to reset coordination state', e, currentState);
    }
  }

  // --- NESTING OPERATIONS ---

  /// Move a node into a container (creating parent-child relationship)
  @override
  Future<void> moveNodeIntoContainer(
    String nodeId,
    String containerId,
    String branch, {
    int? insertIndex,
  }) async {
    try {
      final node = state.byId[nodeId];
      final container = state.byId[containerId];

      if (node == null || container == null) {
        _log.warning('Invalid node or container for nesting operation');
        return;
      }

      if (!state.canMoveIntoContainer(nodeId, containerId, branch)) {
        _log.warning('Cannot move node $nodeId into container $containerId');
        return;
      }

      // Remove node from current parent if it has one
      await _removeNodeFromParent(nodeId);

      // Calculate new nesting level
      final newNestingLevel = container.nestingLevel + 1;

      // Update the node with new parent relationship
      final updatedNode = node.copyWith(
        parentId: containerId,
        containerBranch: branch,
        nestingLevel: newNestingLevel,
      );

      // Update container to include this child
      final containerChildren = List<String>.from(container.childIds);
      if (insertIndex != null &&
          insertIndex >= 0 &&
          insertIndex <= containerChildren.length) {
        containerChildren.insert(insertIndex, nodeId);
      } else {
        containerChildren.add(nodeId);
      }

      final updatedContainer = container.copyWith(
        childIds: containerChildren,
        isContainer: true,
      );

      // Update the graph
      final updatedNodes = state.nodes.map((n) {
        if (n.id == nodeId) return updatedNode;
        if (n.id == containerId) return updatedContainer;
        return n;
      }).toList();

      state = state.copyWith(nodes: updatedNodes);
      _writeLinearEdges();

      _log.info('Moved node $nodeId into container $containerId ($branch)');
    } catch (e) {
      _log.severe('Failed to move node into container: $e');
      rethrow;
    }
  }

  /// Remove a node from its parent container
  Future<void> removeNodeFromContainer(String nodeId) async {
    try {
      await _removeNodeFromParent(nodeId);
      _log.info('Removed node $nodeId from its container');
    } catch (e) {
      _log.severe('Failed to remove node from container: $e');
      rethrow;
    }
  }

  /// Toggle collapse/expand state of a container node
  void toggleContainerCollapse(String containerId) {
    try {
      final container = state.byId[containerId];
      if (container == null || !container.canAcceptChildren) {
        _log.warning(
          'Cannot toggle collapse state of non-container node: $containerId',
        );
        return;
      }

      final updatedContainer = container.copyWith(
        isCollapsed: !container.isCollapsed,
      );

      final updatedNodes = state.nodes
          .map((n) => n.id == containerId ? updatedContainer : n)
          .toList();

      state = state.copyWith(nodes: updatedNodes);
      _log.info(
        'Toggled collapse state for container $containerId: ${updatedContainer.isCollapsed}',
      );
    } catch (e) {
      _log.severe('Failed to toggle container collapse: $e');
    }
  }

  /// Helper method to remove node from its current parent
  Future<void> _removeNodeFromParent(String nodeId) async {
    final node = state.byId[nodeId];
    if (node?.parentId == null) return; // Already at root level

    final parent = state.byId[node!.parentId!];
    if (parent == null) return;

    // Remove from parent's child list
    final updatedParentChildren = parent.childIds
        .where((id) => id != nodeId)
        .toList();
    final updatedParent = parent.copyWith(childIds: updatedParentChildren);

    // Update node to remove parent relationship
    final updatedNode = node.copyWith(
      parentId: null,
      containerBranch: null,
      nestingLevel: 0,
    );

    // Update all descendants to adjust nesting levels
    final descendants = state.getDescendants(nodeId);
    final levelAdjustment = -node.nestingLevel;

    final updatedNodes = state.nodes.map((n) {
      if (n.id == nodeId) return updatedNode;
      if (n.id == parent.id) return updatedParent;
      if (descendants.any((d) => d.id == n.id)) {
        return n.copyWith(nestingLevel: n.nestingLevel + levelAdjustment);
      }
      return n;
    }).toList();

    state = state.copyWith(nodes: updatedNodes);
  }

  /// Check if a node type can be a container for other nodes
  bool _isContainerType(String type) {
    return false;
  }

  // --- CRUD ---
  /// Remote creates still in flight, by node id (see [updateNode]).
  final Map<String, Future<void>> _pendingCreates = {};

  @override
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
  }) async {
    try {
      // Validate node type
      final normalizedType = ProgramConstants.normalizeType(type, config ?? {});
      if (RemovedProgramNodeTypes.matches(type) ||
          RemovedProgramNodeTypes.matches(normalizedType)) {
        throw ArgumentError('Removed node type: $type');
      }
      if (!ProgramConstants.isCanonicalType(normalizedType)) {
        _log.warning('Invalid node type: $type -> $normalizedType');
        throw ArgumentError('Unsupported node type: $type');
      }

      // Create configuration with validation
      final inputConfig = Map<String, dynamic>.from(config ?? {});
      final configWithDefaults = ProgramConstants.populateDefaults(
        normalizedType,
        inputConfig,
      );
      final validationResult = ProgramConstants.createValidatedConfig(
        normalizedType,
        inputConfig,
      );

      if (!validationResult.isValid) {
        _log.warning('Node validation failed: ${validationResult.errors}');
        // Warn but don't throw — allow partial configs (e.g. newly added nodes
        // that haven't been filled in yet) to be added to the canvas.
      }

      final effectiveConfig =
          validationResult.normalizedConfig ?? configWithDefaults;

      // For ghost nodes (suggestions), use a prefixed suggestion ID to avoid conflicts
      // For regular nodes, generate a unique ID
      final id = (isSuggestion && suggestionId != null)
          ? 'ghost_$suggestionId'
          : generateUniqueId();

      // Determine nesting level and container properties
      final calculatedNestingLevel =
          nestingLevel ??
          (parentId != null
              ? (state.byId[parentId]?.nestingLevel ?? 0) + 1
              : 0);

      // Check if this node type can be a container
      final isContainer = _isContainerType(normalizedType);

      // Calculate append position for visual rendering topology
      double maxY = -1.0;
      for (final n in state.nodes) {
        if (n.position.dy > maxY) maxY = n.position.dy;
      }
      final newPosition = Offset(0, maxY + 100.0);

      final node = SimpleNode(
        id: id,
        type: normalizedType,
        label: label ?? normalizedType,
        config: effectiveConfig,
        position: newPosition,
        isSuggestion: isSuggestion,
        suggestionId: suggestionId,
        suggestionSequence: suggestionSequence,
        parentId: parentId,
        containerBranch: containerBranch,
        isContainer: isContainer,
        nestingLevel: calculatedNestingLevel,
      );

      // Validate graph after adding node
      final newGraph = state.copyWith(nodes: [...state.nodes, node]);
      final graphValidation = newGraph.validate();

      if (!graphValidation.isValid) {
        _log.warning(
          'Graph validation failed after adding node: ${graphValidation.errors}',
        );
        // Log warnings but allow addition - errors are critical, warnings are not
        for (final warning in graphValidation.warnings) {
          _log.info('Graph warning: $warning');
        }
      }

      // If this node has a parent, update the parent's child list
      if (parentId != null) {
        final parent = newGraph.byId[parentId];
        if (parent != null) {
          final updatedParentChildren = [...parent.childIds, id];
          final updatedParent = parent.copyWith(
            childIds: updatedParentChildren,
            isContainer: true,
          );

          final nodesWithUpdatedParent = newGraph.nodes
              .map((n) => n.id == parentId ? updatedParent : n)
              .toList();

          final finalGraph = newGraph.copyWith(nodes: nodesWithUpdatedParent);
          state = finalGraph;
        } else {
          state = newGraph;
        }
      } else {
        // Update local state first (optimistic update)
        state = newGraph;
      }

      _writeLinearEdges();

      // Mark as modified for non-suggestion nodes
      if (!isSuggestion) {
        ref
            .read(unsavedChangesNotifierProvider.notifier)
            .markAsModified(programId);
      }

      try {
        // Skip remote sync for ghost nodes (suggestions)
        if (!isSuggestion) {
          // Check if provider is still mounted before async operation
          if (!ref.mounted) {
            throw Exception('Provider disposed during node creation');
          }

          // Use ProgramNodesProvider for remote sync. Auto-wire can update
          // the node before this POST returns; updateNode waits on it.
          final nodesProvider = ref.read(programNodesNotifierProvider.notifier);
          final create = nodesProvider.createNode(
            programId: programId,
            nodeId: id,
            idName: id, // Use node id as idName for simple nodes
            type: normalizedType,
            label: label ?? normalizedType,
            noaConfig: jsonEncode(effectiveConfig),
            x: 0.0,
            y: 0.0,
          );
          _pendingCreates[id] = create;
          try {
            await create;
          } finally {
            _pendingCreates.remove(id);
          }

          // Mark as saved after successful sync
          if (ref.mounted) {
            ref
                .read(unsavedChangesNotifierProvider.notifier)
                .markAsSaved(programId);
          }
        }

        // Check again after async operation
        if (!isSuggestion && !ref.mounted) {
          _log.warning(
            'Provider disposed after node creation, but operation completed',
          );
          return id;
        }

        final nodeTypeDesc = isSuggestion ? 'ghost node' : 'node';
        _log.info('Added $nodeTypeDesc: $id ($normalizedType)');
        return id;
      } catch (e) {
        // Only rollback if provider is still mounted and it's not a ghost node
        if (ref.mounted && !isSuggestion) {
          final rollbackGraph = state.copyWith(
            nodes: state.nodes.where((n) => n.id != id).toList(),
          );
          state = rollbackGraph;
          _log.severe('Failed to sync node to remote, rolled back: $e');
        } else if (!isSuggestion) {
          _log.warning('Provider disposed, skipping rollback: $e');
        }
        // Ghost nodes don't need rollback as they're not synced
        if (!isSuggestion) {
          rethrow;
        } else {
          // For ghost nodes, still return the ID even if there was an error
          return id;
        }
      }
    } catch (e) {
      _log.severe('Failed to add node: $e');
      rethrow;
    }
  }

  @override
  void removeNode(String nodeId) {
    try {
      if (!state.byId.containsKey(nodeId)) {
        _log.warning('Attempted to remove non-existent node: $nodeId');
        return;
      }

      final previousState = state;
      final webhookId =
          (state.byId[nodeId]?.config[NodeFieldKeys.webhookId]?.toString() ??
                  '')
              .trim();
      final newGraph = state.copyWith(
        nodes: state.nodes.where((n) => n.id != nodeId).toList(),
        edges: state.edges
            .where((e) => e.from != nodeId && e.to != nodeId)
            .toList(),
      );

      // Validate graph after removal
      final validation = newGraph.validate();
      if (!validation.isValid) {
        _log.warning(
          'Graph validation failed after removing node: ${validation.errors}',
        );
      }

      // Update local state first (optimistic update)
      state = newGraph;
      _writeLinearEdges();

      // Mark as modified
      ref
          .read(unsavedChangesNotifierProvider.notifier)
          .markAsModified(programId);

      // Sync to remote using ProgramNodesProvider
      Future.microtask(() async {
        try {
          // Check if provider is still mounted before async operation
          if (!ref.mounted) {
            _log.warning(
              'Provider disposed, skipping remote removal for node: $nodeId',
            );
            return;
          }

          if (webhookId.isNotEmpty) {
            try {
              await ref
                  .read(programWebhooksRepositoryProvider)
                  .deleteWebhook(programId: programId, webhookId: webhookId);
            } catch (e) {
              _log.warning(
                'Failed to delete webhook $webhookId for node $nodeId: $e',
              );
            }
          }

          final nodesProvider = ref.read(programNodesNotifierProvider.notifier);
          await nodesProvider.deleteNode(nodeId);

          if (ref.mounted) {
            _log.info('Removed node: $nodeId');
            // Mark as saved after successful sync
            ref
                .read(unsavedChangesNotifierProvider.notifier)
                .markAsSaved(programId);
          }
        } catch (e) {
          // Only rollback if provider is still mounted
          if (ref.mounted) {
            state = previousState;
            _writeLinearEdges();
            _log.severe(
              'Failed to sync node removal to remote, rolled back: $e',
            );
          } else {
            _log.warning(
              'Provider disposed, skipping rollback for node removal: $nodeId',
            );
          }
        }
      });
    } catch (e) {
      _log.severe('Failed to remove node $nodeId: $e');
    }
  }

  /// [persist] false changes only this in-memory graph — no unsaved mark and
  /// no server sync. Used by the pre-run auto-wire so running an app never
  /// rewrites the saved app.
  @override
  void updateNode(
    String nodeId,
    Map<String, dynamic> patch, {
    bool persist = true,
  }) {
    try {
      final existingNode = state.byId[nodeId];
      if (existingNode == null) {
        _log.warning('Attempted to update non-existent node: $nodeId');
        return;
      }

      // Merge existing config with patch
      final mergedConfig = patch['config'] is Map<String, dynamic>
          ? {...existingNode.config, ...patch['config']}
          : existingNode.config;
      final newConfig = ProgramConstants.populateDefaults(
        existingNode.type,
        Map<String, dynamic>.from(mergedConfig),
      );

      // Validate updated configuration
      final validationResult = ProgramConstants.validateNodeConfig(
        existingNode.type,
        Map<String, dynamic>.from(newConfig),
      );

      if (!validationResult.isValid) {
        // Log a warning but allow the save to proceed — text fields always
        // produce String values so a type-mismatch (e.g. "3000" for an int
        // field) is non-fatal. Blocking the save here prevents the user from
        // persisting any configuration at all.
        _log.warning(
          'Node update validation warnings (proceeding): ${validationResult.errors}',
        );
      }

      final updatedNode = existingNode.copyWith(
        label: (patch['label'] as String?) ?? existingNode.label,
        config:
            validationResult.normalizedConfig ??
            Map<String, dynamic>.from(newConfig),
      );

      final nodes = state.nodes
          .map((n) => n.id == nodeId ? updatedNode : n)
          .toList();
      final newGraph = state.copyWith(nodes: nodes);
      final previousState = state;

      // Validate graph after update
      final graphValidation = newGraph.validate();
      if (!graphValidation.isValid) {
        _log.warning(
          'Graph validation failed after updating node: ${graphValidation.errors}',
        );
      }

      // Update local state first (optimistic update)
      state = newGraph;
      if (!persist) {
        return;
      }

      // Mark as modified
      ref
          .read(unsavedChangesNotifierProvider.notifier)
          .markAsModified(programId);

      // Sync to remote using ProgramNodesProvider
      Future.microtask(() async {
        try {
          // Check if provider is still mounted before async operation
          if (!ref.mounted) {
            _log.warning(
              'Provider disposed, skipping remote update for node: $nodeId',
            );
            return;
          }

          final pendingCreate = _pendingCreates[nodeId];
          if (pendingCreate != null) {
            // "Cannot update non-existent node" otherwise.
            await pendingCreate.catchError((_) {});
          }
          final nodesProvider = ref.read(programNodesNotifierProvider.notifier);
          await nodesProvider.updateNode(
            nodeId: nodeId,
            label: updatedNode.label,
            noaConfig: jsonEncode(updatedNode.config),
            x: updatedNode.position.dx,
            y: updatedNode.position.dy,
          );

          if (ref.mounted) {
            _log.info('Updated node: $nodeId');
            // Mark as saved after successful sync
            ref
                .read(unsavedChangesNotifierProvider.notifier)
                .markAsSaved(programId);
          }
        } catch (e) {
          // Only rollback if provider is still mounted
          if (ref.mounted) {
            state = previousState;
            _log.severe(
              'Failed to sync node update to remote, rolled back: $e',
            );
          } else {
            _log.warning(
              'Provider disposed, skipping rollback for node update: $nodeId',
            );
          }
        }
      });
    } catch (e) {
      _log.severe('Failed to update node $nodeId: $e');
      // rethrow;
    }
  }

  // Reorder top-level order (linear flow)
  void moveTopLevel(int from, int to) {
    final ids = state.topologicalOrder;
    if (from < 0 || to < 0 || from >= ids.length || to >= ids.length) return;
    final id = ids.removeAt(from);
    ids.insert(to, id);
    _rewriteOrder(ids);

    // Assign index-based y positions so the order persists across reloads.
    // y = index * 100.0 (top node = 0, next = 100, …)
    final updatedNodes = state.nodes.map((n) {
      final idx = ids.indexOf(n.id);
      if (idx == -1) return n; // ghost / disconnected — leave unchanged
      return n.copyWith(position: Offset(n.position.dx, idx * 100.0));
    }).toList();

    state = state.copyWith(nodes: updatedNodes);

    // Persist the new y values to API (fire-and-forget per node)
    for (final n in updatedNodes) {
      final idx = ids.indexOf(n.id);
      if (idx == -1 || n.isSuggestion) continue;
      Future.microtask(() async {
        try {
          if (!ref.mounted) return;
          await ref
              .read(programNodesNotifierProvider.notifier)
              .updateNode(nodeId: n.id, y: idx * 100.0);
        } catch (e) {
          _log.warning('Failed to persist y position for node ${n.id}: $e');
        }
      });
    }
  }

  // Append to container branch
  void appendToBranch({
    required String containerId,
    required String branchKey,
    required String nodeId,
  }) {
    // Just create a branch edge from container or tail to nodeId
    final fromPort = branchKey == 'then'
        ? 'trueBranch'
        : branchKey == 'else'
        ? 'falseBranch'
        : 'loopBody';
    // Find head
    final head = state.edges.firstWhere(
      (e) => e.from == containerId && e.fromPort == fromPort,
      orElse: () => const SimpleEdge(from: '', to: ''),
    );
    if (head.from.isEmpty) {
      state = state.copyWith(
        edges: [
          ...state.edges,
          SimpleEdge(
            from: containerId,
            to: nodeId,
            fromPort: fromPort,
            toPort: 'input',
          ),
        ],
      );
    } else {
      String tail = head.to;
      final seen = <String>{};
      while (!seen.contains(tail)) {
        seen.add(tail);
        final next = state.edges.firstWhere(
          (e) => e.from == tail && (e.fromPort == null || e.fromPort == 'next'),
          orElse: () => const SimpleEdge(from: '', to: ''),
        );
        if (next.from.isEmpty) break;
        tail = next.to;
      }
      state = state.copyWith(
        edges: [
          ...state.edges,
          SimpleEdge(from: tail, to: nodeId, fromPort: 'next', toPort: 'input'),
        ],
      );
    }
  }

  void _rewriteOrder(List<String> ids) {
    final newEdges = _calculateLinearEdges(ids, state.edges);
    state = state.copyWith(edges: newEdges);
  }

  /// PURE HELPER: Calculate linear flow edges based on an ordered list of node IDs.
  /// Preserves non-linear edges (branches) from [currentEdges].
  List<SimpleEdge> _calculateLinearEdges(
    List<String> orderedIds,
    List<SimpleEdge> currentEdges,
  ) {
    // Keep existing non-linear edges (branches, loops, etc.)
    // Filter out edges that are part of the main linear flow (next -> input)
    final otherEdges = currentEdges
        .where((e) => !(e.fromPort == null || e.fromPort == 'next'))
        .toList();

    final newEdges = <SimpleEdge>[...otherEdges];

    // Create new linear edges connecting the nodes in order
    for (int i = 0; i < orderedIds.length - 1; i++) {
      newEdges.add(
        SimpleEdge(
          from: orderedIds[i],
          to: orderedIds[i + 1],
          fromPort: 'next',
          toPort: 'input',
        ),
      );
    }

    return newEdges;
  }

  @override
  void _writeLinearEdges() => _rewriteOrder(state.topologicalOrder);

  /// Get graph validation summary for debugging
  String get validationSummary => state.validationSummary;

  // --- GRAPH ACCESSORS FOR NESTING ---

  /// Get all children of a specific container node
  List<SimpleNode> getNodeChildren(String containerId) {
    return state.getChildren(containerId);
  }

  /// Get children in a specific branch of a container
  List<SimpleNode> getNodeChildrenInBranch(String containerId, String branch) {
    return state.getChildrenInBranch(containerId, branch);
  }

  /// Get all root-level nodes (not nested in containers)
  List<SimpleNode> get rootNodes => state.rootNodes;

  /// Get all container nodes
  List<SimpleNode> get containerNodes => state.containerNodes;

  /// Get the visual render order respecting nesting
  List<SimpleNode> get visualRenderOrder => state.visualRenderOrder;

  /// Get parent of a specific node
  SimpleNode? getNodeParent(String nodeId) {
    return state.getParent(nodeId);
  }

  /// Convert API ProgramNodes to SimpleGraph nodes
  Future<void> loadProgramNodes(List<ProgramNodes> programNodes) async {
    if (!ref.mounted || _isDisposed) {
      return;
    }

    try {
      final simpleNodes = _convertProgramNodes(programNodes);

      if (simpleNodes.isNotEmpty) {
        // Merge with existing nodes (keeping ghost nodes)
        // Only add nodes that don't already exist as regular nodes
        final existingRegularNodeIds = state.nodes
            .where((n) => !n.isSuggestion)
            .map((n) => n.id)
            .toSet();

        final newNodes = simpleNodes
            .where((n) => !existingRegularNodeIds.contains(n.id))
            .toList();

        if (newNodes.isEmpty) {
          return;
        }

        final existingGhostNodes = state.nodes
            .where((n) => n.isSuggestion)
            .toList();

        // Keep existing regular nodes that weren't in the update?
        // Typically loadProgramNodes is used for initial load or full sync,
        // so we might want to replace regular nodes or merge.
        // Current logic replaces EVERYTHING except ghost nodes.
        // Let's stick to the original behavior but use the helper.

        final allNodes = [...simpleNodes, ...existingGhostNodes];

        // Update graph with loaded nodes
        final newGraph = _normalizeGraphNodes(state.copyWith(nodes: allNodes));
        state = newGraph;
        _writeLinearEdges();
        unawaited(_restoreOpenclawTokens());

        _log.info('Loaded ${simpleNodes.length} nodes from API');
      }
    } catch (e) {
      _log.severe('Failed to load nodes from API: $e');
    }
  }

  /// Puts each OpenClaw node's token, kept on this phone, back into its
  /// in-memory config (the server copy has none). Changes nothing on the
  /// server.
  Future<void> _restoreOpenclawTokens() async {
    final nodes = state.nodes.where(
      (n) =>
          !n.isSuggestion &&
          n.type == NodeTypeIds.openclaw &&
          (n.config[MiniAppNodeSecrets.openclawTokenKey]?.toString() ?? '')
              .isEmpty,
    );
    for (final node in nodes.toList()) {
      final token = await MiniAppNodeSecrets.readOpenclawToken(
        programId,
        node.id,
      );
      if (_isDisposed || !ref.mounted) {
        return;
      }
      if (token != null) {
        updateNode(node.id, {
          'config': {MiniAppNodeSecrets.openclawTokenKey: token},
        }, persist: false);
      }
    }
  }

  /// Repairs VibeCode legacy type ids, drops removed node types, fills defaults.
  SimpleGraph _normalizeGraphNodes(SimpleGraph graph) {
    var changed = false;
    final keptIds = <String>{};
    final nodes = <SimpleNode>[];

    for (final node in graph.nodes) {
      if (RemovedProgramNodeTypes.matches(node.type)) {
        changed = true;
        _log.info(
          'Dropped removed node type "${node.type}" (${node.id}) from graph',
        );
        continue;
      }
      final normalized = ProgramConstants.normalizeNodePayload(
        node.type,
        node.config,
      );
      if (RemovedProgramNodeTypes.matches(normalized.type)) {
        changed = true;
        _log.info(
          'Dropped removed normalized type "${normalized.type}" (${node.id})',
        );
        continue;
      }
      keptIds.add(node.id);
      if (node.type == normalized.type &&
          mapEquals(node.config, normalized.config)) {
        nodes.add(node);
      } else {
        changed = true;
        nodes.add(
          node.copyWith(type: normalized.type, config: normalized.config),
        );
      }
    }

    final edges = graph.edges
        .where((e) => keptIds.contains(e.from) && keptIds.contains(e.to))
        .toList();
    if (edges.length != graph.edges.length) {
      changed = true;
    }

    if (!changed) {
      return graph;
    }
    return graph.copyWith(nodes: nodes, edges: edges);
  }

  /// Helper to convert API nodes to SimpleNodes
  List<SimpleNode> _convertProgramNodes(List<ProgramNodes> programNodes) {
    final simpleNodes = <SimpleNode>[];

    for (final programNode in programNodes) {
      if (RemovedProgramNodeTypes.matches(programNode.type)) {
        _log.info(
          'Skipping removed node type "${programNode.type}" '
          '(${programNode.nodeId}) from API load',
        );
        continue;
      }

      // Parse noaConfig from JSON string
      Map<String, dynamic> config = {};
      if (programNode.noaConfig != null && programNode.noaConfig!.isNotEmpty) {
        try {
          config = jsonDecode(programNode.noaConfig!) as Map<String, dynamic>;
        } catch (e) {
          _log.warning(
            'Failed to parse node config for ${programNode.nodeId}: $e',
          );
        }
      }

      // Secrets come only from this phone ([_restoreOpenclawTokens], the
      // headers editor, the executor), never from a server copy.
      config = MiniAppNodeSecrets.stripConfig(config) ?? config;

      final normalized = ProgramConstants.normalizeNodePayload(
        programNode.type,
        config,
      );
      if (RemovedProgramNodeTypes.matches(normalized.type)) {
        continue;
      }

      final simpleNode = SimpleNode(
        id: programNode.nodeId,
        type: normalized.type,
        label: programNode.label ?? normalized.type,
        config: normalized.config,
        position: Offset(programNode.x ?? 0.0, programNode.y ?? 0.0),
        isSuggestion: false, // API nodes are regular nodes
        suggestionId: null,
      );

      simpleNodes.add(simpleNode);
    }
    return simpleNodes;
  }
}
