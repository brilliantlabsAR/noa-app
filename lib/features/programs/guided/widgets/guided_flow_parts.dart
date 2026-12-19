import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/guided/guided_node_card.dart';
import 'package:noa/features/programs/guided/widgets/guided_flow_view.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

// Building blocks of [GuidedFlowView].

class FlowSectionTitle extends StatelessWidget {
  const FlowSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: ProgramTheme.metaLabel(context).copyWith(
          fontWeight: FontWeight.bold,
          color: AppColors.primary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

/// White rounded card, same surface as a step card.
class FlowCard extends StatelessWidget {
  const FlowCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onTap!();
                },
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    );
  }
}

/// Small coloured square with the step's icon; colour shows its state.
class FlowStepBadge extends StatelessWidget {
  const FlowStepBadge({
    super.key,
    required this.icon,
    required this.state,
    required this.size,
  });

  final IconData icon;
  final GuidedNodeState state;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: GuidedNodeCard.stateColor(state),
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.55),
    );
  }
}

/// "→ [icon] Name" in the run-order chain. The arrow stays with its chip so
/// a wrapped line never starts with a bare arrow.
class FlowChainItem extends StatelessWidget {
  const FlowChainItem({
    super.key,
    required this.node,
    required this.state,
    required this.showArrow,
    required this.onTap,
  });

  final SimpleNode node;
  final GuidedNodeState state;
  final bool showArrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = GuidedFlowView.stepName(node);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showArrow)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 16,
              color: ProgramTheme.labelMuted(context),
            ),
          ),
        Semantics(
          button: true,
          label: name,
          child: Material(
            color: ProgramTheme.insetSurface(context),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                HapticFeedback.lightImpact();
                onTap();
              },
              child: ConstrainedBox(
                // Tall enough to tap; long names cut off instead of
                // stretching the line on a small phone.
                constraints: const BoxConstraints(minHeight: 40, maxWidth: 180),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FlowStepBadge(
                        icon: GuidedFlowView.stepIcon(node),
                        state: state,
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.emphasis(context, fontSize: 13),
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
    );
  }
}

class FlowUsesLine {
  const FlowUsesLine({
    required this.icon,
    required this.text,
    this.muted = false,
  });

  final IconData icon;
  final String text;
  final bool muted;
}

/// One step and what it takes from earlier steps.
class FlowUsesRow extends StatelessWidget {
  const FlowUsesRow({
    super.key,
    required this.node,
    required this.number,
    required this.state,
    required this.lines,
    required this.onTap,
  });

  final SimpleNode node;
  final int number;
  final GuidedNodeState state;
  final List<FlowUsesLine> lines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = ProgramTheme.labelMuted(context);
    return FlowCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '$number',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption(context)
                    .copyWith(fontWeight: FontWeight.w600, fontSize: 11),
              ),
            ),
          ),
          const SizedBox(width: 6),
          FlowStepBadge(
            icon: GuidedFlowView.stepIcon(node),
            state: state,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  GuidedFlowView.stepName(node),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.emphasis(context),
                ),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          line.icon,
                          size: 14,
                          color: line.muted ? muted : AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            line.text,
                            style: AppTextStyles.secondary(context)
                                .copyWith(color: line.muted ? muted : null),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Icon(Icons.chevron_right_rounded, size: 20, color: muted),
          ),
        ],
      ),
    );
  }
}
