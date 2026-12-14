import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/widgets/components/base_button.dart';

import '../simple_execution_results_provider.dart';
import '../simple_execution_state_provider.dart';
import '../simple_graph.dart';
import '../simple_graph_provider.dart';
import '../simple_program_executor.dart';
import '../utils/node_result_media.dart';
import 'collapsible_node_fields_section.dart';
import 'node_validator.dart';

import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Editing state for inline node editor
enum InlineEditingState {
  collapsed,
  expanding,
  expanded,
  collapsing,
  editMode,
  saving,
  error,
}

/// Configuration for inline editing behavior
class InlineEditingConfig {
  final bool autoSave;
  final Duration debounceDuration;
  final Duration autoCollapseDelay;
  final bool showValidation;
  final bool enableGestureRecognition;
  final bool modalFallbackEnabled;
  final bool autoExpandOnError;
  final int maxExpandedHeight;

  const InlineEditingConfig({
    this.autoSave = true,
    this.debounceDuration = const Duration(milliseconds: 800),
    this.autoCollapseDelay = const Duration(seconds: 5),
    this.showValidation = true,
    this.enableGestureRecognition = true,
    this.modalFallbackEnabled = true,
    this.autoExpandOnError = true,
    this.maxExpandedHeight = 400,
  });
}

/// Callback types for node editing
typedef NodeUpdateCallback = Future<void> Function(
  String nodeId,
  Map<String, dynamic> patch,
);
typedef NodeDeleteCallback = Future<void> Function(String nodeId);
typedef ModalFallbackCallback = Future<void> Function(SimpleNode node);

/// Complete inline editing interface for simple nodes with state management and animations
class InlineNodeEditor extends ConsumerStatefulWidget {
  final SimpleNode node;
  final String programId;
  final NodeUpdateCallback? onNodeUpdate;
  final NodeDeleteCallback? onNodeDelete;
  final ModalFallbackCallback? onModalFallback;
  final InlineEditingConfig config;
  final EdgeInsets? padding;
  final double? width;
  final bool initiallyExpanded;
  final VoidCallback? onStateChanged;
  final Widget? leading;
  final Widget? trailing;
  final int? reorderIndex;

  /// Fields to hide from the schema-driven form. Defaults to `{'category'}`.
  final Set<String> hiddenFields;

  const InlineNodeEditor({
    super.key,
    required this.node,
    required this.programId,
    this.onNodeUpdate,
    this.onNodeDelete,
    this.onModalFallback,
    this.config = const InlineEditingConfig(),
    this.padding,
    this.width,
    this.initiallyExpanded = false,
    this.onStateChanged,
    this.leading,
    this.trailing,
    this.reorderIndex,
    this.hiddenFields = const {'category'},
  });

  @override
  ConsumerState<InlineNodeEditor> createState() => _InlineNodeEditorState();
}

class _InlineNodeEditorState extends ConsumerState<InlineNodeEditor>
    with TickerProviderStateMixin {
  // Animation controllers
  late AnimationController _expansionController;
  late AnimationController _fadeController;
  late AnimationController _shakeController;

  // Animations
  late Animation<double> _expansionAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<double> _shakeAnimation;

  // State management
  InlineEditingState _editingState = InlineEditingState.collapsed;
  Timer? _autoCollapseTimer;
  Timer? _debounceTimer;

  // Field change tracking
  final Map<String, dynamic> _pendingChanges = {};
  Map<String, dynamic> _lastSavedConfig = {};

  // Error handling
  String? _lastError;
  int _saveAttempts = 0;
  static const int _maxSaveAttempts = 3;

  // Interaction tracking
  bool _userInteracted = false;
  bool _hasValidationErrors = false;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _initializeState();
  }

  @override
  void didUpdateWidget(InlineNodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Reset state if node changed
    if (oldWidget.node.id != widget.node.id) {
      _resetEditingState();
      _lastSavedConfig = Map<String, dynamic>.from(widget.node.config);
    }

    // Check if validation state changed
    _updateValidationState();
  }

  @override
  void dispose() {
    _disposeResources();
    super.dispose();
  }

  void _initializeAnimations() {
    _expansionController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _shakeController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _expansionAnimation = CurvedAnimation(
      parent: _expansionController,
      curve: const RetroStepCurve(steps: 12),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: const RetroStepCurve(steps: 8),
    );

    _shakeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticOut),
    );
  }

  void _initializeState() {
    _lastSavedConfig = Map<String, dynamic>.from(widget.node.config);

    if (widget.initiallyExpanded) {
      _editingState = InlineEditingState.expanded;
      _expansionController.value = 1.0;
      _fadeController.value = 1.0;
    }

    _updateValidationState();
  }

  void _disposeResources() {
    _autoCollapseTimer?.cancel();
    _debounceTimer?.cancel();
    _expansionController.dispose();
    _fadeController.dispose();
    _shakeController.dispose();
  }

  void _resetEditingState() {
    _editingState = InlineEditingState.collapsed;
    _pendingChanges.clear();
    _lastError = null;
    _saveAttempts = 0;
    _userInteracted = false;

    _autoCollapseTimer?.cancel();
    _debounceTimer?.cancel();

    _expansionController.reset();
    _fadeController.reset();
    _shakeController.reset();
  }

  void _updateValidationState() {
    final validation = widget.node.validate();
    final previousErrorState = _hasValidationErrors;
    _hasValidationErrors = !validation.isValid;

    // Auto-expand on validation errors if configured
    if (widget.config.autoExpandOnError &&
        _hasValidationErrors &&
        !previousErrorState &&
        _editingState == InlineEditingState.collapsed) {
      _startExpansion();
    }
  }

  /// Start expansion animation and transition to expanded state
  Future<void> _startExpansion() async {
    if (_editingState == InlineEditingState.expanded ||
        _editingState == InlineEditingState.expanding) {
      return;
    }

    setState(() {
      _editingState = InlineEditingState.expanding;
      _userInteracted = true;
    });

    widget.onStateChanged?.call();

    // Start animations
    await Future.wait([
      _expansionController.forward(),
      _fadeController.forward(),
    ]);

    if (mounted) {
      setState(() {
        _editingState = InlineEditingState.expanded;
      });

      _startAutoCollapseTimer();
    }
  }

  /// Start collapse animation and transition to collapsed state
  Future<void> _startCollapse() async {
    if (_editingState == InlineEditingState.collapsed ||
        _editingState == InlineEditingState.collapsing) {
      return;
    }

    // Save any pending changes before collapsing
    if (_pendingChanges.isNotEmpty) {
      await _savePendingChanges();
    }

    setState(() {
      _editingState = InlineEditingState.collapsing;
    });

    widget.onStateChanged?.call();

    // Start animations
    await Future.wait([
      _fadeController.reverse(),
      _expansionController.reverse(),
    ]);

    if (mounted) {
      setState(() {
        _editingState = InlineEditingState.collapsed;
        _userInteracted = false;
      });

      _autoCollapseTimer?.cancel();
    }
  }

  /// Toggle between expanded and collapsed states
  Future<void> _toggleExpansion() async {
    if (_editingState == InlineEditingState.collapsed) {
      await _startExpansion();
    } else if (_editingState == InlineEditingState.expanded) {
      await _startCollapse();
    }
  }

  /// Start auto-collapse timer
  void _startAutoCollapseTimer() {
    _autoCollapseTimer?.cancel();

    if (widget.config.autoCollapseDelay.inMilliseconds > 0) {
      _autoCollapseTimer = Timer(widget.config.autoCollapseDelay, () {
        if (mounted &&
            _editingState == InlineEditingState.expanded &&
            !_userInteracted &&
            _pendingChanges.isEmpty) {
          _startCollapse();
        }
      });
    }
  }

  /// Reset auto-collapse timer (user interaction detected)
  void _resetAutoCollapseTimer() {
    _userInteracted = true;
    _autoCollapseTimer?.cancel();
    _startAutoCollapseTimer();
  }

  /// Handle field value changes with debouncing
  void _handleFieldChange(String fieldName, dynamic value) {
    _resetAutoCollapseTimer();

    setState(() {
      _pendingChanges[fieldName] = value;
      _lastError = null;
    });

    _debounceTimer?.cancel();

    if (widget.config.autoSave) {
      _debounceTimer = Timer(widget.config.debounceDuration, () {
        if (mounted) {
          _savePendingChanges();
        }
      });
    }
  }

  /// Save all pending changes to the node
  Future<void> _savePendingChanges() async {
    if (_pendingChanges.isEmpty) return;

    setState(() {
      _editingState = InlineEditingState.saving;
    });

    try {
      final patch = {'config': _pendingChanges};

      // Use provided callback or fallback to SimpleGraphNotifier
      if (widget.onNodeUpdate != null) {
        await widget.onNodeUpdate!(widget.node.id, patch);
      } else {
        final notifier = ref.read(
          simpleGraphProvider(widget.programId).notifier,
        );
        notifier.updateNode(widget.node.id, patch);
      }

      // Update last saved config
      _lastSavedConfig.addAll(_pendingChanges);

      setState(() {
        _pendingChanges.clear();
        _editingState = InlineEditingState.expanded;
        _lastError = null;
        _saveAttempts = 0;
      });

      // Provide haptic feedback for successful save
      HapticFeedback.lightImpact();
    } catch (e) {
      _saveAttempts++;

      setState(() {
        _lastError = e.toString();
        _editingState = InlineEditingState.error;
      });

      // Trigger shake animation for error feedback
      _shakeController.forward().then((_) {
        if (mounted) {
          _shakeController.reset();
          setState(() {
            _editingState = InlineEditingState.expanded;
          });
        }
      });

      // Retry logic for transient errors
      if (_saveAttempts < _maxSaveAttempts) {
        Timer(Duration(seconds: _saveAttempts * 2), () {
          if (mounted && _pendingChanges.isNotEmpty) {
            _savePendingChanges();
          }
        });
      }

      // Provide haptic feedback for error
      HapticFeedback.heavyImpact();
    }
  }

  /// Handle manual save action
  Future<void> _handleManualSave() async {
    if (_pendingChanges.isNotEmpty) {
      await _savePendingChanges();
    }
  }

  /// Handle discard changes action
  void _handleDiscardChanges() {
    setState(() {
      _pendingChanges.clear();
      _lastError = null;
    });

    HapticFeedback.selectionClick();
    _startCollapse();
  }

  /// Handle long press gesture for modal fallback
  void _handleLongPress() {
    if (!widget.config.modalFallbackEnabled) {
      return;
    }

    HapticFeedback.heavyImpact();

    if (widget.onModalFallback != null) {
      widget.onModalFallback!(widget.node);
    }
  }

  /// Handle tap gesture for expansion
  void _handleTap() {
    if (!widget.config.enableGestureRecognition) {
      return;
    }

    HapticFeedback.selectionClick();
    _toggleExpansion();
  }

  /// Get current effective node config (includes pending changes)
  Map<String, dynamic> get _effectiveConfig {
    return {...widget.node.config, ..._pendingChanges};
  }

  /// Create effective node with pending changes
  SimpleNode get _effectiveNode {
    return widget.node.copyWith(config: _effectiveConfig);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _expansionAnimation,
        _fadeAnimation,
        _shakeAnimation,
      ]),
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(
            _shakeAnimation.value *
                4.0 *
                (1.0 - _shakeAnimation.value) *
                (DateTime.now().millisecond % 2 == 0 ? 1 : -1),
            0,
          ),
          child: Container(
            width: widget.width,
            margin: widget.padding ?? const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                _buildExpandedContent(),
                if (_editingState == InlineEditingState.error)
                  _buildErrorDisplay(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    final validation = _effectiveNode.validate();
    final hasChanges = _pendingChanges.isNotEmpty;

    // ── Upstream context detection ────────────────────────────────────────────
    final graph = ref.watch(simpleGraphProvider(widget.programId));
    final executionResults = ref.watch(simpleExecutionResultsProvider);

    final order = graph.topologicalOrder;
    final myIndex = order.indexOf(widget.node.id);
    // Find most-recent executed predecessor in topological order
    Map<String, dynamic>? prevResults;
    String? prevNodeLabel;
    if (myIndex > 0) {
      for (int i = myIndex - 1; i >= 0; i--) {
        final candidateId = order[i];
        if (executionResults.containsKey(candidateId)) {
          final r = executionResults[candidateId];
          if (r is Map && r.isNotEmpty) {
            prevResults = Map<String, dynamic>.from(r);
            prevNodeLabel = graph.byId[candidateId]?.label ?? candidateId;
            break;
          }
        }
      }
    }

    final Widget headerContent = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _getHeaderBorderColor(validation, hasChanges),
          width: hasChanges ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          // Drag handle if reorderIndex is provided
          if (widget.reorderIndex != null)
            ReorderableDragStartListener(
              index: widget.reorderIndex!,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(
                  Icons.drag_indicator,
                  size: 20,
                  color: Colors.black.withValues(alpha: 0.4),
                ),
              ),
            ),

          // ── Context variables icon (shown when prev node has results) ─────
          if (prevResults != null)
            _NodeContextVarsButton(
              prevResults: prevResults,
              prevNodeLabel: prevNodeLabel ?? 'Previous node',
            ),
          if (prevResults != null) const SizedBox(width: 6),

          // Custom leading (usually node type icon)
          if (widget.leading != null) ...[
            widget.leading!,
            const SizedBox(width: 12),
          ],

          // Node label
          Expanded(
            child: Text(
              widget.node.label,
              style: SimpleProgramTheme.inlineNodeTitle(context),
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Custom trailing (actions, badges)
          if (widget.trailing != null) ...[
            const SizedBox(width: 8),
            widget.trailing!,
          ],

          const SizedBox(width: 8),

          // ── Run-from-here button (always shown; grayed if prev not run) ───
          ...[
            _RunFromHereButton(
              programId: widget.programId,
              nodeId: widget.node.id,
              enabled: myIndex == 0 || prevResults != null,
            ),
            const SizedBox(width: 6),
          ],

          // Status indicators
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Validation indicator
              if (widget.config.showValidation)
                NodeValidator(
                  node: _effectiveNode,
                  compact: true,
                  showSummary: false,
                ),

              const SizedBox(width: 8),

              // Changes indicator
              if (hasChanges)
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),

              const SizedBox(width: 8),

              // Saving indicator
              if (_editingState == InlineEditingState.saving)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  ),
                )
              else
                // Expansion indicator
                RotationTransition(
                  turns: _expansionAnimation,
                  child: Icon(
                    Icons.expand_more,
                    size: 16,
                    color: AppColors.textSecondary(context),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return GestureDetector(
      onTap: widget.config.enableGestureRecognition ? _handleTap : null,
      onLongPress: widget.config.enableGestureRecognition
          ? _handleLongPress
          : null,
      child: headerContent,
    );
  }

  Widget _buildExpandedContent() {
    return SizeTransition(
      sizeFactor: _expansionAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: widget.config.maxExpandedHeight.toDouble(),
          ),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),

                // Field editing section
                CollapsibleNodeFieldsSection(
                  node: _effectiveNode,
                  onFieldChanged: _handleFieldChange,
                  autoSave: false, // Handle saving manually
                  showValidation: widget.config.showValidation,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  enableSmartGrouping: true,
                  showFieldCount: true,
                  onExpandedChanged: _resetAutoCollapseTimer,
                  flatMode: true,
                  hiddenFields: widget.hiddenFields,
                  programId: widget.programId,
                ),

                const SizedBox(height: 12),

                // Action buttons
                _buildActionButtons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    final hasChanges = _pendingChanges.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Discard button
          if (hasChanges)
            BaseButton(
              text: 'Discard',
              width: 80,
              height: 32,
              onPressed: _handleDiscardChanges,
              primaryColor: Colors.grey,
            ),

          if (hasChanges) const SizedBox(width: 8),

          // Save button
          if (hasChanges)
            BaseButton(
              text: 'Save',
              width: 80,
              height: 32,
              onPressed: _handleManualSave,
              primaryColor: AppColors.primary,
            ),

          const SizedBox(width: 8),

          // Collapse button
          BaseButton(
            text: 'Close',
            width: 80,
            height: 32,
            onPressed: () => _startCollapse(),
            primaryColor: AppColors.textSecondary(context),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorDisplay() {
    if (_lastError == null) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.shade300, width: 1),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Save failed: $_lastError',
              style: SimpleProgramTheme.fieldRequiredMarker(context)
                  .copyWith(fontSize: 11),
            ),
          ),
          if (_saveAttempts < _maxSaveAttempts) ...[
            const SizedBox(width: 8),
            BaseButton(
              text: 'Retry',
              width: 60,
              height: 24,
              onPressed: _savePendingChanges,
              primaryColor: Colors.red.shade600,
            ),
          ],
        ],
      ),
    );
  }

  Color _getHeaderBorderColor(
    NodeValidationResult validation,
    bool hasChanges,
  ) {
    if (hasChanges) {
      return Colors.orange.withValues(alpha: 0.6);
    }

    if (!validation.isValid) {
      return Colors.red.withValues(alpha: 0.6);
    }

    if (validation.warnings.isNotEmpty) {
      return Colors.orange.withValues(alpha: 0.3);
    }

    return (AppColors.textSecondary(context)).withValues(alpha: 0.3);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Context variables popover button
// ─────────────────────────────────────────────────────────────────────────────

/// Small ⚡ icon that when tapped pops up a panel showing the previous
/// node's execution result variables (key → preview value).
class _NodeContextVarsButton extends StatefulWidget {
  final Map<String, dynamic> prevResults;
  final String prevNodeLabel;

  const _NodeContextVarsButton({
    required this.prevResults,
    required this.prevNodeLabel,
  });

  @override
  State<_NodeContextVarsButton> createState() => _NodeContextVarsButtonState();
}

class _NodeContextVarsButtonState extends State<_NodeContextVarsButton> {
  OverlayEntry? _overlayEntry;
  final LayerLink _link = LayerLink();

  void _toggle() {
    if (_overlayEntry != null) {
      _close();
    } else {
      _open();
    }
  }

  void _open() {
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(builder: (_) => _buildOverlay());
    overlay.insert(_overlayEntry!);
    setState(() {});
  }

  void _close() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    setState(() {});
  }

  Widget _buildOverlay() {
    final bg = SimpleProgramTheme.editorSurface(context);
    final border = Colors.black.withValues(alpha: 0.10);
    final labelColor = SimpleProgramTheme.editorAccent(context);
    final textColor = AppColors.textPrimary(context);
    final hintColor = Colors.black.withValues(alpha: 0.4);

    // Filter out Uint8List / large binary values for display
    final displayEntries = widget.prevResults.entries
        .where((e) => e.value is! List || e.value.length < 500)
        .take(12)
        .toList();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _close,
      child: Stack(
        children: [
          // Dismiss overlay on tap anywhere
          Positioned.fill(child: Container(color: Colors.transparent)),
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: const Offset(0, 36),
            child: Align(
              alignment: Alignment.topLeft,
              child: GestureDetector(
                onTap: () {}, // prevent tap-through on card
                child: Material(
                  elevation: 12,
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.transparent,
                  child: Container(
                    width: 260,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: Row(
                            children: [
                              Icon(
                                Icons.bolt_rounded,
                                size: 13,
                                color: labelColor,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  widget.prevNodeLabel,
                                  style: SimpleProgramTheme.overlayHeaderTitle(
                                    context,
                                    color: labelColor,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                'VARIABLES',
                                style: SimpleProgramTheme.overlayHeaderSubtitle(
                                  context,
                                  color: hintColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(color: border, height: 1),
                        if (displayEntries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              'No variables',
                              style: SimpleProgramTheme.overlayEmptyState(
                                context,
                                color: hintColor,
                              ),
                            ),
                          )
                        else
                          ...displayEntries.map(
                            (e) => _VarRow(
                              key: ValueKey(e.key),
                              varKey: e.key,
                              varValue: e.value,
                              textColor: textColor,
                              hintColor: hintColor,
                              border: border,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _overlayEntry?.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _overlayEntry != null;
    final iconColor = active
        ? SimpleProgramTheme.editorAccent(context)
        : Colors.black.withValues(alpha: 0.45);

    return CompositedTransformTarget(
      link: _link,
      child: GestureDetector(
        onTap: _toggle,
        child: Tooltip(
          message: 'Variables from previous node',
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: active
                  ? SimpleProgramTheme.editorAccent(context)
                        .withValues(alpha: 0.15)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: active
                    ? SimpleProgramTheme.editorAccent(context)
                          .withValues(alpha: 0.5)
                    : Colors.transparent,
              ),
            ),
            child: Icon(Icons.bolt_rounded, size: 14, color: iconColor),
          ),
        ),
      ),
    );
  }
}

/// A single row in the variables popover.
class _VarRow extends StatelessWidget {
  final String varKey;
  final dynamic varValue;
  final Color textColor;
  final Color hintColor;
  final Color border;

  const _VarRow({
    super.key,
    required this.varKey,
    required this.varValue,
    required this.textColor,
    required this.hintColor,
    required this.border,
  });

  String _preview(dynamic v) {
    if (v == null) {
      return 'null';
    }
    if (v is Uint8List) {
      return '<${v.lengthInBytes} bytes>';
    }
    if (v is List && v.isNotEmpty && v.first is int) {
      return '<${v.length} bytes>';
    }
    if (v is String) {
      if (NodeResultMedia.isSerializedByteListPath(v)) {
        return '<binary data>';
      }
      return v.length > 40 ? '${v.substring(0, 40)}…' : v;
    }
    if (v is Map) {
      final text = NodeResultMedia.extractDisplayText(v);
      if (text.isNotEmpty) {
        return text.length > 40 ? '${text.substring(0, 40)}…' : text;
      }
      return '{${v.length} keys}';
    }
    if (v is bool) {
      return v.toString();
    }
    final s = v.toString();
    return s.length > 40 ? '${s.substring(0, 40)}…' : s;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              varKey,
              style: SimpleProgramTheme.overlayVarKey(
                context,
                color: textColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Text(
              _preview(varValue),
              style: SimpleProgramTheme.overlayVarValue(
                context,
                color: hintColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Run-from-here mini button
// ─────────────────────────────────────────────────────────────────────────────

/// Compact ▶ play button in the node header that triggers `runFromNode`.
/// Grayed out when `enabled` is false (previous node not yet executed).
class _RunFromHereButton extends ConsumerWidget {
  final String programId;
  final String nodeId;
  final bool enabled;

  const _RunFromHereButton({
    required this.programId,
    required this.nodeId,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runningNodeId = ref
        .watch(simpleExecutionStateNotifierProvider)
        .currentlyRunningNodeId;
    final isRunning = runningNodeId == nodeId;

    final activeColor = isRunning
        ? ProgramTheme.success
        : SimpleProgramTheme.editorAccent(context);
    final disabledColor = Colors.black.withValues(alpha: 0.20);
    final iconColor = enabled ? activeColor : disabledColor;
    final bgColor = enabled
        ? activeColor.withValues(alpha: 0.15)
        : Colors.transparent;
    final borderColor = enabled
        ? activeColor.withValues(alpha: 0.45)
        : disabledColor.withValues(alpha: 0.35);

    return Tooltip(
      message: isRunning
          ? 'Executing node...'
          : (enabled ? 'Run from this node' : 'Run the previous node first'),
      child: GestureDetector(
        onTap: enabled && !isRunning
            ? () {
                ref
                    .read(simpleProgramExecutorProvider)
                    .runFromNode(programId, nodeId);
              }
            : null,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: borderColor),
          ),
          child: Icon(
            isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 14,
            color: iconColor,
          ),
        ),
      ),
    );
  }
}
