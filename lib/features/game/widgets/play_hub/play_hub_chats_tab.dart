import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_island_row.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_states.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/posts_list_talks.dart';
import 'package:noa/features/posts/providers/posts_lists_controller.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/widgets/candy/candy.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// The People hub's Chats section: Latest posts and New post on top, then
/// my chats with friends, newest first. Every row closes the hub and opens
/// in the shared talk overlay, the same as a push.
class PlayHubChatsTab extends ConsumerStatefulWidget {
  const PlayHubChatsTab({super.key});

  @override
  ConsumerState<PlayHubChatsTab> createState() => _PlayHubChatsTabState();
}

class _PlayHubChatsTabState extends ConsumerState<PlayHubChatsTab> {
  @override
  void initState() {
    super.initState();
    // Fresh on open (unread counts), as the chats list always was.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(dmThreadsProvider.notifier).reload());
      }
    });
  }

  /// Closes the hub, then opens [open] in the talk overlay.
  void _run(void Function() open) {
    Navigator.of(context).maybePop();
    open();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(dmThreadsProvider);
    // Someone's embryo (no avatar yet) landed: repaint their row.
    ref.watch(postsPortraitsProvider);
    final portraits = ref.read(postsPortraitsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _ActionButton(
                label: '📰 Latest posts',
                color: AppColors.candyBlue,
                onTap: () => _run(
                  ref.read(postsListsControllerProvider.notifier).openLatest,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ActionButton(
                label: '✍️ New post',
                color: AppColors.primary,
                onTap: () => _run(
                  () => unawaited(
                    ref
                        .read(postsTalkControllerProvider.notifier)
                        .openCompose(),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: async.when(
            loading: () => const PlayHubLoading(),
            error: (_, _) => PlayHubMessage(
              text: "Couldn't load your chats.",
              actionLabel: 'Try again',
              onAction: () =>
                  unawaited(ref.read(dmThreadsProvider.notifier).reload()),
            ),
            data: (threads) => threads.isEmpty
                ? const PlayHubMessage(
                    text:
                        "No chats yet. Open a friend's card and tap Message, "
                        'or post something for everyone on the map.',
                  )
                : RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () =>
                        ref.read(dmThreadsProvider.notifier).reload(),
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: threads.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final t = threads[i];
                        return _ChatRow(
                              thread: t,
                              embryo: portraits.embryoFor(t.with_),
                              onTap: () => _run(
                                () => ref
                                    .read(postsTalkControllerProvider.notifier)
                                    .openDm(t.with_),
                              ),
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
                            );
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Latest posts / New post: candy buttons like the rest of the app. The
/// label grows the button at large text instead of being clipped.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CandyButton(
      color: color,
      semanticLabel: label,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.title(
            context,
            fontSize: 14,
          ).copyWith(color: CandyStyle.inkOn(color)),
        ),
      ),
    );
  }
}

/// One chat: their face (or embryo), name, the last message and how many
/// are new.
class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.thread,
    required this.embryo,
    required this.onTap,
  });

  final DmThread thread;
  final String? embryo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final friend = thread.with_;
    final unread = thread.unreadCount;
    final preview = chatPreview(thread);
    return PlayHubIslandRow(
      semanticLabel: unread > 0
          ? '${friend.displayName}, $unread new. $preview'
          : '${friend.displayName}. $preview',
      onTap: onTap,
      leading: _face(context),
      title: friend.displayName,
      subtitle: preview,
      badge: unread > 0 ? _UnreadCount(unread) : null,
    );
  }

  Widget _face(BuildContext context) {
    final url = thread.with_.avatarUrl;
    final key = thread.with_.avatarCacheKey;
    if (url != null && key != null) {
      return NoaAvatar(
        url: url,
        cacheKey: key,
        size: PlayHubIslandRow.avatarSize,
        fit: BoxFit.contain,
      );
    }
    final asset = embryo;
    if (asset != null) {
      return NoaAvatar(
        assetPath: asset,
        size: PlayHubIslandRow.avatarSize,
        fit: BoxFit.contain,
      );
    }
    return Icon(Icons.person_outline, color: AppColors.textSecondary(context));
  }
}

/// How many messages are new, in the accent red of the hub's dots.
class _UnreadCount extends StatelessWidget {
  const _UnreadCount(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: AppTypography.body(
          context,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.textOnPrimary,
        ),
      ),
    );
  }
}
