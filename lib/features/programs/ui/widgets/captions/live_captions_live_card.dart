import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/providers/live_captions_live_provider.dart';
import 'package:noa/services/halo_text_hold.dart';

/// The running Live Captions / Translator step in the run popup: recent
/// lines in any script (Halo shows Latin letters only), the words in
/// progress, Finish and the auto-close countdown.
class LiveCaptionsLiveCard extends ConsumerWidget {
  const LiveCaptionsLiveCard({super.key});

  static const int _shownEntries = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveCaptionsLiveProvider);
    if (live == null) {
      return const SizedBox.shrink();
    }
    final caption = AppTypography.body(
      context,
      fontSize: 11,
    ).copyWith(color: AppColors.textSecondary(context));
    const main = TextStyle(fontSize: 15, height: 1.45, color: Colors.white);
    final dim = main.copyWith(fontSize: 12, color: const Color(0xFF8A8A8E));
    final entries = live.entries.sublist(
      math.max(0, live.entries.length - _shownEntries),
    );

    void send(HaloTextControl control) =>
        ref.read(haloTextControlProvider).add(control);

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entries.isEmpty && live.inProgress.isEmpty)
                  Text(GuidedUiStrings.liveCaptionsWaiting, style: dim),
                for (final entry in entries) ...[
                  if (live.translator && entry.translation != null) ...[
                    Text(entry.translation!, style: main),
                    Text(entry.source, style: dim),
                  ] else
                    Text(entry.source, style: live.translator ? dim : main),
                  const SizedBox(height: 4),
                ],
                if (live.inProgress.isNotEmpty)
                  Text(live.inProgress, style: dim),
              ],
            ),
          ),
          if (live.closingIn != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    GuidedUiStrings.liveCaptionsClosingIn(live.closingIn!),
                    style: caption.copyWith(color: AppColors.accent),
                  ),
                ),
                FilledButton(
                  onPressed: () => send(HaloTextControl.keepGoing),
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
                ? GuidedUiStrings.liveCaptionsOnHalo
                : GuidedUiStrings.liveCaptionsOnPhone,
            style: caption,
          ),
          const SizedBox(height: 6),
          Center(
            child: OutlinedButton.icon(
              onPressed: () => send(HaloTextControl.finish),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text(GuidedUiStrings.teleprompterFinish),
            ),
          ),
        ],
      ),
    );
  }
}
