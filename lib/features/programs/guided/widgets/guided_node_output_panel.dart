import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/utils/node_result_preview.dart';

/// Collapsible output strip for [GuidedNodeDetailScreen].
///
/// Shows the latest execution result for [nodeId]. Auto-expands when
/// [expandAfterRun] is true (set after a test run from the detail screen).
class GuidedNodeOutputPanel extends ConsumerStatefulWidget {
  const GuidedNodeOutputPanel({
    super.key,
    required this.nodeId,
    required this.expandAfterRun,
    required this.dividerColor,
  });

  final String nodeId;
  final bool expandAfterRun;
  final Color dividerColor;

  @override
  ConsumerState<GuidedNodeOutputPanel> createState() =>
      _GuidedNodeOutputPanelState();
}

class _GuidedNodeOutputPanelState extends ConsumerState<GuidedNodeOutputPanel> {
  bool _expanded = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GuidedNodeOutputPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expandAfterRun && !oldWidget.expandAfterRun) {
      setState(() => _expanded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(simpleExecutionResultsProvider)[widget.nodeId];
    if (result == null) {
      return const SizedBox.shrink();
    }
    final maxHeight = MediaQuery.sizeOf(context).height * 0.4;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 1, color: widget.dividerColor),
        Material(
          color: const Color(0xFFE8EDF8),
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: const Color(0xFF4eaef9),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      GuidedUiStrings.outputSectionTitle,
                      style: AppTextStyles.emphasis(context, fontSize: 12),
                    ),
                  ),
                  Text(
                    _expanded
                        ? GuidedUiStrings.outputCollapse
                        : GuidedUiStrings.outputExpand,
                    style: AppTextStyles.secondary(context)
                        .copyWith(fontSize: 11, color: const Color(0xFF4eaef9)),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_expanded) ...[
          Container(height: 1, color: widget.dividerColor),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Scrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                primary: false,
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: _NodeExecutionResultBody(result: result),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _NodeExecutionResultBody extends StatelessWidget {
  const _NodeExecutionResultBody({required this.result});

  final dynamic result;

  @override
  Widget build(BuildContext context) {
    final preview = NodeResultPreview.from(result);
    if (preview == null) {
      return const SizedBox.shrink();
    }
    return switch (preview.kind) {
      NodeResultPreviewKind.image => _ImageResultView(bytes: preview.image!),
      NodeResultPreviewKind.audio => _TextResultView(
        text: GuidedUiStrings.outputAudioBytes(preview.audio!.length),
      ),
      NodeResultPreviewKind.text => _TextResultView(text: preview.text!),
      NodeResultPreviewKind.json => _JsonResultView(data: preview.json),
    };
  }
}

class _ImageResultView extends StatelessWidget {
  const _ImageResultView({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width - 48;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.memory(
        bytes,
        // Decode no wider than the screen; Image.memory never upscales.
        cacheWidth:
            (MediaQuery.sizeOf(context).width *
                    MediaQuery.devicePixelRatioOf(context))
                .round(),
        fit: BoxFit.contain,
        width: maxWidth,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) {
          return Text(
            GuidedUiStrings.outputImageDecodeFailed,
            style: AppTextStyles.secondary(context, fontSize: 12),
          );
        },
      ),
    );
  }
}

class _TextResultView extends StatelessWidget {
  const _TextResultView({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SelectableText(
      text,
      style: AppTextStyles.input(context, fontSize: 12).copyWith(height: 1.45),
    );
  }
}

class _JsonResultView extends StatelessWidget {
  const _JsonResultView({required this.data});

  final dynamic data;

  @override
  Widget build(BuildContext context) {
    try {
      final encoded = const JsonEncoder.withIndent('  ').convert(data);
      return SelectableText(
        encoded,
        style: AppTextStyles.input(
          context,
          fontSize: 11,
        ).copyWith(fontFamily: 'monospace', height: 1.4),
      );
    } catch (_) {
      return _TextResultView(text: data.toString());
    }
  }
}
