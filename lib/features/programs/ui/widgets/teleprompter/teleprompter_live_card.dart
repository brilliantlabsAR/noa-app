import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/providers/teleprompter_live_provider.dart';
import 'package:noa/services/teleprompter/teleprompter_active_provider.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

/// The running Teleprompter step in the run popup: the text with the same
/// colours as the glass, and Next line / Pause / Finish. The only view in
/// Phone mode; a mirror with Halo.
class TeleprompterLiveCard extends ConsumerWidget {
  const TeleprompterLiveCard({super.key});

  /// Words shown before and after the current one.
  static const int _before = 10;
  static const int _after = 40;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(teleprompterLiveProvider);
    if (live == null) {
      return const SizedBox.shrink();
    }
    final current = live.currentWord - 1;
    final from = math.max(0, current - _before);
    final to = math.min(live.words.length, current + _after);
    final base = TextStyle(
      fontFamily: AppFonts.smooth,
      fontSize: 15,
      height: 1.6,
      color: _rgb(TeleprompterGeometry.aheadRgb),
    );
    final caption = AppTypography.body(
      context,
      fontSize: 11,
    ).copyWith(color: AppColors.textSecondary(context));

    void send(TeleprompterControl control) =>
        ref.read(teleprompterControlProvider).add(control);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  if (from > 0) TextSpan(text: '… ', style: base),
                  for (var i = from; i < to; i++)
                    TextSpan(
                      text: '${live.words[i]} ',
                      style: base.copyWith(
                        color: _rgb(
                          i < current
                              ? TeleprompterGeometry.readRgb
                              : i == current
                              ? TeleprompterGeometry.currentRgb
                              : TeleprompterGeometry.aheadRgb,
                        ),
                      ),
                    ),
                  if (to < live.words.length) TextSpan(text: '…', style: base),
                ],
              ),
              semanticsLabel: GuidedUiStrings.teleprompterLiveLabel,
            ),
          ),
          if (live.closingIn != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    GuidedUiStrings.teleprompterClosingIn(live.closingIn!),
                    style: caption.copyWith(color: AppColors.accent),
                  ),
                ),
                FilledButton(
                  onPressed: () => send(TeleprompterControl.keepGoing),
                  child: const Text(GuidedUiStrings.teleprompterKeepGoing),
                ),
              ],
            ),
          ],
          if (live.notice != null) ...[
            const SizedBox(height: 6),
            Text(live.notice!, style: caption),
          ],
          const SizedBox(height: 6),
          Text(
            live.onHalo
                ? '${GuidedUiStrings.teleprompterOnHalo} '
                      '${GuidedUiStrings.teleprompterButtonsHelp}'
                : GuidedUiStrings.teleprompterOnPhone,
            style: caption,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              if (live.mode == TeleprompterMode.pace)
                OutlinedButton.icon(
                  onPressed: () => send(TeleprompterControl.togglePause),
                  icon: Icon(
                    live.paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 18,
                  ),
                  label: Text(
                    live.paused
                        ? GuidedUiStrings.teleprompterResume
                        : GuidedUiStrings.teleprompterPause,
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => send(TeleprompterControl.nextLine),
                  icon: const Icon(Icons.keyboard_double_arrow_down, size: 18),
                  label: const Text(GuidedUiStrings.teleprompterNextLine),
                ),
              OutlinedButton.icon(
                onPressed: () => send(TeleprompterControl.finish),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text(GuidedUiStrings.teleprompterFinish),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Color _rgb(int rgb) => Color(0xFF000000 | rgb);
}
