import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/simple/nodes/play_media_node.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_result_actions.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';

/// The finished run's output: text, a photo and / or audio. Photo and audio
/// open the same media viewer the Play Media step uses.
class RunPopupOutputView extends StatelessWidget {
  const RunPopupOutputView({
    super.key,
    required this.output,
    required this.showsOnGlasses,
  });

  final RunPopupOutput output;
  final bool showsOnGlasses;

  static const double _maxImageHeight = 220;
  static const double _maxTextHeight = 160;

  @override
  Widget build(BuildContext context) {
    if (output.isEmpty) {
      return _Note(
        icon: showsOnGlasses ? Icons.visibility_rounded : Icons.check_rounded,
        text: showsOnGlasses ? 'Shown on your glasses.' : 'Finished.',
      );
    }

    final children = <Widget>[
      Row(
        children: [
          Expanded(
            child: Text(
              'Result',
              style: AppTextStyles.caption(context)
                  .copyWith(color: ProgramTheme.textSecondary(context)),
            ),
          ),
          RunPopupResultActions(
            image: output.image,
            audio: output.audio,
            text: output.text,
            showFullView: false,
          ),
        ],
      ),
      if (output.image != null)
        GestureDetector(
          onTap: () => PlayMediaNode.showMediaDialog(
            context: context,
            imageBytes: output.image,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _maxImageHeight),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                output.image!,
                // Decode no wider than the screen; Image.memory never upscales.
                cacheWidth:
                    (MediaQuery.sizeOf(context).width *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      if (output.text != null)
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: _maxTextHeight),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ProgramTheme.cardSurface(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ProgramTheme.border(context)),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              output.text!,
              style: AppTextStyles.primary(
                context,
                fontSize: 13,
              ).copyWith(color: ProgramTheme.textPrimary(context)),
            ),
          ),
        ),
      if (output.audio != null)
        _AudioChip(
          onTap: () => PlayMediaNode.showMediaDialog(
            context: context,
            audioBytes: output.audio,
          ),
        ),
    ];

    return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              children[i],
            ],
          ],
        )
        .animate()
        .fadeIn(duration: 260.ms)
        .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic);
  }
}

class _AudioChip extends StatelessWidget {
  const _AudioChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ProgramTheme.cardSurface(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(
                Icons.play_circle_fill_rounded,
                color: ProgramTheme.fabPlay,
                size: 28,
              ),
              const SizedBox(width: 10),
              Text(
                'Play audio',
                style: AppTextStyles.emphasis(
                  context,
                  fontSize: 13,
                ).copyWith(color: ProgramTheme.textPrimary(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: ProgramTheme.success, size: 18),
        const SizedBox(width: 8),
        Text(
          text,
          style: AppTextStyles.emphasis(
            context,
            fontSize: 13,
          ).copyWith(color: ProgramTheme.textPrimary(context)),
        ),
      ],
    ).animate().fadeIn(duration: 260.ms);
  }
}
