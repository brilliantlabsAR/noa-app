part of 'package:noa/features/programs/simple/simple_graph_provider.dart';

/// AI suggestions and the ghost nodes that preview them.
mixin _SimpleGraphSuggestionsMixin
    on _$SimpleGraphNotifier, _SimpleGraphStateMixin {
  // Declared in this body so `userId` binds to the notifier's getter, not to
  // the top-level `userId` provider function that is also in scope.
  @override
  String get userId;

  /// Check if ghost node creation should be skipped
  bool _shouldSkipGhostCreation(AiSuggestion suggestion) {
    // Skip if ghost already exists
    final existingGhost = _findGhostNodeBySuggestion(suggestion.id);
    if (existingGhost != null) {
      _log.info(
        'Skipping ghost creation for suggestion ${suggestion.id} - already exists',
      );
      return true;
    }

    // Skip if coordinated with Queue System for new node suggestions
    // BUT be more conservative - only skip if we have strong evidence
    // that the Queue System is actively handling this suggestion
    if (_isCoordinatedWithQueue &&
        (suggestion.op == 'add_node' || suggestion.op == 'createNode') &&
        suggestion.nodeId == null) {
      // Check if this is a reasonable coordination scenario
      if (_isReasonableCoordinationScenario(suggestion)) {
        _log.info(
          'Skipping ghost creation for ${suggestion.op} suggestion ${suggestion.id} - coordinated with Queue System',
        );
        return true;
      } else {
        _log.warning(
          'Coordination is enabled but scenario seems problematic for suggestion ${suggestion.id} - will attempt creation',
        );
        return false;
      }
    }

    return false;
  }

  /// Check if coordination scenario is reasonable (helps detect race conditions)
  bool _isReasonableCoordinationScenario(AiSuggestion suggestion) {
    // If we're in sync operations and coordination was just enabled,
    // we might be in a race condition scenario

    // Check if suggestion is recent (within reasonable time window)
    // Note: In real implementation, you'd check suggestion timestamps
    // For now, we'll use a simple heuristic

    // If there are very few ghost nodes, it might be initial loading
    // where coordination race is more likely
    final currentGhostCount = ghostNodes.length;
    if (currentGhostCount == 0) {
      _log.info(
        'No existing ghost nodes - potential initial loading race condition',
      );
      return false; // Don't skip, likely race condition
    }

    // If there are many ghost nodes, coordination is probably working well
    if (currentGhostCount > 2) {
      return true; // Safe to skip, coordination working
    }

    // For edge cases, err on the side of creation to avoid failures
    _log.info(
      'Edge case ghost count ($currentGhostCount) - being conservative',
    );
    return false;
  }

  /// Accept an AI suggestion and apply it to the graph
  Future<void> acceptSuggestion(AiSuggestion suggestion) async {
    try {
      switch (suggestion.op) {
        case 'add_node':
        case 'createNode':
          await _applySuggestionAddNode(suggestion);
          break;
        case 'update_node':
        case 'updateNode':
        case 'setField':
          await _applySuggestionUpdateNode(suggestion);
          break;
        case 'remove_node':
        case 'deleteNode':
          await _applySuggestionRemoveNode(suggestion);
          break;
        default:
          _log.warning('Unknown suggestion operation: ${suggestion.op}');
      }

      // Update suggestion status to 'applied'
      await _updateSuggestionStatus(suggestion.id, 'applied');
      _log.info('Applied AI suggestion: ${suggestion.id}');

      // Mark as modified after applying suggestion
      ref
          .read(unsavedChangesNotifierProvider.notifier)
          .markAsModified(programId);
    } catch (e) {
      _log.severe('Failed to apply suggestion ${suggestion.id}: $e');
      await _updateSuggestionStatus(suggestion.id, 'error');
      rethrow;
    }
  }

  /// Reject an AI suggestion
  Future<void> rejectSuggestion(String suggestionId) async {
    try {
      // Find the suggestion to check if it's a ghost node
      final suggestions = ref.read(aiSuggestionsProvider(programId));
      final suggestion = suggestions.firstWhere(
        (s) => s.id == suggestionId,
        orElse: () => throw StateError('Suggestion $suggestionId not found'),
      );

      await rejectSuggestionWithCleanup(suggestion);
    } catch (e) {
      _log.severe('Failed to reject suggestion $suggestionId: $e');
    }
  }

  /// Reject an AI suggestion with full suggestion object (handles ghost node cleanup)
  Future<void> rejectSuggestionWithCleanup(AiSuggestion suggestion) async {
    try {
      // Check if this is a ghost node suggestion
      final ghostNode = _findGhostNodeBySuggestion(suggestion.id);

      if (ghostNode != null) {
        _log.info('Rejecting ghost node suggestion: ${suggestion.id}');
        await _removeGhostNode(ghostNode.id);
      }

      // Update suggestion status to rejected
      await _updateSuggestionStatus(suggestion.id, 'rejected');
      _log.info('Rejected AI suggestion: ${suggestion.id}');
    } catch (e) {
      _log.severe('Failed to reject suggestion ${suggestion.id}: $e');
      rethrow;
    }
  }

  /// Regenerate an AI suggestion with optional custom prompt
  Future<void> regenerateSuggestion(
    String suggestionId, [
    String? customPrompt,
  ]) async {
    try {
      // For now, just mark as pending - actual regeneration would involve AI backend
      await _updateSuggestionStatus(suggestionId, 'pending');
      _log.info('Requested regeneration for suggestion: $suggestionId');
    } catch (e) {
      _log.severe('Failed to regenerate suggestion $suggestionId: $e');
    }
  }

  // Helper methods:
  Future<void> _applySuggestionAddNode(AiSuggestion suggestion) async {
    final payload = suggestion.payload;
    if (payload == null) {
      throw ArgumentError('Missing payload for add_node suggestion');
    }

    final type = payload['type']?.toString();
    final label = payload['label']?.toString();
    final config = payload['config'] as Map<String, dynamic>?;

    if (type == null) throw ArgumentError('Missing type in add_node payload');

    // Find existing ghost node for this suggestion
    final existingGhostNode = _findGhostNodeBySuggestion(suggestion.id);

    if (existingGhostNode != null) {
      // Create new regular node with proper ID (don't convert in-place)
      final newNodeId = await addNode(
        type: type,
        label: label ?? existingGhostNode.label,
        config: config ?? existingGhostNode.config,
        isSuggestion: false, // This is now a regular node
      );

      // Copy container placement from ghost node if it has one
      if (existingGhostNode.parentId != null) {
        await moveNodeIntoContainer(
          newNodeId,
          existingGhostNode.parentId!,
          existingGhostNode.containerBranch ?? 'loopBody',
        );
      }

      // Remove the ghost node after successful creation
      await _removeGhostNode(existingGhostNode.id);

      _log.info(
        'Converted ghost node ${existingGhostNode.id} to regular node $newNodeId',
      );
    } else {
      // Create new regular node directly (fallback for cases where ghost wasn't created)
      await addNode(type: type, label: label, config: config);
      _log.info(
        'Created regular node directly from suggestion ${suggestion.id}',
      );
    }
  }

  Future<void> _applySuggestionUpdateNode(AiSuggestion suggestion) async {
    final payload = suggestion.payload;
    if (payload == null || suggestion.nodeId == null) {
      throw ArgumentError(
        'Missing payload or nodeId for update_node suggestion',
      );
    }

    updateNode(suggestion.nodeId!, payload);
  }

  Future<void> _applySuggestionRemoveNode(AiSuggestion suggestion) async {
    if (suggestion.nodeId == null) {
      throw ArgumentError('Missing nodeId for remove_node suggestion');
    }

    removeNode(suggestion.nodeId!);
  }

  Future<void> _updateSuggestionStatus(
    String suggestionId,
    String status,
  ) async {
    try {
      final service = ref.read(aiSuggestionsServiceProvider);
      await service.updateStatus(
        suggestionId: suggestionId,
        userId: userId,
        status: status,
      );
    } catch (e) {
      _log.warning('Failed to update suggestion status: $e');
    }
  }

  /// Create a ghost node for a new AI suggestion with enhanced error handling and timeouts
  Future<String> createGhostNode(AiSuggestion suggestion) async {
    _log.info('🔍 createGhostNode called for suggestion ${suggestion.id}');

    // Pre-flight checks
    if (!_validateProviderState('createGhostNode')) {
      throw StateError('Provider not in valid state for ghost node creation');
    }

    // Check if creation should be skipped due to coordination
    if (_shouldSkipGhostCreation(suggestion)) {
      final existingGhost = _findGhostNodeBySuggestion(suggestion.id);
      if (existingGhost != null) {
        return existingGhost.id;
      }

      // FALLBACK: If coordination expected existing ghost but none found,
      // fall back to creating the ghost node to prevent race condition failures
      _log.warning(
        'Ghost creation was coordinated but no existing ghost found for ${suggestion.id}. Falling back to creation.',
      );
      _logError('Coordination race condition detected', null, {
        'suggestionId': suggestion.id,
        'suggestionOp': suggestion.op,
        'isCoordinated': _isCoordinatedWithQueue,
      });
      // Continue with creation instead of throwing error
    }

    final payload = suggestion.payload;
    _log.info('   - payload: $payload');
    if (payload == null) {
      _incrementFailureCount();
      throw ArgumentError('Missing payload for ghost node creation');
    }

    final type = payload['type']?.toString();
    final label = payload['label']?.toString();
    final config = payload['config'] as Map<String, dynamic>?;

    _log.info('   - type: $type');
    _log.info('   - label: $label');
    _log.info('   - config: $config');

    if (type == null || type.isEmpty) {
      _incrementFailureCount();
      throw ArgumentError('Missing or empty type in ghost node payload');
    }

    _log.info('Creating ghost node for suggestion ${suggestion.id}: $type');
    _log.info('   - Current graph nodes before: ${state.nodes.length}');

    try {
      // Timeout-wrapped ghost node creation
      final nodeId = await _executeWithTimeout(
        () => _createGhostNodeInternal(suggestion, type, label, config),
        _operationTimeout,
        'Ghost node creation for ${suggestion.id}',
      );

      _resetFailureCount(); // Reset on successful creation
      _log.info('🔍 Ghost node created with ID: $nodeId');
      _log.info('   - Graph nodes count after: ${state.nodes.length}');
      _log.info('   - Ghost nodes count: ${ghostNodes.length}');

      return nodeId;
    } catch (e) {
      _incrementFailureCount();
      _logError(
        'Failed to create ghost node for suggestion ${suggestion.id}',
        e,
        {
          'suggestionId': suggestion.id,
          'suggestionOp': suggestion.op,
          'type': type,
          'consecutiveFailures': _consecutiveFailures,
        },
      );
      rethrow;
    }
  }

  /// Internal ghost node creation with provider state validation
  Future<String> _createGhostNodeInternal(
    AiSuggestion suggestion,
    String type,
    String? label,
    Map<String, dynamic>? config,
  ) async {
    // Double-check provider state before async operation
    if (!_validateProviderState('_createGhostNodeInternal')) {
      throw Exception('Provider state invalid during ghost node creation');
    }

    final nodeId = await addNode(
      type: type,
      label: label,
      config: config,
      isSuggestion: true,
      suggestionId: suggestion.id,
      suggestionSequence: suggestion.seq,
    );

    // Validate state after async operation
    if (!_validateProviderState('_createGhostNodeInternal_post')) {
      _log.warning(
        'Provider state changed during ghost node creation, but operation completed',
      );
    }

    return nodeId;
  }

  /// Find a ghost node by its associated suggestion ID
  SimpleNode? _findGhostNodeBySuggestion(String suggestionId) {
    try {
      return state.nodes.firstWhere(
        (node) => node.isSuggestion && node.suggestionId == suggestionId,
      );
    } catch (e) {
      return null;
    }
  }

  /// Remove a ghost node (when suggestion is rejected)
  Future<void> _removeGhostNode(String nodeId) async {
    try {
      final ghostNode = state.byId[nodeId];
      if (ghostNode == null) {
        _log.warning('Attempted to remove non-existent ghost node: $nodeId');
        return;
      }

      if (!ghostNode.isSuggestion) {
        _log.warning(
          'Attempted to remove non-ghost node via ghost removal: $nodeId',
        );
        return;
      }

      // Remove from local state (no remote sync needed for ghost nodes)
      final newGraph = state.copyWith(
        nodes: state.nodes.where((n) => n.id != nodeId).toList(),
        edges: state.edges
            .where((e) => e.from != nodeId && e.to != nodeId)
            .toList(),
      );

      state = newGraph;
      _writeLinearEdges();
      _log.info('Removed ghost node: $nodeId');
    } catch (e) {
      _log.severe('Failed to remove ghost node $nodeId: $e');
    }
  }

  /// Monitor for new createNode suggestions and auto-create ghost nodes
  void handleNewSuggestion(AiSuggestion suggestion) {
    // Only handle new node suggestions (nodeId == null)
    if ((suggestion.op == 'add_node' || suggestion.op == 'createNode') &&
        suggestion.nodeId == null) {
      // Check coordination before auto-creating ghost nodes
      if (_shouldSkipGhostCreation(suggestion)) {
        _log.info(
          'Skipping auto-creation of ghost node for suggestion ${suggestion.id} due to coordination',
        );
        return;
      }
      _handleCreateNodeSuggestion(suggestion);
    }
  }

  /// Handle suggestion updates and status changes
  void handleSuggestionUpdate(
    AiSuggestion oldSuggestion,
    AiSuggestion newSuggestion,
  ) {
    // Handle new node suggestion updates (nodeId == null)
    if ((newSuggestion.op == 'add_node' || newSuggestion.op == 'createNode') &&
        newSuggestion.nodeId == null) {
      _handleCreateNodeSuggestionUpdate(oldSuggestion, newSuggestion);
    }
  }

  /// Handle suggestion removal
  void handleSuggestionRemoval(AiSuggestion suggestion) {
    // Only handle new node suggestion removals (nodeId == null)
    if ((suggestion.op == 'add_node' || suggestion.op == 'createNode') &&
        suggestion.nodeId == null) {
      final ghostNode = _findGhostNodeBySuggestion(suggestion.id);
      if (ghostNode != null) {
        _log.info(
          'Removing ghost node for deleted suggestion: ${suggestion.id}',
        );
        Future.microtask(() async {
          try {
            await _removeGhostNode(ghostNode.id);
          } catch (e) {
            _log.warning(
              'Failed to remove ghost node for deleted suggestion ${suggestion.id}: $e',
            );
          }
        });
      }
    }
  }

  /// Handle createNode suggestion creation and updates
  void _handleCreateNodeSuggestion(AiSuggestion suggestion) {
    if (suggestion.status == 'proposed') {
      // Check if ghost node already exists for this suggestion
      final existingGhost = _findGhostNodeBySuggestion(suggestion.id);
      if (existingGhost == null) {
        // Create ghost node asynchronously
        Future.microtask(() async {
          try {
            await createGhostNode(suggestion);
            _log.info(
              'Created ghost node for new suggestion: ${suggestion.id}',
            );
          } catch (e) {
            _log.warning(
              'Failed to create ghost node for suggestion ${suggestion.id}: $e',
            );
          }
        });
      }
    } else if (!ProgramConstants.activeSuggestionStatuses.contains(
      suggestion.status,
    )) {
      // Remove ghost node if suggestion is no longer active
      final ghostNode = _findGhostNodeBySuggestion(suggestion.id);
      if (ghostNode != null) {
        _log.info(
          'Removing ghost node for inactive suggestion: ${suggestion.id} (${suggestion.status})',
        );
        Future.microtask(() async {
          try {
            await _removeGhostNode(ghostNode.id);
          } catch (e) {
            _log.warning(
              'Failed to remove ghost node for inactive suggestion ${suggestion.id}: $e',
            );
          }
        });
      }
    }
  }

  /// Handle createNode suggestion status changes
  void _handleCreateNodeSuggestionUpdate(
    AiSuggestion oldSuggestion,
    AiSuggestion newSuggestion,
  ) {
    final ghostNode = _findGhostNodeBySuggestion(newSuggestion.id);

    // If status changed from active to inactive, remove ghost node
    if (ProgramConstants.activeSuggestionStatuses.contains(
          oldSuggestion.status,
        ) &&
        !ProgramConstants.activeSuggestionStatuses.contains(
          newSuggestion.status,
        )) {
      if (ghostNode != null) {
        _log.info(
          'Removing ghost node for deactivated suggestion: ${newSuggestion.id} (${oldSuggestion.status} -> ${newSuggestion.status})',
        );
        Future.microtask(() async {
          try {
            await _removeGhostNode(ghostNode.id);
          } catch (e) {
            _log.warning(
              'Failed to remove ghost node for deactivated suggestion ${newSuggestion.id}: $e',
            );
          }
        });
      }
    }
    // If status changed from inactive to active, create ghost node
    else if (!ProgramConstants.activeSuggestionStatuses.contains(
          oldSuggestion.status,
        ) &&
        ProgramConstants.activeSuggestionStatuses.contains(
          newSuggestion.status,
        )) {
      if (ghostNode == null) {
        _log.info(
          'Creating ghost node for reactivated suggestion: ${newSuggestion.id} (${oldSuggestion.status} -> ${newSuggestion.status})',
        );
        Future.microtask(() async {
          try {
            await createGhostNode(newSuggestion);
          } catch (e) {
            _log.warning(
              'Failed to create ghost node for reactivated suggestion ${newSuggestion.id}: $e',
            );
          }
        });
      }
    }
  }

  /// Get all ghost nodes in the current graph
  @override
  List<SimpleNode> get ghostNodes {
    return state.nodes.where((node) => node.isSuggestion).toList();
  }

  /// Get all regular (non-ghost) nodes in the current graph
  List<SimpleNode> get regularNodes {
    return state.nodes.where((node) => !node.isSuggestion).toList();
  }

  /// Clean up orphaned ghost nodes that no longer have associated active suggestions
  Future<void> cleanupOrphanedGhostNodes(
    List<AiSuggestion> activeSuggestions,
  ) async {
    try {
      // When coordinated with Queue System, be more conservative about cleanup
      // to avoid removing nodes that are being processed by the Queue System
      if (_isCoordinatedWithQueue) {
        _log.info(
          'Skipping aggressive orphaned cleanup while coordinated with Queue System',
        );

        // Only clean up nodes that are definitely problematic:
        // 1. Have suggestion IDs that don't exist in ANY suggestions (not just filtered ones)
        // 2. Have been around for more than a reasonable time (to avoid race conditions)
        final allActiveSuggestionIds = activeSuggestions
            .map((s) => s.id)
            .toSet();

        final definitivelyOrphanedNodes = state.nodes
            .where(
              (node) =>
                  node.isSuggestion &&
                  node.suggestionId != null &&
                  !allActiveSuggestionIds.contains(node.suggestionId),
            )
            .toList();

        if (definitivelyOrphanedNodes.isNotEmpty) {
          _log.info(
            'Found ${definitivelyOrphanedNodes.length} definitively orphaned ghost nodes (not in any suggestions)',
          );
          for (final ghostNode in definitivelyOrphanedNodes) {
            try {
              await _removeGhostNode(ghostNode.id);
              _log.info(
                'Cleaned up definitively orphaned ghost node: ${ghostNode.id} (suggestion: ${ghostNode.suggestionId})',
              );
            } catch (e) {
              _log.warning(
                'Failed to cleanup definitively orphaned ghost node ${ghostNode.id}: $e',
              );
            }
          }
        }
        return;
      }

      // Normal cleanup when not coordinated
      final activeSuggestionIds = activeSuggestions
          .where(
            (s) =>
                (s.op == 'add_node' || s.op == 'createNode') &&
                s.nodeId == null,
          )
          .map((s) => s.id)
          .toSet();

      final orphanedGhostNodes = state.nodes
          .where(
            (node) =>
                node.isSuggestion &&
                node.suggestionId != null &&
                !activeSuggestionIds.contains(node.suggestionId),
          )
          .toList();

      if (orphanedGhostNodes.isNotEmpty) {
        _log.info(
          'Found ${orphanedGhostNodes.length} orphaned ghost nodes, cleaning up',
        );

        for (final ghostNode in orphanedGhostNodes) {
          try {
            await _removeGhostNode(ghostNode.id);
            _log.info(
              'Cleaned up orphaned ghost node: ${ghostNode.id} (suggestion: ${ghostNode.suggestionId})',
            );
          } catch (e) {
            _log.warning(
              'Failed to cleanup orphaned ghost node ${ghostNode.id}: $e',
            );
          }
        }
      }
    } catch (e) {
      _log.warning('Error during ghost node cleanup: $e');
    }
  }

  /// Force sync ghost nodes with current active suggestions (useful for initialization)
  Future<void> syncGhostNodesWithSuggestions(
    List<AiSuggestion> allSuggestions,
  ) async {
    // Set coordination flag during sync to prevent interference
    final wasCoordinated = _isCoordinatedWithQueue;
    enableQueueCoordination();

    try {
      _log.info(
        '🔍 syncGhostNodesWithSuggestions starting with coordination enabled',
      );
      _log.info('   - allSuggestions count: ${allSuggestions.length}');

      final createNodeSuggestions = allSuggestions
          .where(
            (s) =>
                (s.op == 'add_node' || s.op == 'createNode') &&
                s.nodeId == null &&
                ProgramConstants.activeSuggestionStatuses.contains(s.status),
          )
          .toList();

      _log.info(
        '   - createNodeSuggestions count: ${createNodeSuggestions.length}',
      );
      _log.info('   - existing ghost nodes: ${ghostNodes.length}');

      // Clean up orphaned ghost nodes first
      await cleanupOrphanedGhostNodes(createNodeSuggestions);

      // Create missing ghost nodes (respecting queue coordination)
      for (final suggestion in createNodeSuggestions) {
        final existingGhost = _findGhostNodeBySuggestion(suggestion.id);
        if (existingGhost == null) {
          // Check if we should skip due to coordination
          if (_shouldSkipGhostCreation(suggestion)) {
            _log.info(
              'Skipping ghost creation for suggestion ${suggestion.id} - coordinated with Queue System',
            );
            continue;
          }

          try {
            _log.info(
              '🔍 Creating ghost node for suggestion: ${suggestion.id}',
            );
            await createGhostNode(suggestion);
            _log.info(
              'Created missing ghost node for suggestion: ${suggestion.id}',
            );
          } catch (e) {
            _log.warning(
              'Failed to create missing ghost node for suggestion ${suggestion.id}: $e',
            );
          }
        } else {
          _log.info(
            'Ghost node already exists for suggestion: ${suggestion.id}',
          );
        }
      }

      _log.info('🔍 syncGhostNodesWithSuggestions completed');
      _log.info('   - final ghost nodes count: ${ghostNodes.length}');
    } catch (e) {
      _log.warning('Error during ghost node sync: $e');
    } finally {
      // Reset coordination flag with timeout-based fallback
      Future.delayed(const Duration(seconds: 5), () {
        if (ref.mounted) {
          try {
            if (wasCoordinated) {
              enableQueueCoordination();
            } else {
              disableQueueCoordination();
            }
            _log.info('Coordination state reset after sync timeout');
          } catch (e) {
            _logError('Failed to reset coordination after timeout', e, {
              'wasCoordinated': wasCoordinated,
              'timeoutSeconds': 5,
            });
            // Fallback to recovery reset
            resetCoordinationWithRecovery();
          }
        }
      });
    }
  }
}
