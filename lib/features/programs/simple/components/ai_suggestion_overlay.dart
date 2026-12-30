import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/providers/ai_suggestions_provider.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/candy/candy.dart';

/// Simple priority levels for UI display purposes
enum SuggestionPriority { low, normal, high, urgent }

/// Overlay component that displays AI suggestions for nodes
class AiSuggestionOverlay extends ConsumerWidget {
  final String programId;
  final String nodeId;
  final Widget child;

  const AiSuggestionOverlay({
    super.key,
    required this.programId,
    required this.nodeId,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(aiSuggestionsProvider(programId));
    final graph = ref.watch(simpleGraphProvider(programId));

    // Check if this is a ghost node
    final node = graph.byId[nodeId];
    final isGhostNode = node?.isSuggestion ?? false;

    // Get suggestions for this node (either by nodeId or by suggestionId for ghost nodes)
    final nodeSuggestions = suggestions.where((s) {
      if (s.status != 'proposed') {
        return false;
      }

      // For ghost nodes, match by suggestionId
      if (isGhostNode && node?.suggestionId != null) {
        return s.id == node!.suggestionId;
      }

      // For regular nodes, match by nodeId
      return s.nodeId == nodeId;
    }).toList();

    if (nodeSuggestions.isEmpty && !isGhostNode) {
      return child;
    }

    return Stack(
      children: [
        // Original child with suggestion glow effect
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: _getSuggestionGlowColor(nodeSuggestions, isGhostNode),
                blurRadius: isGhostNode ? 12 : 8,
                spreadRadius: isGhostNode ? 3 : 2,
              ),
            ],
          ),
          child: child,
        ),

        // Suggestion badge (show for both ghost nodes and nodes with suggestions)
        if (nodeSuggestions.isNotEmpty || isGhostNode)
          Positioned(
            top: -8,
            right: -8,
            child: _SuggestionBadge(
              count: nodeSuggestions.isNotEmpty ? nodeSuggestions.length : 1,
              priority: _getHighestPriority(nodeSuggestions, isGhostNode),
              isGhostNode: isGhostNode,
            ),
          ),

        // Suggestion preview overlay (shown on hover/tap)
        if (nodeSuggestions.isNotEmpty || isGhostNode)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _showSuggestionDialog(
                context,
                ref,
                nodeSuggestions,
                isGhostNode,
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: Colors.transparent,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Color _getSuggestionGlowColor(
    List<AiSuggestion> suggestions,
    bool isGhostNode,
  ) {
    if (isGhostNode) {
      // Ghost nodes get a distinct purple/cyan glow
      return Colors.cyan.withValues(alpha: 0.7);
    }

    final priority = _getHighestPriority(suggestions, isGhostNode);
    return switch (priority) {
      SuggestionPriority.urgent => Colors.red.withValues(alpha: 0.6),
      SuggestionPriority.high => Colors.orange.withValues(alpha: 0.5),
      SuggestionPriority.normal => Colors.blue.withValues(alpha: 0.4),
      SuggestionPriority.low => Colors.green.withValues(alpha: 0.3),
    };
  }

  SuggestionPriority _getHighestPriority(
    List<AiSuggestion> suggestions,
    bool isGhostNode,
  ) {
    // Ghost nodes are always high priority
    if (isGhostNode) {
      return SuggestionPriority.high;
    }

    // For now, determine priority based on operation type
    // This could be enhanced to use actual priority data from suggestions
    for (final suggestion in suggestions) {
      switch (suggestion.op) {
        case 'remove_node':
        case 'deleteNode':
          return SuggestionPriority.urgent;
        case 'update_node':
        case 'updateNode':
        case 'setField':
          return SuggestionPriority.normal;
        case 'add_node':
        case 'createNode':
          return SuggestionPriority.high;
        default:
          continue;
      }
    }
    return SuggestionPriority.low;
  }

  void _showSuggestionDialog(
    BuildContext context,
    WidgetRef ref,
    List<AiSuggestion> suggestions,
    bool isGhostNode,
  ) {
    showDialog(
      context: context,
      builder: (context) => AiSuggestionDialog(
        programId: programId,
        nodeId: nodeId,
        suggestions: suggestions,
        isGhostNode: isGhostNode,
      ),
    );
  }
}

/// Badge that shows the number of suggestions for a node
class _SuggestionBadge extends StatelessWidget {
  final int count;
  final SuggestionPriority priority;
  final bool isGhostNode;

  const _SuggestionBadge({
    required this.count,
    required this.priority,
    this.isGhostNode = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: _getBadgeColor(),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Center(
        child: isGhostNode
            ? const Icon(Icons.auto_awesome, color: Colors.white, size: 14)
            : Text(
                count.toString(),
                style: SimpleProgramTheme.suggestionBadgeCount(context),
              ),
      ),
    );
  }

  Color _getBadgeColor() {
    if (isGhostNode) {
      return Colors.cyan;
    }

    return switch (priority) {
      SuggestionPriority.urgent => Colors.red,
      SuggestionPriority.high => Colors.orange,
      SuggestionPriority.normal => Colors.blue,
      SuggestionPriority.low => Colors.green,
    };
  }
}

/// Dialog that shows all suggestions for a node with accept/reject actions
class AiSuggestionDialog extends ConsumerWidget {
  final String programId;
  final String nodeId;
  final List<AiSuggestion> suggestions;
  final bool isGhostNode;

  const AiSuggestionDialog({
    super.key,
    required this.programId,
    required this.nodeId,
    required this.suggestions,
    this.isGhostNode = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dialog(
      child: Container(
        width: 400,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(
                  isGhostNode ? Icons.auto_awesome : Icons.lightbulb_outline,
                  color: isGhostNode
                      ? SimpleProgramTheme.editorAccent(context)
                      : SimpleProgramTheme.editorAccent(context),
                ),
                const SizedBox(width: 8),
                Text(
                  isGhostNode ? 'Ghost Node' : 'AI Suggestions',
                  style: SimpleProgramTheme.suggestionDialogTitle(context),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Content based on node type
            if (isGhostNode && suggestions.isEmpty)
              _GhostNodeContent(
                nodeId: nodeId,
                onAccept: () => _acceptGhostNode(ref, context),
                onReject: () => _rejectGhostNode(ref, context),
                onRegenerate: () => _regenerateGhostNode(ref, context),
              )
            else
              // Suggestions list
              ...suggestions.map(
                (suggestion) => _SuggestionCard(
                  suggestion: suggestion,
                  onAccept: () => _acceptSuggestion(ref, suggestion, context),
                  onReject: () => _rejectSuggestion(ref, suggestion, context),
                  onRegenerate: () =>
                      _regenerateSuggestion(ref, suggestion, context),
                  isGhostNode: isGhostNode,
                ),
              ),

            const SizedBox(height: 16),

            // Bulk actions (only for regular suggestions, not ghost nodes)
            if (suggestions.length > 1 && !isGhostNode) ...[
              const Divider(),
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
        LocalNotification.showSuccess(
          isGhostNode
              ? 'Ghost node converted successfully'
              : 'Suggestion applied successfully',
        );
        Navigator.of(context).pop();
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
        LocalNotification.showInfo(
          isGhostNode ? 'Ghost node removed' : 'Suggestion rejected',
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to reject suggestion: $e');
      }
    }
  }

  Future<void> _regenerateSuggestion(
    WidgetRef ref,
    AiSuggestion suggestion,
    BuildContext context,
  ) async {
    try {
      // Show regenerate prompt dialog
      final customPrompt = await _showRegeneratePromptDialog(context);
      if (customPrompt != null) {
        await ref
            .read(simpleGraphProvider(programId).notifier)
            .regenerateSuggestion(suggestion.id, customPrompt);
      }
    } catch (e) {
      // Handle error silently or show notification
    }
  }

  // Ghost node specific methods
  Future<void> _acceptGhostNode(WidgetRef ref, BuildContext context) async {
    try {
      final graph = ref.read(simpleGraphProvider(programId));
      final node = graph.byId[nodeId];

      if (node?.suggestionId != null) {
        // Find the suggestion for this ghost node
        final suggestions = ref.read(aiSuggestionsProvider(programId));
        final suggestion = suggestions.firstWhere(
          (s) => s.id == node!.suggestionId,
          orElse: () => throw StateError('Suggestion not found for ghost node'),
        );

        await ref
            .read(simpleGraphProvider(programId).notifier)
            .acceptSuggestion(suggestion);
      } else {
        throw StateError('Ghost node has no associated suggestion');
      }

      if (context.mounted) {
        LocalNotification.showSuccess('Ghost node converted successfully');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to convert ghost node: $e');
      }
    }
  }

  Future<void> _rejectGhostNode(WidgetRef ref, BuildContext context) async {
    try {
      final graph = ref.read(simpleGraphProvider(programId));
      final node = graph.byId[nodeId];

      if (node?.suggestionId != null) {
        // Find and reject the suggestion for this ghost node
        final suggestions = ref.read(aiSuggestionsProvider(programId));
        final suggestion = suggestions.firstWhere(
          (s) => s.id == node!.suggestionId,
          orElse: () => throw StateError('Suggestion not found for ghost node'),
        );

        await ref
            .read(simpleGraphProvider(programId).notifier)
            .rejectSuggestionWithCleanup(suggestion);
      } else {
        throw StateError('Ghost node has no associated suggestion');
      }

      if (context.mounted) {
        LocalNotification.showInfo('Ghost node removed');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to remove ghost node: $e');
      }
    }
  }

  Future<void> _regenerateGhostNode(WidgetRef ref, BuildContext context) async {
    try {
      final graph = ref.read(simpleGraphProvider(programId));
      final node = graph.byId[nodeId];

      if (node?.suggestionId != null) {
        // Show regenerate prompt dialog
        final customPrompt = await _showRegeneratePromptDialog(context);
        if (customPrompt != null) {
          await ref
              .read(simpleGraphProvider(programId).notifier)
              .regenerateSuggestion(node!.suggestionId!, customPrompt);
        }
      }
    } catch (e) {
      // Handle error silently or show notification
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
        LocalNotification.showSuccess('All suggestions applied');
        Navigator.of(context).pop();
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
        LocalNotification.showInfo('All suggestions rejected');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError('Failed to reject suggestions: $e');
      }
    }
  }

  /// Show a dialog to get custom regeneration prompt from user
  Future<String?> _showRegeneratePromptDialog(BuildContext context) async {
    return showDialog<String>(
      context: context,
      builder: (context) => const RegeneratePromptDialog(),
    );
  }
}

/// Card displaying a single suggestion with preview and actions
class _SuggestionCard extends StatelessWidget {
  final AiSuggestion suggestion;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onRegenerate;
  final bool isGhostNode;

  const _SuggestionCard({
    required this.suggestion,
    required this.onAccept,
    required this.onReject,
    required this.onRegenerate,
    this.isGhostNode = false,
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
            // Operation type and description
            Row(
              children: [
                _OperationIcon(operation: suggestion.op),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getOperationTitle(suggestion.op),
                        style: SimpleProgramTheme.suggestionCardTitle(context),
                      ),
                      Text(
                        _getOperationDescription(suggestion),
                        style: SimpleProgramTheme.suggestionCardBody(context)
                            .copyWith(
                              color: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.color,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Preview of changes (if applicable)
            if (suggestion.payload != null) ...[
              const SizedBox(height: 12),
              _SuggestionPreview(suggestion: suggestion),
            ],

            const SizedBox(height: 16),

            // Action buttons
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: onReject,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onRegenerate,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Regenerate'),
                ),
                const Spacer(),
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

  String _getOperationTitle(String op) {
    return switch (op) {
      'add_node' || 'createNode' => 'Add Node',
      'update_node' || 'updateNode' || 'setField' => 'Update Node',
      'remove_node' || 'deleteNode' => 'Remove Node',
      _ => 'Unknown Operation',
    };
  }

  String _getOperationDescription(AiSuggestion suggestion) {
    final payload = suggestion.payload;
    return switch (suggestion.op) {
      'add_node' || 'createNode' =>
        'Add a ${payload?['type'] ?? 'new'} node${payload?['label'] != null ? ' labeled "${payload!['label']}"' : ''}',
      'update_node' ||
      'updateNode' ||
      'setField' => 'Update node configuration',
      'remove_node' || 'deleteNode' => 'Remove this node from the graph',
      _ => 'Perform an operation on this node',
    };
  }
}

/// Icon representing different operation types
class _OperationIcon extends StatelessWidget {
  final String operation;

  const _OperationIcon({required this.operation});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (operation) {
      'add_node' || 'createNode' => (Icons.add_circle, ProgramTheme.success),
      'update_node' ||
      'updateNode' ||
      'setField' => (Icons.edit, SimpleProgramTheme.editorAccent(context)),
      'remove_node' ||
      'deleteNode' => (Icons.remove_circle, ProgramTheme.error),
      _ => (Icons.help, Colors.grey),
    };

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}

/// Preview of what the suggestion will change
class _SuggestionPreview extends StatelessWidget {
  final AiSuggestion suggestion;

  const _SuggestionPreview({required this.suggestion});

  @override
  Widget build(BuildContext context) {
    final payload = suggestion.payload;
    if (payload == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Preview of changes:',
            style: SimpleProgramTheme.suggestionActionLabel(context)
                .copyWith(color: Theme.of(context).textTheme.bodyMedium?.color),
          ),
          const SizedBox(height: 8),
          ...payload.entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.key}: ',
                    style: SimpleProgramTheme.suggestionActionLabel(context),
                  ),
                  Expanded(
                    child: Text(
                      _formatValue(entry.value),
                      style: SimpleProgramTheme.suggestionCardMeta(context)
                          .copyWith(
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatValue(dynamic value) {
    if (value is Map) {
      return value.entries
          .map((e) => '${e.key}: ${_formatValue(e.value)}')
          .join(', ');
    } else if (value is List) {
      return '[${value.map(_formatValue).join(', ')}]';
    } else {
      return value.toString();
    }
  }
}

/// Content specifically for ghost nodes without associated suggestions
class _GhostNodeContent extends StatelessWidget {
  final String nodeId;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onRegenerate;

  const _GhostNodeContent({
    required this.nodeId,
    required this.onAccept,
    required this.onReject,
    required this.onRegenerate,
  });

  @override
  Widget build(BuildContext context) {
    final accent = SimpleProgramTheme.editorAccent(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Ghost node info
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.auto_awesome, color: accent, size: 20),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI-Generated Node',
                        style: SimpleProgramTheme.suggestionCardTitle(context),
                      ),
                      Text(
                        'This node was created by AI and is waiting for your approval',
                        style: SimpleProgramTheme.suggestionCardBody(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Description
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: accent.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ghost Node',
                    style: SimpleProgramTheme.suggestionActionLabel(context),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This is a preview node created by AI. You can accept it to make it permanent, reject it to remove it, or regenerate it to get a different suggestion.',
                    style: SimpleProgramTheme.suggestionDetailBody(context),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Action buttons
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: onReject,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Remove'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ProgramTheme.error,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onRegenerate,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Regenerate'),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: onAccept,
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Accept'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog for collecting custom regeneration prompts from users
class RegeneratePromptDialog extends StatefulWidget {
  const RegeneratePromptDialog({super.key});

  @override
  State<RegeneratePromptDialog> createState() => _RegeneratePromptDialogState();
}

class _RegeneratePromptDialogState extends State<RegeneratePromptDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  static const int _maxLength = 500;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Container(
        width: MediaQuery.of(context).size.width > 500
            ? 500
            : MediaQuery.of(context).size.width * 0.9,
        constraints: const BoxConstraints(maxHeight: 600),
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Icon(Icons.refresh, color: ProgramTheme.warning, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Regenerate with Custom Prompt',
                      style: SimpleProgramTheme.suggestionDialogTitle(context),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: _isLoading
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Description
              Text(
                'Provide additional instructions to help the AI generate a better suggestion.',
                style: SimpleProgramTheme.suggestionDetailBody(context)
                    .copyWith(
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                    ),
              ),
              const SizedBox(height: 20),

              // Text input field
              TextFormField(
                controller: _controller,
                enabled: !_isLoading,
                maxLength: _maxLength,
                maxLines: 4,
                decoration: CandyStyle.decorate(
                  const InputDecoration(
                    labelText: 'Custom Instructions',
                    hintText: 'e.g., "Make it more efficient", "Add error handling", "Use a different approach"...',
                    helperText: 'Describe what you want to change or improve',
                    alignLabelWithHint: true,
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please provide some instructions for regeneration';
                  }
                  if (value.trim().length < 10) {
                    return 'Please provide more detailed instructions (at least 10 characters)';
                  }
                  return null;
                },
                onChanged: (value) {
                  // Trigger rebuild to update button state
                  setState(() {});
                },
              ),
              const SizedBox(height: 20),

              // Character count and tip
              Row(
                children: [
                  Text(
                    '${_controller.text.length}/$_maxLength characters',
                    style: SimpleProgramTheme.pickerMuted(context),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tips_and_updates,
                          size: 16,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Be specific for better results',
                            style: SimpleProgramTheme.pickerMuted(context)
                                .copyWith(fontStyle: FontStyle.italic),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isLoading || _controller.text.trim().isEmpty
                          ? null
                          : _submitPrompt,
                      child: _isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Regenerate'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitPrompt() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // Simulate slight delay for better UX
      await Future.delayed(const Duration(milliseconds: 300));

      if (mounted) {
        Navigator.of(context).pop(_controller.text.trim());
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        LocalNotification.showError('Error: $e');
      }
    }
  }
}
