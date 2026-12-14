import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/features/programs/constants/node_save_as_defaults.dart';
import 'package:noa/features/programs/services/program_run_preparer.dart';
import 'package:noa/features/programs/simple/components/context_var_picker_button.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';

/// HTTP / webhook nodes whose JSON fields only appear after a test run.
const Set<String> _jsonApiLiveRunTypes = {
  NodeTypeIds.httpApi,
  NodeTypeIds.n8n,
  NodeTypeIds.openclaw,
  NodeTypeIds.webhookTrigger,
};

/// saveAs roots that need a live run to expose dotted JSON paths in the picker.
const Set<String> _liveJsonSaveAsRoots = {
  NodeSaveAsDefaults.apiResponse,
  NodeSaveAsDefaults.openclawResult,
  NodeSaveAsDefaults.webhookPayload,
};

String? _templateInner(String? template) {
  if (template == null || template.isEmpty) {
    return null;
  }
  final match = RegExp(r'^\{\{(.+)\}\}$').firstMatch(template.trim());
  return match?.group(1)?.trim();
}

/// True when the picked template is a binary/static slot (imageBytes, etc.).
bool isStaticBinaryTemplate(String? template) {
  final inner = _templateInner(template);
  if (inner == null || inner.isEmpty) {
    return false;
  }
  final segments = inner.split('.');
  final root = segments.first;
  if (NodeOutputKeys.binaryOutputKeys.contains(root)) {
    return true;
  }
  for (final segment in segments) {
    if (segment == NodeOutputKeys.imageBytes ||
        segment == NodeOutputKeys.audioBytes ||
        segment == NodeOutputKeys.editedImage) {
      return true;
    }
  }
  return false;
}

/// True when the selection is an API / webhook JSON variable (needs live run).
///
/// [apiRoots] are the Save As names of the API / webhook steps above, so a
/// custom name like `{{weather}}` counts too.
bool templateNeedsLiveJsonRun(
  String? template, {
  Set<String> apiRoots = const {},
}) {
  final inner = _templateInner(template);
  if (inner == null || inner.isEmpty) {
    return false;
  }
  final root = inner.split('.').first;
  if (_liveJsonSaveAsRoots.contains(root) || apiRoots.contains(root)) {
    return true;
  }
  if (inner.contains('.body.') ||
      inner.contains('.rawBody') ||
      inner.endsWith('.response')) {
    return true;
  }
  return false;
}

bool _upstreamIsJsonApiNode(SimpleNode upstream) {
  return _jsonApiLiveRunTypes.contains(upstream.type);
}

/// The name an API / webhook step's reply is saved under.
String _saveAsRoot(SimpleNode node) {
  final configured = node.config[NodeFieldKeys.saveAs]?.toString().trim();
  if (configured != null && configured.isNotEmpty) {
    return configured;
  }
  return switch (node.type) {
    NodeTypeIds.openclaw => NodeSaveAsDefaults.openclawResult,
    NodeTypeIds.webhookTrigger => NodeSaveAsDefaults.webhookPayload,
    _ => NodeSaveAsDefaults.apiResponse,
  };
}

/// Upstream HTTP / n8n / Openclaw nodes not run yet (text/json pickers only).
List<SimpleNode> upstreamJsonApiNodesNeedingRun({
  required String programId,
  required SimpleNode node,
  required WidgetRef ref,
  ContextVarDataType dataType = ContextVarDataType.any,
}) {
  if (dataType == ContextVarDataType.image ||
      dataType == ContextVarDataType.audio) {
    return [];
  }

  final graph = ref.read(simpleGraphProvider(programId));
  final results = ref.read(simpleExecutionResultsProvider);
  final order = graph.topologicalOrder;
  final myIndex = order.indexOf(node.id);
  if (myIndex <= 0) {
    return [];
  }

  final pending = <SimpleNode>[];
  for (var i = myIndex - 1; i >= 0; i--) {
    final upstream = graph.byId[order[i]];
    if (upstream == null) {
      continue;
    }
    if (!_upstreamIsJsonApiNode(upstream)) {
      continue;
    }
    if (results.containsKey(upstream.id)) {
      continue;
    }
    pending.add(upstream);
  }
  return pending;
}

/// Whether the “run upstream for live fields” banner should appear.
bool shouldShowUpstreamRunPrompt({
  required String programId,
  required SimpleNode node,
  required WidgetRef ref,
  ContextVarDataType dataType = ContextVarDataType.any,
  String? currentValue,
}) {
  if (dataType == ContextVarDataType.image ||
      dataType == ContextVarDataType.audio) {
    return false;
  }

  if (isStaticBinaryTemplate(currentValue)) {
    return false;
  }

  final pending = upstreamJsonApiNodesNeedingRun(
    programId: programId,
    node: node,
    ref: ref,
    dataType: dataType,
  );
  if (pending.isEmpty) {
    return false;
  }

  // Nothing selected yet — nudge only when a JSON/API step is upstream.
  if (currentValue == null || currentValue.trim().isEmpty) {
    return true;
  }

  // Already picked imageBytes / audio / display — not an API path.
  if (!templateNeedsLiveJsonRun(
    currentValue,
    apiRoots: {for (final n in pending) _saveAsRoot(n)},
  )) {
    return false;
  }

  return true;
}

/// Prompts the user to run upstream HTTP / webhook steps for live JSON paths.
class GuidedUpstreamRunPrompt extends ConsumerStatefulWidget {
  const GuidedUpstreamRunPrompt({
    super.key,
    required this.programId,
    required this.node,
    this.dataType = ContextVarDataType.any,
    this.currentValue,
    this.compact = false,
  });

  final String programId;
  final SimpleNode node;
  final ContextVarDataType dataType;
  final String? currentValue;
  final bool compact;

  @override
  ConsumerState<GuidedUpstreamRunPrompt> createState() =>
      _GuidedUpstreamRunPromptState();
}

class _GuidedUpstreamRunPromptState
    extends ConsumerState<GuidedUpstreamRunPrompt> {
  String? _runningNodeId;

  Future<void> _runUpstream(SimpleNode upstream) async {
    setState(() => _runningNodeId = upstream.id);
    try {
      final result = await ref
          .read(programRunPreparerProvider)
          .runThroughNode(widget.programId, upstream.id);
      if (!mounted) {
        return;
      }
      if (result.ok) {
        LocalNotification.showSuccess(
          GuidedUiStrings.upstreamRunSuccess(upstream.label),
          duration: const Duration(seconds: 2),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _runningNodeId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(simpleExecutionResultsProvider);

    if (!shouldShowUpstreamRunPrompt(
      programId: widget.programId,
      node: widget.node,
      ref: ref,
      dataType: widget.dataType,
      currentValue: widget.currentValue,
    )) {
      return const SizedBox.shrink();
    }

    final pending = upstreamJsonApiNodesNeedingRun(
      programId: widget.programId,
      node: widget.node,
      ref: ref,
      dataType: widget.dataType,
    );
    if (pending.isEmpty) {
      return const SizedBox.shrink();
    }
    final accent = SimpleProgramTheme.editorAccent(context);

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: widget.compact ? 8 : 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.play_circle_outline_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  GuidedUiStrings.upstreamRunPromptTitle,
                  style: AppTextStyles.emphasis(context, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            GuidedUiStrings.upstreamRunPromptBody,
            style: AppTextStyles.secondary(context)
                .copyWith(fontSize: 11, height: 1.35),
          ),
          if (pending.any((n) => n.type == NodeTypeIds.webhookTrigger)) ...[
            const SizedBox(height: 4),
            Text(
              GuidedUiStrings.upstreamWebhookHint,
              style: AppTextStyles.secondary(context)
                  .copyWith(fontSize: 11, height: 1.35),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final upstream in pending)
                _UpstreamRunChip(
                  label:
                      _runningNodeId == upstream.id &&
                          upstream.type == NodeTypeIds.webhookTrigger
                      ? GuidedUiStrings.upstreamWaitingWebhook
                      : _chipLabel(upstream),
                  isRunning: _runningNodeId == upstream.id,
                  onRun: () => _runUpstream(upstream),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _chipLabel(SimpleNode upstream) {
    final info = NodeDisplayRegistry.getNodeInfo(upstream.type);
    final typeName = info?.displayName ?? upstream.type;
    final stepName = upstream.label.trim();
    if (stepName.isEmpty) {
      return '${GuidedUiStrings.upstreamRunAction} $typeName';
    }
    return '${GuidedUiStrings.upstreamRunAction} $stepName';
  }
}

class _UpstreamRunChip extends StatelessWidget {
  const _UpstreamRunChip({
    required this.label,
    required this.isRunning,
    required this.onRun,
  });

  final String label;
  final bool isRunning;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: isRunning ? null : onRun,
      icon: isRunning
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.play_arrow_rounded, size: 16),
      label: Text(
        label,
        style: SimpleProgramTheme.upstreamChipLabel(context),
        overflow: TextOverflow.visible,
        softWrap: true,
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
