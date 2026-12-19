import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/guided/guided_node_card.dart';
import 'package:noa/features/programs/guided/widgets/guided_flow_parts.dart';
import 'package:noa/features/programs/services/step_flow_links.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// Which view the mini-app editor shows.
enum GuidedEditorView {
  steps,
  flow;

  static GuidedEditorView fromStored(String? value) =>
      value == flow.name ? flow : steps;
}

/// Read-only map of a mini app: the run order as a chain of chips, then what
/// each step takes from the steps before it. Tapping a step opens it.
class GuidedFlowView extends StatelessWidget {
  const GuidedFlowView({
    super.key,
    required this.nodes,
    required this.stateOf,
    required this.onStepTap,
  });

  /// Steps in run order.
  final List<SimpleNode> nodes;
  final GuidedNodeState Function(SimpleNode node) stateOf;
  final ValueChanged<SimpleNode> onStepTap;

  /// Tablets get a readable column instead of full-width rows.
  static const double _maxWidth = 640;

  @override
  Widget build(BuildContext context) {
    final links = StepFlowLinks.build(nodes);
    final indexOf = {for (var i = 0; i < nodes.length; i++) nodes[i].id: i};

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: ListView(
          // Bottom room so the + and Run buttons never cover the last row.
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
          children: [
            const FlowSectionTitle(GuidedUiStrings.flowRunsTitle),
            FlowCard(
              child: Wrap(
                spacing: 4,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (var i = 0; i < nodes.length; i++)
                    FlowChainItem(
                      node: nodes[i],
                      state: stateOf(nodes[i]),
                      showArrow: i > 0,
                      onTap: () => onStepTap(nodes[i]),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const FlowSectionTitle(GuidedUiStrings.flowUsesTitle),
            for (var i = 0; i < nodes.length; i++)
              FlowUsesRow(
                    node: nodes[i],
                    number: i + 1,
                    state: stateOf(nodes[i]),
                    lines: _usesLines(i, links[nodes[i].id]!, indexOf),
                    onTap: () => onStepTap(nodes[i]),
                  )
                  .animate()
                  .fadeIn(delay: (i * 40).ms, duration: 260.ms)
                  .slideY(
                    begin: 0.04,
                    end: 0,
                    delay: (i * 40).ms,
                    curve: Curves.easeOutCubic,
                  ),
          ],
        ),
      ),
    );
  }

  List<FlowUsesLine> _usesLines(
    int index,
    List<StepFlowLink> stepLinks,
    Map<String, int> indexOf,
  ) {
    if (stepLinks.isEmpty) {
      return [
        FlowUsesLine(
          icon: index == 0 ? Icons.play_arrow_rounded : Icons.remove_rounded,
          text: index == 0
              ? GuidedUiStrings.flowStartsApp
              : GuidedUiStrings.flowUsesNothing,
          muted: true,
        ),
      ];
    }
    return [
      for (final link in stepLinks)
        FlowUsesLine(
          icon: _kindIcon(link.kind),
          text: GuidedUiStrings.flowUsesFrom(
            _kindLabel(link.kind),
            stepName(nodes[indexOf[link.fromId]!]),
            indexOf[link.fromId]! + 1,
          ),
        ),
    ];
  }

  /// Same name the step card shows.
  static String stepName(SimpleNode node) {
    final info = GuidedNodeCard.resolveDisplayInfo(node);
    return info?.displayName ??
        (node.label.isNotEmpty ? node.label : node.type);
  }

  static IconData stepIcon(SimpleNode node) =>
      GuidedNodeCard.resolveDisplayInfo(node)?.icon ?? Icons.extension_rounded;

  static IconData _kindIcon(StepDataKind kind) => switch (kind) {
    StepDataKind.image => Icons.photo_outlined,
    StepDataKind.audio => Icons.graphic_eq_rounded,
    StepDataKind.text => Icons.notes_rounded,
  };

  static String _kindLabel(StepDataKind kind) => switch (kind) {
    StepDataKind.image => GuidedUiStrings.flowKindImage,
    StepDataKind.audio => GuidedUiStrings.flowKindAudio,
    StepDataKind.text => GuidedUiStrings.flowKindText,
  };
}
