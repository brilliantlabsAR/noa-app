import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// A reusable, collapsible panel that surfaces execution results from previous nodes.
/// Helps users see what data is available in the payload.
class ContextVariablesPanel extends ConsumerStatefulWidget {
  final String programId;
  final SimpleNode node;
  final bool initiallyExpanded;
  final Widget? bottomControls;

  const ContextVariablesPanel({
    super.key,
    required this.programId,
    required this.node,
    this.initiallyExpanded = false,
    this.bottomControls,
  });

  @override
  ConsumerState<ContextVariablesPanel> createState() =>
      _ContextVariablesPanelState();
}

class _ContextVariablesPanelState extends ConsumerState<ContextVariablesPanel>
    with SingleTickerProviderStateMixin {
  late bool _isExpanded;
  late AnimationController _expandController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.fastOutSlowIn,
    );

    if (_isExpanded) {
      _expandController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void _toggleExpansion() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        _expandController.forward();
      } else {
        _expandController.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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

    // Determine colors
    final surfaceColor = SimpleProgramTheme.editorSurface(context);
    final borderColor = Colors.black.withValues(alpha: 0.10);
    final accentColor = SimpleProgramTheme.editorAccent(context);
    final textColor = ProgramTheme.textPrimary(context);
    final hintColor = Colors.black.withValues(alpha: 0.4);

    return Container(
      margin: const EdgeInsets.only(top: 8, left: 12, right: 12, bottom: 8),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Collapsible Header Region
          InkWell(
            onTap: _toggleExpansion,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  Icon(Icons.bolt_rounded, size: 14, color: accentColor),
                  const SizedBox(width: 6),
                  Text(
                    'CONTEXT VARIABLES',
                    style: SimpleProgramTheme.contextPanelHeader(
                      context,
                      color: accentColor,
                    ),
                  ),
                  const Spacer(),
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 250),
                    child: Icon(Icons.expand_more, size: 18, color: hintColor),
                  ),
                ],
              ),
            ),
          ),

          // Expandable content
          SizeTransition(
            sizeFactor: _expandAnimation,
            alignment: AlignmentDirectional.topStart,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(color: borderColor, height: 1),

                if (prevResults == null || prevResults.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Text(
                      'No upstream variables yet.\nRun the program to populate this from previous nodes.',
                      style: SimpleProgramTheme.contextPanelEmpty(
                        context,
                        color: hintColor,
                      ),
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                    child: Text(
                      'From: ${prevNodeLabel ?? "Previous node"}',
                      style: SimpleProgramTheme.overlayEmptyState(
                        context,
                        color: hintColor,
                      ),
                    ),
                  ),
                  // Render the actual key-value pairs
                  ..._buildVarRows(
                    prevResults,
                    textColor,
                    hintColor,
                    borderColor,
                  ),
                ],
                const SizedBox(height: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildVarRows(
    Map<String, dynamic> results,
    Color textColor,
    Color hintColor,
    Color border,
  ) {
    // Filter out Uint8List / large binary from raw display,
    // but keep them in context visually if needed.
    final displayEntries = results.entries
        .where((e) => e.value is! List || (e.value as List).length < 500)
        .take(12)
        .toList();

    return displayEntries.map((e) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: border, width: 0.5)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Text(
                e.key,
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
                _previewValue(e.value),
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
    }).toList();
  }

  String _previewValue(dynamic v) {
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
}
