import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/simple/nodes/play_media_node.dart';
import 'package:noa/features/programs/simple/utils/node_result_preview.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_result_actions.dart';

/// One step's result, opened from its chevron: a small fixed-size box so the
/// steps below only move a little. A photo fits inside it; text and JSON
/// scroll inside it. Copy / Save / Open (full view) sit under the content.
class RunPopupStepResult extends StatelessWidget {
  const RunPopupStepResult({super.key, required this.preview});

  /// Null when the step finished without anything to show.
  final NodeResultPreview? preview;

  /// Aligns the box with the step label (icon square 32 + gap 12).
  static const double indent = 44;
  static const double imageHeight = 140;
  static const double textMaxHeight = 120;

  @override
  Widget build(BuildContext context) {
    final p = preview;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(left: indent, top: 2, bottom: 6),
      decoration: BoxDecoration(
        color: ProgramTheme.cardSurface(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ProgramTheme.border(context)),
      ),
      child: p == null
          ? Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                'No output from this step.',
                style: AppTextStyles.caption(context)
                    .copyWith(color: ProgramTheme.textSecondary(context)),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                  child: _content(context, p),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: RunPopupResultActions(
                    image: p.image,
                    audio: p.audio,
                    text: p.copyText,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _content(BuildContext context, NodeResultPreview p) {
    switch (p.kind) {
      case NodeResultPreviewKind.image:
        return GestureDetector(
          onTap: () => PlayMediaNode.showMediaDialog(
            context: context,
            imageBytes: p.image,
          ),
          child: SizedBox(
            height: imageHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                p.image!,
                // Decode no wider than the screen; Image.memory never upscales.
                cacheWidth:
                    (MediaQuery.sizeOf(context).width *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        );
      case NodeResultPreviewKind.audio:
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => PlayMediaNode.showMediaDialog(
            context: context,
            audioBytes: p.audio,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.play_circle_fill_rounded,
                  color: ProgramTheme.fabPlay,
                  size: 26,
                ),
                const SizedBox(width: 8),
                Text(
                  'Play audio',
                  style: AppTextStyles.primary(
                    context,
                    fontSize: 13,
                  ).copyWith(color: ProgramTheme.textPrimary(context)),
                ),
              ],
            ),
          ),
        );
      case NodeResultPreviewKind.text:
      case NodeResultPreviewKind.json:
        final isJson = p.kind == NodeResultPreviewKind.json;
        return _ScrollingText(
          text: p.copyText ?? '',
          maxHeight: textMaxHeight,
          style: isJson
              ? AppTextStyles.input(context, fontSize: 11).copyWith(
                  fontFamily: 'monospace',
                  height: 1.4,
                  color: ProgramTheme.textPrimary(context),
                )
              : AppTextStyles.primary(context, fontSize: 13).copyWith(
                  height: 1.4,
                  color: ProgramTheme.textPrimary(context),
                ),
        );
    }
  }
}

/// Text that grows up to [maxHeight], then scrolls inside the box with a
/// visible thumb (so it reads as a box, not a second page).
class _ScrollingText extends StatefulWidget {
  const _ScrollingText({
    required this.text,
    required this.maxHeight,
    required this.style,
  });

  final String text;
  final double maxHeight;
  final TextStyle style;

  @override
  State<_ScrollingText> createState() => _ScrollingTextState();
}

class _ScrollingTextState extends State<_ScrollingText> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _controller,
          primary: false,
          padding: const EdgeInsets.only(right: 8),
          child: SelectableText(widget.text, style: widget.style),
        ),
      ),
    );
  }
}
