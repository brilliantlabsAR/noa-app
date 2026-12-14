import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/advice/models/advice_summary.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/month_recap/providers/month_recap_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_island_row.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// The newest advice summaries on the player's own asks, under "Today's
/// chapter". Unread ones carry a dot. Tap closes the hub and the player's
/// shadow tells it, the same as the `advice_summary` push; opening it marks
/// it read, so the helpers get `advice_read` even when the push was missed.
/// Nothing while loading, on an error, or with no summaries yet.
class PlayHubAdviceRows extends ConsumerWidget {
  const PlayHubAdviceRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows =
        ref.watch(adviceSummaryListProvider).value ?? const <AdviceSummary>[];
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final summary in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AdviceRow(
              summary: summary,
              onTap: () {
                Navigator.of(context).maybePop();
                ref.read(adviceSummaryProvider.notifier).open(summary);
              },
            ),
          ),
      ],
    );
  }
}

class _AdviceRow extends StatelessWidget {
  const _AdviceRow({required this.summary, required this.onTap});

  final AdviceSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shadow = summary.shadow;
    final url = shadow?.imageUrl;
    final key = shadow?.npcId;
    final count = summary.count;
    // Same pattern as "Today's chapter": a short label in bold, the content
    // (the question) in the line under it.
    final title = count <= 0
        ? 'Advice for you'
        : (count == 1 ? 'Advice from 1 player' : 'Advice from $count players');
    final challenge = summary.challenge?.trim() ?? '';
    final line = challenge.isNotEmpty
        ? challenge
        : (shadow == null ? 'Tap to hear it' : 'Told by ${shadow.name}');
    return PlayHubIslandRow(
      semanticLabel: summary.read ? '$title. $line' : 'New. $title. $line',
      onTap: onTap,
      leading: (url != null && key != null)
          ? NoaAvatar(
              url: url,
              cacheKey: key,
              size: PlayHubIslandRow.avatarSize,
              fit: BoxFit.contain,
            )
          : const Text(
              '💡',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, height: 1),
            ),
      title: title,
      subtitle: line,
      badge: summary.read
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
    );
  }
}

/// "Your October in Noa" on top of Connections while a recap exists: its
/// push is the only other way in.
class PlayHubMonthRecapRow extends ConsumerWidget {
  const PlayHubMonthRecapRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recap = ref.watch(monthRecapLatestProvider).value;
    if (recap == null) {
      return const SizedBox.shrink();
    }
    final first = recap.stats.lines.firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PlayHubIslandRow(
        semanticLabel: recap.title,
        onTap: () {
          Navigator.of(context).maybePop();
          ref.read(monthRecapProvider.notifier).open(recap);
        },
        leading: const Text(
          '🗓️',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 26, height: 1),
        ),
        title: recap.title,
        subtitle: first ?? 'Tap to hear your month',
      ),
    );
  }
}
