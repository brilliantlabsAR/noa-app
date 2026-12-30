import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/guided/services/node_validation_service.dart';
import 'package:noa/features/programs/guided/widgets/step_uses_lines.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// The visual state of a node row in the Guided Builder canvas.
enum GuidedNodeState {
  /// All required fields are filled correctly.
  valid,

  /// One or more required fields are missing or invalid.
  invalid,

  /// The executor is currently running this node.
  executing,

  /// The node errored during the last execution run.
  executionError,
}

class GuidedNodeCard extends StatelessWidget {
  final SimpleNode node;

  /// What this step takes from earlier steps; empty shows the name only.
  final List<StepUse> uses;
  final GuidedNodeState nodeState;
  final bool isDirty;
  final bool isPreflightHighlighted;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onErrorTap;

  const GuidedNodeCard({
    super.key,
    required this.node,
    required this.nodeState,
    required this.isDirty,
    required this.onTap,
    required this.onLongPress,
    this.uses = const [],
    this.isPreflightHighlighted = false,
    this.onErrorTap,
  });

  @override
  Widget build(BuildContext context) {
    // For deviceControl nodes, the palette entry is determined by the 'category'
    // field (camera / microphone / imu / display) — not the canonical type alone.
    // This ensures Camera shows the camera icon/label, not Display's.
    final NodeDisplayInfo? info = resolveDisplayInfo(node);
    final icon = info?.icon ?? Icons.extension_rounded;
    // Prefer registry display names so renames apply to existing graphs.
    final label =
        info?.displayName ?? (node.label.isNotEmpty ? node.label : node.type);

    // Icon background color — encodes state
    final iconBgColor = _iconBgColor();
    const iconColor = Colors.white;

    // Soft pale-red wash for invalid / preflight / execution error
    // (matches Library error wash softness — not dark red).
    final showErrorWash =
        isPreflightHighlighted ||
        nodeState == GuidedNodeState.invalid ||
        nodeState == GuidedNodeState.executionError;
    final cardBg = showErrorWash ? _kSoftErrorWash : Colors.white;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      onLongPress: () {
        HapticFeedback.mediumImpact();
        onLongPress();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: isPreflightHighlighted
              ? Border.all(
                  color: _kInvalidColor.withValues(alpha: 0.55),
                  width: 1.5,
                )
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.antiAlias,
          children: [
            // Main row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  // ── Icon square ──────────────────────────────────────────
                  AnimatedContainer(
                    duration: 300.ms,
                    curve: Curves.easeOutCubic,
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: iconBgColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: nodeState == GuidedNodeState.executing
                        ? Icon(icon, color: iconColor, size: 24)
                              .animate(onPlay: (c) => c.repeat())
                              .shimmer(
                                duration: 1000.ms,
                                color: Colors.white.withValues(alpha: 0.4),
                              )
                        : Icon(icon, color: iconColor, size: 24),
                  ),

                  const SizedBox(width: 14),

                  // ── Label ────────────────────────────────────────────────
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: AppTextStyles.emphasis(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (uses.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          StepUsesLines(uses: uses),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Dirty dot (top-left corner)
            if (isDirty)
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFC107),
                    shape: BoxShape.circle,
                  ),
                ),
              ),

            // Preflight pulse ring
            if (isPreflightHighlighted)
              Positioned.fill(
                child:
                    DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _kInvalidColor.withValues(alpha: 0.5),
                              width: 2,
                            ),
                          ),
                        )
                        .animate(onPlay: (c) => c.repeat(reverse: true))
                        .fade(begin: 0.3, end: 1.0, duration: 600.ms),
              ),
          ],
        ),
      ),
    );
  }

  Color _iconBgColor() {
    return switch (nodeState) {
      GuidedNodeState.valid => _kValidColor,
      GuidedNodeState.invalid => _kInvalidColor,
      GuidedNodeState.executing => _kExecutingColor,
      GuidedNodeState.executionError => _kInvalidColor,
    };
  }

  static const Color _kValidColor = Color(0xFF4CAF50);
  static const Color _kInvalidColor = Color(0xFFEF5350);
  static const Color _kSoftErrorWash = Color(0xFFF8DCDC);
  static const Color _kExecutingColor = Color(0xFF4eaef9);

  /// Resolves the correct [NodeDisplayInfo] for a node.
  ///
  /// `deviceControl` is a single canonical backend type shared by Display,
  /// Camera, Microphone, and IMU. The actual palette entry — and therefore the
  /// correct icon & accent colour — comes from the `category` config field.
  static NodeDisplayInfo? resolveDisplayInfo(SimpleNode node) {
    if (node.type == 'deviceControl') {
      final category = node.config[GuidedEditorKeys.category]?.toString() ?? '';
      switch (category) {
        case GuidedEditorKeys.categoryCamera:
          return NodeDisplayRegistry.getNodeInfo(
            GuidedEditorKeys.categoryCamera,
          );
        case GuidedEditorKeys.categoryMicrophone:
          return NodeDisplayRegistry.getNodeInfo(
            GuidedEditorKeys.categoryMicrophone,
          );
        case GuidedEditorKeys.categoryImu:
          return NodeDisplayRegistry.getNodeInfo(GuidedEditorKeys.categoryImu);
        default: // GuidedEditorKeys.categoryDisplay or empty
          return NodeDisplayRegistry.getNodeInfo('deviceControl');
      }
    }
    return NodeDisplayRegistry.getNodeInfo(node.type);
  }
}

/// Resolves the [GuidedNodeState] for a node given the cached validation
/// result and the current execution state info.
GuidedNodeState resolveNodeState({
  required SimpleNode node,
  required Map<String, NodeValidationResult> validationCache,
  required String? currentlyRunningNodeId,
  required Set<String> erroredNodeIds,
}) {
  if (currentlyRunningNodeId == node.id) {
    return GuidedNodeState.executing;
  }
  if (erroredNodeIds.contains(node.id)) {
    return GuidedNodeState.executionError;
  }
  final result =
      validationCache[node.id] ?? NodeValidationService.validate(node);
  if (!result.isValid) {
    return GuidedNodeState.invalid;
  }
  return GuidedNodeState.valid;
}
