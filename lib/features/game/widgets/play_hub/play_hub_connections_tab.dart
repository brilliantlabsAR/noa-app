import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/connections/models/story_connection.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/circles/providers/circle_provider.dart';
import 'package:noa/features/connections/providers/story_connection_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_advice_rows.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_circle_tab.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_island_row.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_states.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// The People hub's Connections section: the player's circle (or its
/// invite) first, then their connections from the last 30 days, newest
/// first. Weaker ones never push
/// and only show here. Tap closes the hub and the freed NPC tells it in the
/// shared overlay, the same as a push.
///
/// The newest advice summaries sit on top: their push is the only other way
/// in, and a missed banner is gone. The daily chapter is not here: it waits
/// over the avatar until read, and is not reread.
class PlayHubConnectionsTab extends ConsumerWidget {
  const PlayHubConnectionsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Game features off: say so instead of the lists (nothing is fetched).
    if (!ref.watch(appStateManagerProvider.select((s) => s.gameMode))) {
      return Center(
        child: SingleChildScrollView(
          child: PlayHubMessage(
            text:
                'Game features are off. Connections, circles and advice '
                'come back when you turn them on.',
            actionLabel: 'Turn on',
            onAction: () {
              unawaited(
                ref.read(appStateManagerProvider.notifier).setGameMode(true),
              );
            },
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The newest month recap, then advice summaries on the player's own
        // asks: a missed push can still be read.
        const PlayHubMonthRecapRow(),
        const PlayHubAdviceRows(),
        Expanded(child: _connections(context, ref)),
      ],
    );
  }

  Widget _connections(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storyConnectionListProvider);
    final current = ref.watch(circleCurrentProvider).value;
    final hasCircle = current?.invite != null || current?.circle != null;
    final List<Widget> below = async.when(
      loading: () => const [PlayHubLoading(compact: true)],
      error: (_, _) => [
        PlayHubMessage(
          text: "Couldn't load your connections.",
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(storyConnectionListProvider),
        ),
      ],
      data: (rows) => rows.isEmpty
          ? const [
              PlayHubMessage(
                text:
                    'No connections yet. A freed NPC will tell you when '
                    'someone shares something with you.',
              ),
            ]
          : [
              for (var i = 0; i < rows.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child:
                      _ConnectionRow(
                            connection: rows[i],
                            onTap: () {
                              Navigator.of(context).maybePop();
                              unawaited(
                                ref
                                    .read(storyConnectionsProvider.notifier)
                                    .openFromTap({
                                      'connection_id': rows[i].connectionId,
                                    }),
                              );
                            },
                          )
                          .animate()
                          .fadeIn(
                            delay: RetroAnimationConfig.staggerDelay(
                              i.clamp(0, 8),
                            ),
                            duration: RetroAnimationConfig.quickDuration,
                          )
                          .slideY(
                            begin: 0.12,
                            end: 0,
                            curve: Curves.easeOutCubic,
                          ),
                ),
            ],
    );
    // One list: the circle scrolls away with the connections, so a long
    // circle never squeezes them on a small phone. Pull to refresh.
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () {
        ref.invalidate(adviceSummaryListProvider);
        ref.invalidate(circleCurrentProvider);
        return ref.refresh(storyConnectionListProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          const PlayHubCircleRows(),
          if (hasCircle) const PlayHubSectionLabel('Connections'),
          ...below,
        ],
      ),
    );
  }
}

class _ConnectionRow extends StatelessWidget {
  const _ConnectionRow({required this.connection, required this.onTap});

  final StoryConnection connection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = connection;
    final npc = c.npc;
    final url = c.otherAvatarUrl ?? npc?.imageUrl;
    final key = c.otherAvatarUrl != null ? c.otherAvatarId : npc?.npcId;
    final topic = c.title ?? c.thing ?? c.connection ?? 'Something you share';
    // Nearby / same place say so first, like their header in the talk.
    final how = switch (c.kind) {
      ConnectionKind.nearby => 'Nearby · ',
      ConnectionKind.samePlace => 'Same place · ',
      ConnectionKind.connection => '',
    };
    final line = c.others > 0
        ? '${how}With ${c.otherName} · ${c.others} more share this'
        : '${how}With ${c.otherName}';
    return PlayHubIslandRow(
      semanticLabel: '$topic. $line',
      onTap: onTap,
      leading: (url != null && key != null)
          ? NoaAvatar(
              url: url,
              cacheKey: key,
              size: PlayHubIslandRow.avatarSize,
              fit: BoxFit.contain,
            )
          : Icon(
              Icons.auto_awesome_outlined,
              color: AppColors.textSecondary(context),
            ),
      title: topic,
      subtitle: line,
      badge: c.theirMessage == null
          ? null
          : const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Icon(
                Icons.mark_chat_unread_outlined,
                size: 18,
                color: AppColors.accent,
              ),
            ),
    );
  }
}
