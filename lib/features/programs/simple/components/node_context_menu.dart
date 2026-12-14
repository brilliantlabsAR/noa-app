import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/providers/ai_suggestions_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Context menu for nodes in the simple graph editor
class NodeContextMenu extends ConsumerWidget {
  final String programId;
  final SimpleNode node;
  final Offset position;
  final VoidCallback onClose;

  const NodeContextMenu({
    super.key,
    required this.programId,
    required this.node,
    required this.position,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(aiSuggestionsProvider(programId));
    final nodeSuggestions = suggestions
        .where((s) => s.nodeId == node.id && s.status == 'proposed')
        .toList();

    return Stack(
      children: [
        // Backdrop to close menu
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: Colors.transparent),
          ),
        ),

        // Context menu
        Positioned(
          left: position.dx,
          top: position.dy,
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 280,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline
                      .withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header with node info
                  _MenuHeader(node: node),
                  const Divider(height: 16),

                  // AI Actions (if suggestions available)
                  if (nodeSuggestions.isNotEmpty) ...[
                    _MenuSection(
                      title: 'AI Suggestions',
                      icon: Icons.auto_awesome,
                      children: [
                        _MenuItem(
                          icon: Icons.visibility,
                          label: 'View Suggestions (${nodeSuggestions.length})',
                          onTap: () =>
                              _viewSuggestions(context, ref, nodeSuggestions),
                          badge: nodeSuggestions.length.toString(),
                        ),
                        _MenuItem(
                          icon: Icons.check_circle,
                          label: 'Accept All Suggestions',
                          onTap: () => _acceptAllSuggestions(
                            context,
                            ref,
                            nodeSuggestions,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                  ],

                  // Common Actions
                  _MenuSection(
                    title: 'Actions',
                    icon: Icons.settings,
                    children: [
                      _MenuItem(
                        icon: Icons.play_arrow,
                        label: 'Run from Here',
                        shortcut: 'Ctrl+R',
                        onTap: () => _runFromNode(context, ref),
                      ),
                      _MenuItem(
                        icon: Icons.edit,
                        label: 'Edit Configuration',
                        shortcut: 'Ctrl+E',
                        onTap: () => _editNode(context, ref),
                      ),
                      _MenuItem(
                        icon: Icons.content_copy,
                        label: 'Duplicate Node',
                        shortcut: 'Ctrl+D',
                        onTap: () => _duplicateNode(context, ref),
                      ),
                      _MenuItem(
                        icon: Icons.delete,
                        label: 'Delete Node',
                        shortcut: 'Delete',
                        onTap: () => _deleteNode(context, ref),
                        destructive: true,
                      ),
                    ],
                  ),

                  // Node-type specific actions
                  ..._getNodeTypeSpecificSections(context, ref),

                  const Divider(height: 16),

                  // AI Actions
                  _MenuSection(
                    title: 'AI Assistant',
                    icon: Icons.psychology,
                    children: [
                      _MenuItem(
                        icon: Icons.lightbulb,
                        label: 'Request Suggestions',
                        onTap: () => _requestSuggestions(context, ref),
                      ),
                      _MenuItem(
                        icon: Icons.help,
                        label: 'Explain Node',
                        onTap: () => _explainNode(context, ref),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _getNodeTypeSpecificSections(
    BuildContext context,
    WidgetRef ref,
  ) {
    final sections = <Widget>[];

    switch (node.type) {
      case 'ai_text':
      case 'ai_image':
      case 'ai_translate':
      case 'ai_tool':
        sections.addAll([
          const Divider(height: 16),
          _MenuSection(
            title: 'AI Actions',
            icon: Icons.smart_toy,
            children: [
              _MenuItem(
                icon: Icons.preview,
                label: 'Test Prompt',
                onTap: () => _testPrompt(context, ref),
              ),
              _MenuItem(
                icon: Icons.history,
                label: 'View Results',
                onTap: () => _viewResults(context, ref),
              ),
            ],
          ),
        ]);
        break;

      case 'http_api':
        sections.addAll([
          const Divider(height: 16),
          _MenuSection(
            title: 'API Actions',
            icon: Icons.http,
            children: [
              _MenuItem(
                icon: Icons.send,
                label: 'Test Request',
                onTap: () => _testRequest(context, ref),
              ),
              _MenuItem(
                icon: Icons.code,
                label: 'View Response',
                onTap: () => _viewResponse(context, ref),
              ),
            ],
          ),
        ]);
        break;
    }

    return sections;
  }

  // Common Actions
  void _runFromNode(BuildContext context, WidgetRef ref) {
    onClose();
    try {
      // Get the current graph and find this node's index in topological order
      final graph = ref.read(simpleGraphProvider(programId));
      final order = graph.topologicalOrder;
      final nodeIndex = order.indexOf(node.id);

      if (nodeIndex == -1) {
        LocalNotification.showError('Node not found in execution order');
        return;
      }

      // Create a partial execution starting from this node
      ref.read(simpleProgramExecutorProvider).runFromNode(programId, node.id);

      LocalNotification.showInfo('Running program from "${node.label}"...');
    } catch (e) {
      LocalNotification.showError('Failed to run from node: $e');
    }
  }

  void _editNode(BuildContext context, WidgetRef ref) {
    onClose();
    // TODO: Implement node editing dialog
    LocalNotification.showInfo('Edit node dialog not yet implemented');
  }

  void _duplicateNode(BuildContext context, WidgetRef ref) {
    onClose();
    try {
      ref
          .read(simpleGraphProvider(programId).notifier)
          .addNode(
            type: node.type,
            label: '${node.label} (copy)',
            config: Map<String, dynamic>.from(node.config),
          );

      LocalNotification.showSuccess('Node duplicated successfully');
    } catch (e) {
      LocalNotification.showError('Failed to duplicate node: $e');
    }
  }

  void _deleteNode(BuildContext context, WidgetRef ref) {
    onClose();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Node'),
        content: Text('Are you sure you want to delete "${node.label}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              ref
                  .read(simpleGraphProvider(programId).notifier)
                  .removeNode(node.id);
              LocalNotification.showSuccess('Node deleted');
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  // AI Actions
  void _viewSuggestions(
    BuildContext context,
    WidgetRef ref,
    List<AiSuggestion> suggestions,
  ) {
    onClose();
    showDialog(
      context: context,
      builder: (context) => _SuggestionDetailDialog(
        programId: programId,
        nodeId: node.id,
        suggestions: suggestions,
      ),
    );
  }

  Future<void> _acceptAllSuggestions(
    BuildContext context,
    WidgetRef ref,
    List<AiSuggestion> suggestions,
  ) async {
    onClose();
    try {
      for (final suggestion in suggestions) {
        await ref
            .read(simpleGraphProvider(programId).notifier)
            .acceptSuggestion(suggestion);
      }

      if (context.mounted) {
        LocalNotification.showSuccess('All suggestions applied');
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to apply suggestions: $e');
      }
    }
  }

  void _requestSuggestions(BuildContext context, WidgetRef ref) {
    onClose();
    // TODO: Implement AI suggestion request
    LocalNotification.showInfo('AI suggestion request not yet implemented');
  }

  void _explainNode(BuildContext context, WidgetRef ref) {
    onClose();
    // TODO: Implement AI explanation
    LocalNotification.showInfo('AI explanation not yet implemented');
  }

  // Node-specific Actions
  void _testPrompt(BuildContext context, WidgetRef ref) {
    onClose();
    LocalNotification.showInfo('Testing AI prompt...');
  }

  void _viewResults(BuildContext context, WidgetRef ref) {
    onClose();
    LocalNotification.showInfo('Results viewer not yet implemented');
  }

  void _testRequest(BuildContext context, WidgetRef ref) {
    onClose();
    LocalNotification.showInfo('Testing HTTP request...');
  }

  void _viewResponse(BuildContext context, WidgetRef ref) {
    onClose();
    LocalNotification.showInfo('Response viewer not yet implemented');
  }
}

/// Header section showing node information
class _MenuHeader extends StatelessWidget {
  final SimpleNode node;

  const _MenuHeader({required this.node});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _getNodeTypeColor(node.type).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              _getNodeTypeIcon(node.type),
              color: _getNodeTypeColor(node.type),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.label,
                  style: SimpleProgramTheme.contextMenuTitle(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  node.type,
                  style: SimpleProgramTheme.contextMenuSubtitle(
                    context,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _getNodeTypeIcon(String type) {
    return switch (type) {
      'trigger' => Icons.play_arrow,
      'ai_text' => Icons.chat,
      'ai_image' => Icons.image,
      'ai_translate' => Icons.translate,
      'ai_tool' => Icons.build,
      'http_api' => Icons.http,
      'transform' => Icons.transform,
      'conditional' => Icons.fork_right,
      'for_each_loop' => Icons.loop,
      'wait_for' => Icons.timer,
      'merge' => Icons.merge,
      'filter' => Icons.filter_list,
      'transcribe' => Icons.mic,
      'device_control' => Icons.devices,
      _ => Icons.circle,
    };
  }

  Color _getNodeTypeColor(String type) {
    return switch (type) {
      'trigger' => Colors.green,
      'ai_text' || 'ai_image' || 'ai_translate' || 'ai_tool' => Colors.purple,
      'http_api' => Colors.blue,
      'transform' => Colors.orange,
      'conditional' => Colors.amber,
      'for_each_loop' => Colors.cyan,
      'wait_for' => Colors.grey,
      'merge' => Colors.indigo,
      'filter' => Colors.teal,
      'transcribe' => Colors.red,
      'device_control' => Colors.brown,
      _ => Colors.grey,
    };
  }
}

/// Section in the context menu with a title and children
class _MenuSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _MenuSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: Theme.of(context).textTheme.bodySmall?.color,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: SimpleProgramTheme.contextMenuItem(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
            ],
          ),
        ),
        ...children,
      ],
    );
  }
}

/// Individual menu item
class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? shortcut;
  final String? badge;
  final VoidCallback onTap;
  final bool destructive;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.shortcut,
    this.badge,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = destructive ? Theme.of(context).colorScheme.error : null;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: textColor ?? Theme.of(context).iconTheme.color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: SimpleProgramTheme.contextMenuBody(
                  context,
                  color: textColor,
                ),
              ),
            ),
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badge!,
                  style: SimpleProgramTheme.suggestionBadgeCount(context),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (shortcut != null)
              Text(
                shortcut!,
                style: SimpleProgramTheme.contextMenuSubtitle(
                  context,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Detailed dialog for viewing and managing suggestions
class _SuggestionDetailDialog extends ConsumerWidget {
  final String programId;
  final String nodeId;
  final List<AiSuggestion> suggestions;

  const _SuggestionDetailDialog({
    required this.programId,
    required this.nodeId,
    required this.suggestions,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dialog(
      child: Container(
        width: 500,
        height: 600,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: SimpleProgramTheme.editorAccent(context),
                ),
                const SizedBox(width: 8),
                Text(
                  'Node Suggestions',
                  style: SimpleProgramTheme.contextMenuDialogTitle(context),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Suggestions list
            Expanded(
              child: ListView.builder(
                itemCount: suggestions.length,
                itemBuilder: (context, index) => _SuggestionDetailCard(
                  suggestion: suggestions[index],
                  onAccept: () =>
                      _acceptSuggestion(ref, suggestions[index], context),
                  onReject: () =>
                      _rejectSuggestion(ref, suggestions[index], context),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Actions
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _rejectAll(ref, context),
                    child: const Text('Reject All'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _acceptAll(ref, context),
                    child: const Text('Accept All'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acceptSuggestion(
    WidgetRef ref,
    AiSuggestion suggestion,
    BuildContext context,
  ) async {
    try {
      await ref
          .read(simpleGraphProvider(programId).notifier)
          .acceptSuggestion(suggestion);

      if (context.mounted) {
        LocalNotification.showSuccess('Suggestion applied');
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to apply suggestion: $e');
      }
    }
  }

  Future<void> _rejectSuggestion(
    WidgetRef ref,
    AiSuggestion suggestion,
    BuildContext context,
  ) async {
    try {
      await ref
          .read(simpleGraphProvider(programId).notifier)
          .rejectSuggestionWithCleanup(suggestion);

      if (context.mounted) {
        LocalNotification.showInfo('Suggestion rejected');
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to reject suggestion: $e');
      }
    }
  }

  Future<void> _acceptAll(WidgetRef ref, BuildContext context) async {
    try {
      for (final suggestion in suggestions) {
        await ref
            .read(simpleGraphProvider(programId).notifier)
            .acceptSuggestion(suggestion);
      }

      if (context.mounted) {
        Navigator.of(context).pop();
        LocalNotification.showSuccess('All suggestions applied');
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to apply suggestions: $e');
      }
    }
  }

  Future<void> _rejectAll(WidgetRef ref, BuildContext context) async {
    try {
      for (final suggestion in suggestions) {
        await ref
            .read(simpleGraphProvider(programId).notifier)
            .rejectSuggestionWithCleanup(suggestion);
      }

      if (context.mounted) {
        Navigator.of(context).pop();
        LocalNotification.showInfo('All suggestions rejected');
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to reject suggestions: $e');
      }
    }
  }
}

/// Detailed card for individual suggestions
class _SuggestionDetailCard extends StatelessWidget {
  final AiSuggestion suggestion;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _SuggestionDetailCard({
    required this.suggestion,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _getOperationColor(context).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    _getOperationIcon(),
                    color: _getOperationColor(context),
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _getOperationTitle(),
                  style: SimpleProgramTheme.suggestionCardTitle(context),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Details
            if (suggestion.payload != null) ...[
              Text(
                'Changes:',
                style: SimpleProgramTheme.suggestionActionLabel(context)
                    .copyWith(
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                    ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _formatPayload(suggestion.payload!),
                  style: SimpleProgramTheme.contextMenuCode(context),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Actions
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: onReject,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: onAccept,
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Accept'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _getOperationIcon() {
    return switch (suggestion.op) {
      'add_node' || 'createNode' => Icons.add_circle,
      'update_node' || 'updateNode' || 'setField' => Icons.edit,
      'remove_node' || 'deleteNode' => Icons.remove_circle,
      _ => Icons.help,
    };
  }

  Color _getOperationColor(BuildContext context) {
    return switch (suggestion.op) {
      'add_node' || 'createNode' => ProgramTheme.success,
      'update_node' ||
      'updateNode' ||
      'setField' => SimpleProgramTheme.editorAccent(context),
      'remove_node' || 'deleteNode' => ProgramTheme.error,
      _ => Colors.grey,
    };
  }

  String _getOperationTitle() {
    return switch (suggestion.op) {
      'add_node' || 'createNode' => 'Add Node',
      'update_node' || 'updateNode' || 'setField' => 'Update Configuration',
      'remove_node' || 'deleteNode' => 'Remove Node',
      _ => 'Unknown Operation',
    };
  }

  String _formatPayload(Map<String, dynamic> payload) {
    return payload.entries
        .map((e) => '${e.key}: ${_formatValue(e.value)}')
        .join('\n');
  }

  String _formatValue(dynamic value) {
    if (value is Map) {
      return '{\n${value.entries.map((e) => '  ${e.key}: ${_formatValue(e.value)}').join('\n')}\n}';
    } else if (value is List) {
      return '[${value.map(_formatValue).join(', ')}]';
    } else if (value is String) {
      return '"$value"';
    } else {
      return value.toString();
    }
  }
}

/// Widget that handles context menu triggering
class NodeContextMenuWrapper extends ConsumerStatefulWidget {
  final String programId;
  final SimpleNode node;
  final Widget child;

  const NodeContextMenuWrapper({
    super.key,
    required this.programId,
    required this.node,
    required this.child,
  });

  @override
  ConsumerState<NodeContextMenuWrapper> createState() =>
      _NodeContextMenuWrapperState();
}

class _NodeContextMenuWrapperState
    extends ConsumerState<NodeContextMenuWrapper> {
  OverlayEntry? _overlayEntry;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onSecondaryTapDown: (details) => _showContextMenu(details.globalPosition),
      onLongPressStart: (details) => _showContextMenu(details.globalPosition),
      child: widget.child,
    );
  }

  void _showContextMenu(Offset position) {
    _removeOverlay();

    _overlayEntry = OverlayEntry(
      builder: (context) => NodeContextMenu(
        programId: widget.programId,
        node: widget.node,
        position: position,
        onClose: _removeOverlay,
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }
}
