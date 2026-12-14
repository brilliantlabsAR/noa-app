import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/programs/providers/ai_suggestions_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';

import 'ai_suggestion_overlay.dart';
import 'inline_node_editor.dart';
import 'node_context_menu.dart';

import 'package:noa/widgets/local_notification_overlay.dart';

/// Context menu action for node interactions
class ContextMenuAction {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  final bool isDestructive;

  const ContextMenuAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.color,
    this.isDestructive = false,
  });
}

/// Visual state of a node
enum NodeVisualState { normal, selected, error, executing, suggested, warning }

/// Configuration for inline editing behavior in BaseSimpleNode
class NodeInlineEditingConfig {
  final bool enabled;
  final bool autoExpand;
  final bool preferInlineOverModal;
  final InlineEditingConfig inlineConfig;
  final EdgeInsets editorPadding;

  const NodeInlineEditingConfig({
    this.enabled = true,
    this.autoExpand = false,
    this.preferInlineOverModal = true,
    this.inlineConfig = const InlineEditingConfig(),
    this.editorPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 6,
    ),
  });

  /// Create a configuration optimized for compact nodes
  const NodeInlineEditingConfig.compact()
    : enabled = true,
      autoExpand = false,
      preferInlineOverModal = true,
      inlineConfig = const InlineEditingConfig(
        autoSave: true,
        debounceDuration: Duration(milliseconds: 600),
        autoCollapseDelay: Duration(seconds: 3),
        showValidation: true,
        enableGestureRecognition: true,
        modalFallbackEnabled: true,
        autoExpandOnError: true,
        maxExpandedHeight: 300,
      ),
      editorPadding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6);

  /// Create a configuration optimized for detailed editing
  const NodeInlineEditingConfig.comprehensive()
    : enabled = true,
      autoExpand = true,
      preferInlineOverModal = true,
      inlineConfig = const InlineEditingConfig(
        autoSave: true,
        debounceDuration: Duration(milliseconds: 800),
        autoCollapseDelay: Duration(seconds: 8),
        showValidation: true,
        enableGestureRecognition: true,
        modalFallbackEnabled: true,
        autoExpandOnError: true,
        maxExpandedHeight: 500,
      ),
      editorPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8);

  /// Disable inline editing entirely
  const NodeInlineEditingConfig.disabled()
    : enabled = false,
      autoExpand = false,
      preferInlineOverModal = false,
      inlineConfig = const InlineEditingConfig(),
      editorPadding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4);

  /// Create a modified copy of the configuration
  NodeInlineEditingConfig copyWith({
    bool? enabled,
    bool? autoExpand,
    bool? preferInlineOverModal,
    InlineEditingConfig? inlineConfig,
    EdgeInsets? editorPadding,
  }) {
    return NodeInlineEditingConfig(
      enabled: enabled ?? this.enabled,
      autoExpand: autoExpand ?? this.autoExpand,
      preferInlineOverModal:
          preferInlineOverModal ?? this.preferInlineOverModal,
      inlineConfig: inlineConfig ?? this.inlineConfig,
      editorPadding: editorPadding ?? this.editorPadding,
    );
  }
}

/// Base foundation for all simple program nodes
///
/// This abstract widget provides:
/// - Real-time validation using ProgramConstants
/// - AI suggestion integration and visualization
/// - Touch-friendly gesture handling
/// - Accessibility support
/// - Visual state management (normal, selected, error, executing, suggested)
/// - Context menu support
/// - Optional inline editing capabilities
abstract class BaseSimpleNode extends ConsumerWidget {
  final SimpleNode node;
  final String programId;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final NodeInlineEditingConfig inlineEditingConfig;
  final int? reorderIndex;

  const BaseSimpleNode({
    super.key,
    required this.node,
    required this.programId,
    this.isSelected = false,
    this.onTap,
    this.onLongPress,
    this.inlineEditingConfig = const NodeInlineEditingConfig.compact(),
    this.reorderIndex,
  });

  /// Build the node header (title, type indicator, badges)
  Widget buildHeader(BuildContext context, WidgetRef ref);

  /// Build the node header icon
  Widget? buildHeaderIcon(BuildContext context, WidgetRef ref) => null;

  /// Build the node header actions/badges
  Widget? buildHeaderActions(BuildContext context, WidgetRef ref) => null;

  /// Build the node body (configuration fields, content)
  Widget buildBody(BuildContext context, WidgetRef ref);

  /// Build the node body with inline editing capabilities
  ///
  /// By default, this delegates to the standard buildBody method.
  /// Override this method to provide custom inline editing behavior.
  /// If this returns null, the standard buildBody will be used.
  Widget? buildInlineEditableBody(BuildContext context, WidgetRef ref) {
    // Default implementation uses the InlineNodeEditor wrapper
    if (!inlineEditingConfig.enabled) {
      return null; // Fall back to standard buildBody
    }

    return InlineNodeEditor(
      node: node,
      programId: programId,
      config: inlineEditingConfig.inlineConfig,
      initiallyExpanded: inlineEditingConfig.autoExpand,
      padding: inlineEditingConfig.editorPadding,
      reorderIndex: reorderIndex,
      leading: buildHeaderIcon(context, ref),
      trailing: buildHeaderActions(context, ref),
      onModalFallback: inlineEditingConfig.preferInlineOverModal
          ? null
          : (nodeParam) async {
              showModalEditor(context, ref);
            },
      onStateChanged: () {
        // Notify parent about editing state changes if needed
      },
    );
  }

  /// Show modal editor fallback
  void showModalEditor(BuildContext context, WidgetRef ref) {
    // Default modal editor implementation
    // Can be overridden by subclasses for custom modal editing
    LocalNotification.showInfo(
      'Modal editor for ${node.label} - implement in subclass',
    );
  }

  /// Get context menu actions for this node type
  List<ContextMenuAction> getContextActions(
    BuildContext context,
    WidgetRef ref,
  );

  /// Get visual state based on node validation and AI suggestions
  NodeVisualState getVisualState(BuildContext context, WidgetRef ref) {
    final validation = node.validate();
    final aiSuggestions = ref.watch(aiSuggestionsProvider(programId));

    // Check for validation errors (highest priority)
    if (!validation.isValid) {
      return NodeVisualState.error;
    }

    // Check for validation warnings
    if (validation.warnings.isNotEmpty) {
      return NodeVisualState.warning;
    }

    // Check if this is a ghost node (AI suggestion node)
    if (node.isSuggestion) {
      return NodeVisualState.suggested;
    }

    // Check for AI suggestions
    final activeSuggestions = aiSuggestions.where(
      (s) =>
          s.nodeId == node.id &&
          ProgramConstants.activeSuggestionStatuses.contains(s.status),
    );
    if (activeSuggestions.isNotEmpty) {
      return NodeVisualState.suggested;
    }

    // Check if selected
    if (isSelected) {
      return NodeVisualState.selected;
    }

    return NodeVisualState.normal;
  }

  /// Get theme colors for visual state
  NodeThemeData getThemeData(BuildContext context, NodeVisualState state) {
    final theme = Theme.of(context);

    switch (state) {
      case NodeVisualState.normal:
        return NodeThemeData(
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE0E0E0),
          textColor: theme.colorScheme.onSurface,
          shadowColor: Colors.black.withValues(alpha: 0.1),
        );
      case NodeVisualState.selected:
        return NodeThemeData(
          backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
          borderColor: theme.colorScheme.primary,
          textColor: theme.colorScheme.onSurface,
          shadowColor: theme.colorScheme.primary.withValues(alpha: 0.3),
        );
      case NodeVisualState.error:
        return NodeThemeData(
          backgroundColor: theme.colorScheme.error.withValues(alpha: 0.1),
          borderColor: theme.colorScheme.error,
          textColor: theme.colorScheme.onSurface,
          shadowColor: theme.colorScheme.error.withValues(alpha: 0.3),
        );
      case NodeVisualState.warning:
        return NodeThemeData(
          backgroundColor: Colors.orange.withValues(alpha: 0.1),
          borderColor: Colors.orange,
          textColor: theme.colorScheme.onSurface,
          shadowColor: Colors.orange.withValues(alpha: 0.3),
        );
      case NodeVisualState.executing:
        return NodeThemeData(
          backgroundColor: Colors.blue.withValues(alpha: 0.1),
          borderColor: Colors.blue,
          textColor: theme.colorScheme.onSurface,
          shadowColor: Colors.blue.withValues(alpha: 0.3),
        );
      case NodeVisualState.suggested:
        // Use cyan colors for ghost nodes, green for regular suggestion nodes
        final isGhostNode = node.isSuggestion;
        final suggestionColor = isGhostNode ? Colors.cyan : Colors.green;
        return NodeThemeData(
          backgroundColor: suggestionColor.withValues(alpha: 0.1),
          borderColor: suggestionColor,
          textColor: theme.colorScheme.onSurface,
          shadowColor: suggestionColor.withValues(alpha: 0.3),
        );
    }
  }

  /// Show rich context menu using overlay system
  void showContextMenu(BuildContext context, WidgetRef ref, Offset position) {
    // Use the rich NodeContextMenu with overlay system
    final overlayEntry = OverlayEntry(
      builder: (context) => NodeContextMenu(
        programId: programId,
        node: node,
        position: position,
        onClose: () {
          // This will be handled by the NodeContextMenu itself
        },
      ),
    );

    Overlay.of(context).insert(overlayEntry);
  }

  /// Handle node deletion
  void deleteNode(BuildContext context, WidgetRef ref) {
    final graphProvider = ref.read(simpleGraphProvider(programId).notifier);
    graphProvider.removeNode(node.id);
  }

  /// Handle node duplication
  void duplicateNode(BuildContext context, WidgetRef ref) {
    final graphProvider = ref.read(simpleGraphProvider(programId).notifier);
    graphProvider.addNode(
      type: node.type,
      label: '${node.label} (Copy)',
      config: Map<String, dynamic>.from(node.config),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visualState = getVisualState(context, ref);
    final themeData = getThemeData(context, visualState);
    final validation = node.validate();
    final aiSuggestions = ref.watch(aiSuggestionsProvider(programId));

    // Check for active AI suggestions for this node
    final hasAISuggestions = aiSuggestions.any(
      (s) =>
          s.nodeId == node.id &&
          ProgramConstants.activeSuggestionStatuses.contains(s.status),
    );

    // Try to use inline editable body if available and enabled
    final inlineEditableBody = buildInlineEditableBody(context, ref);
    final useInlineEditor =
        inlineEditableBody != null &&
        inlineEditingConfig.enabled &&
        !node.isSuggestion; // Ghost nodes use standard UI

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress != null
          ? () {
              onLongPress!();
            }
          : () {
              // Default context menu on long press
              final RenderBox renderBox =
                  context.findRenderObject() as RenderBox;
              final position = renderBox.localToGlobal(Offset.zero);
              showContextMenu(context, ref, position);
            },
      onSecondaryTapDown: (details) {
        // Right-click context menu
        showContextMenu(context, ref, details.globalPosition);
      },
      child: Semantics(
        label:
            '${node.type} node: ${node.label}${node.isSuggestion ? ' (AI Suggestion)' : ''}',
        hint: node.isSuggestion
            ? 'AI suggested node. Tap to accept, reject, or regenerate.'
            : validation.isValid
            ? 'Valid node'
            : 'Node has validation errors: ${validation.errors.join(', ')}',
        child: useInlineEditor
            ? _buildInlineEditableNode(
                context,
                ref,
                inlineEditableBody,
                themeData,
                validation,
                hasAISuggestions,
              )
            : _buildStandardNode(
                context,
                ref,
                themeData,
                validation,
                hasAISuggestions,
              ),
      ),
    );
  }

  /// Build the standard node layout (backwards compatible)
  Widget _buildStandardNode(
    BuildContext context,
    WidgetRef ref,
    NodeThemeData themeData,
    NodeValidationResult validation,
    bool hasAISuggestions,
  ) {
    return LayoutBuilder(
      builder: (context, parentConstraints) {
        final effectiveConstraints = _resolveNodeContainerConstraints(
          context,
          parentConstraints,
        );

        return ConstrainedBox(
          constraints: effectiveConstraints,
          child: Container(
            decoration: BoxDecoration(
              color: themeData.backgroundColor,
              border: Border.all(
                color: themeData.borderColor,
                width: node.isSuggestion ? 2.0 : (isSelected ? 2.0 : 1.0),
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: themeData.shadowColor,
                  blurRadius: isSelected || node.isSuggestion ? 8 : 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Ghost node actions at the top (if applicable)
                if (node.isSuggestion) _buildGhostActionButtons(context, ref),

                // Header section (simplified for ghost nodes)
                if (!node.isSuggestion)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: themeData.borderColor.withValues(alpha: 0.1),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(11),
                        topRight: Radius.circular(11),
                      ),
                    ),
                    child: Row(
                      children: [
                        // Drag handle if reorderIndex is provided
                        if (reorderIndex != null)
                          ReorderableDragStartListener(
                            index: reorderIndex!,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Icon(
                                Icons.drag_indicator,
                                size: 20,
                                color: Colors.black.withValues(alpha: 0.4),
                              ),
                            ),
                          ),

                        // Header icon/leading if available
                        if (buildHeaderIcon(context, ref) != null) ...[
                          buildHeaderIcon(context, ref)!,
                          const SizedBox(width: 8),
                        ],

                        Expanded(child: buildHeader(context, ref)),
                        // Status icons for non-ghost nodes
                        Wrap(
                          spacing: 8,
                          children: [
                            if (!validation.isValid)
                              Tooltip(
                                message: validation.errors.join('\\n'),
                                child: Icon(
                                  Icons.error_outline,
                                  color: Theme.of(context).colorScheme.error,
                                  size: 20,
                                ),
                              ),
                            if (validation.warnings.isNotEmpty)
                              Tooltip(
                                message: validation.warnings.join('\\n'),
                                child: const Icon(
                                  Icons.warning_outlined,
                                  color: Colors.orange,
                                  size: 20,
                                ),
                              ),
                            if (hasAISuggestions)
                              Tooltip(
                                message: 'AI suggestions available',
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.auto_awesome,
                                    color: Colors.white,
                                    size: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                // Header for ghost nodes (simplified)
                if (node.isSuggestion)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: buildHeader(context, ref),
                  ),

                // Body section
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: buildBody(context, ref),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Build the inline editable node layout
  Widget _buildInlineEditableNode(
    BuildContext context,
    WidgetRef ref,
    Widget inlineEditor,
    NodeThemeData themeData,
    NodeValidationResult validation,
    bool hasAISuggestions,
  ) {
    return LayoutBuilder(
      builder: (context, parentConstraints) {
        final effectiveConstraints = _resolveNodeContainerConstraints(
          context,
          parentConstraints,
        );

        return ConstrainedBox(
          constraints: effectiveConstraints,
          child: Container(
            decoration: BoxDecoration(
              color: themeData.backgroundColor,
              border: Border.all(
                color: themeData.borderColor,
                width: isSelected ? 2.0 : 1.0,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: themeData.shadowColor,
                  blurRadius: isSelected ? 8 : 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Inline editor with unified header replaces traditional body/header
                inlineEditor,
              ],
            ),
          ),
        );
      },
    );
  }

  BoxConstraints _resolveNodeContainerConstraints(
    BuildContext context,
    BoxConstraints parentConstraints,
  ) {
    double maxWidth = parentConstraints.maxWidth;

    if (!maxWidth.isFinite) {
      final mediaWidth = MediaQuery.sizeOf(context).width;
      maxWidth = mediaWidth.isFinite && mediaWidth > 0 ? mediaWidth - 32 : 360;
    }

    if (!maxWidth.isFinite || maxWidth <= 0) {
      maxWidth = 360;
    }

    if (maxWidth < 200) {
      return BoxConstraints(
        minWidth: maxWidth,
        maxWidth: maxWidth,
        minHeight: 80,
      );
    }

    return BoxConstraints(minWidth: 200, maxWidth: maxWidth, minHeight: 80);
  }

  /// Build prominent action buttons for ghost nodes with vertical layout
  Widget _buildGhostActionButtons(BuildContext context, WidgetRef ref) {
    if (!node.isSuggestion || node.suggestionId == null) {
      return const SizedBox.shrink();
    }

    final graphNotifier = ref.read(simpleGraphProvider(programId).notifier);
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.all(8), // Reduced margins to fix spacing
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // AI Suggestion Banner with info icon
          Stack(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.cyan.withValues(alpha: 0.1),
                      Colors.cyan.withValues(alpha: 0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.cyan.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Colors.cyan,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AI Suggested',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.cyan.shade700,
                            ),
                          ),
                          Text(
                            'Review and choose an action',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.textTheme.bodySmall?.color
                                  ?.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Info icon in bottom-right corner
              Positioned(
                bottom: 4,
                right: 4,
                child: Tooltip(
                  message:
                      'AI suggested this node based on your program context',
                  child: Icon(
                    Icons.info_outline,
                    size: 12,
                    color: Colors.cyan.shade600.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10), // Slightly reduced spacing
          // Action Buttons Row - 3 equal columns with icons only
          Row(
            children: [
              // Use Button (Accept)
              Expanded(
                child: Tooltip(
                  message: 'Use this AI suggestion',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          _acceptGhostNode(context, ref, graphNotifier),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          border: Border.all(color: Colors.green.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.check,
                          color: Colors.green.shade600,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // Regenerate Button
              Expanded(
                child: Tooltip(
                  message: 'Regenerate with custom prompt',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          _showRegeneratePrompt(context, ref, graphNotifier),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.cyan.shade50,
                          border: Border.all(color: Colors.cyan.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.refresh,
                          color: Colors.cyan.shade600,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // Reject Button
              Expanded(
                child: Tooltip(
                  message: 'Reject this suggestion',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          _rejectGhostNode(context, ref, graphNotifier),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          border: Border.all(color: Colors.red.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.close,
                          color: Colors.red.shade600,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Accept the ghost node suggestion
  Future<void> _acceptGhostNode(
    BuildContext context,
    WidgetRef ref,
    dynamic graphNotifier,
  ) async {
    if (node.suggestionId == null) return;

    try {
      // Find the suggestion object
      final suggestions = ref.read(aiSuggestionsProvider(programId));
      final suggestion = suggestions.firstWhere(
        (s) => s.id == node.suggestionId,
        orElse: () => throw StateError('Suggestion not found'),
      );

      await graphNotifier.acceptSuggestion(suggestion);

      if (context.mounted) {
        LocalNotification.showSuccess(
          'Suggestion accepted',
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError(
          'Failed to accept suggestion: $e',
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  /// Show regenerate prompt dialog and handle the response
  Future<void> _showRegeneratePrompt(
    BuildContext context,
    WidgetRef ref,
    dynamic graphNotifier,
  ) async {
    try {
      // Show the regenerate prompt dialog
      final customPrompt = await showDialog<String>(
        context: context,
        builder: (context) => const RegeneratePromptDialog(),
      );

      if (customPrompt != null && node.suggestionId != null) {
        await graphNotifier.regenerateSuggestion(
          node.suggestionId!,
          customPrompt,
        );

        if (context.mounted) {
          LocalNotification.showInfo(
            'Regenerating suggestion with your feedback...',
            duration: const Duration(seconds: 3),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError(
          'Failed to regenerate suggestion: $e',
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  /// Reject the ghost node suggestion
  Future<void> _rejectGhostNode(
    BuildContext context,
    WidgetRef ref,
    dynamic graphNotifier,
  ) async {
    if (node.suggestionId == null) return;

    try {
      await graphNotifier.rejectSuggestion(node.suggestionId!);

      if (context.mounted) {
        LocalNotification.showWarning(
          'Suggestion rejected',
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      if (context.mounted) {
        LocalNotification.showError(
          'Failed to reject suggestion: $e',
          duration: const Duration(seconds: 3),
        );
      }
    }
  }
}

/// Theme data for node appearance
class NodeThemeData {
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;
  final Color shadowColor;

  const NodeThemeData({
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
    required this.shadowColor,
  });
}

/// Default context actions available for all nodes
mixin DefaultNodeActions on BaseSimpleNode {
  @override
  List<ContextMenuAction> getContextActions(
    BuildContext context,
    WidgetRef ref,
  ) {
    return [
      ContextMenuAction(
        label: 'Edit',
        icon: Icons.edit,
        onTap: () => _editNode(context, ref),
      ),
      ContextMenuAction(
        label: 'Duplicate',
        icon: Icons.copy,
        onTap: () => duplicateNode(context, ref),
      ),
      ContextMenuAction(
        label: 'Delete',
        icon: Icons.delete,
        onTap: () => deleteNode(context, ref),
        color: Colors.red,
        isDestructive: true,
      ),
    ];
  }

  void _editNode(BuildContext context, WidgetRef ref) {
    // TODO: Open edit modal/dialog for node configuration
    // This would typically open a form to edit the node's config
    LocalNotification.showInfo(
      'Edit ${node.label} - TODO: Implement edit dialog',
    );
  }
}

/// Helper widget for displaying node field values
class NodeFieldDisplay extends StatelessWidget {
  final String label;
  final String value;
  final bool isRequired;
  final bool hasError;

  const NodeFieldDisplay({
    super.key,
    required this.label,
    required this.value,
    this.isRequired = false,
    this.hasError = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: isRequired ? FontWeight.w600 : FontWeight.normal,
                color: hasError
                    ? theme.colorScheme.error
                    : theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value.isEmpty ? '(empty)' : value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: hasError
                    ? theme.colorScheme.error
                    : value.isEmpty
                    ? theme.textTheme.bodySmall?.color?.withValues(alpha: 0.5)
                    : null,
                fontStyle: value.isEmpty ? FontStyle.italic : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper widget for node type badges
class NodeTypeBadge extends StatelessWidget {
  final String nodeType;
  final Color? color;

  const NodeTypeBadge({super.key, required this.nodeType, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badgeColor = color ?? theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.1),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        nodeType,
        style: theme.textTheme.bodySmall?.copyWith(
          color: badgeColor,
          fontWeight: FontWeight.w500,
          fontSize: 10,
        ),
      ),
    );
  }
}
