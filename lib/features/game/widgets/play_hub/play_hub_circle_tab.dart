import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/circles/models/circle.dart';
import 'package:noa/features/circles/providers/circle_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_island_row.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_states.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// The player's circle (a few players who share one thing) or their open
/// invite, at the top of the People hub's Connections list. Every row closes
/// the hub and tells it in the shared NPC talk overlay, the same as its
/// push. Nothing while loading, on an error, or with no circle.
class PlayHubCircleRows extends ConsumerWidget {
  const PlayHubCircleRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Viewing marks it seen: the dot's read catches up.
    ref.listen(circleCurrentProvider, (_, next) {
      if (next.hasValue) {
        ref.invalidate(circleBadgeProvider);
      }
    });
    final current = ref.watch(circleCurrentProvider).value;
    final rows = current == null
        ? const <Widget>[]
        : _rows(context, ref, current);
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++)
          rows[i]
              .animate()
              .fadeIn(
                delay: RetroAnimationConfig.staggerDelay(i.clamp(0, 8)),
                duration: RetroAnimationConfig.quickDuration,
              )
              .slideY(begin: 0.12, end: 0, curve: Curves.easeOutCubic),
        const SizedBox(height: 8),
      ],
    );
  }

  List<Widget> _rows(
    BuildContext context,
    WidgetRef ref,
    CircleCurrent current,
  ) {
    final circles = ref.read(circleProvider.notifier);
    void run(void Function() open) {
      Navigator.of(context).maybePop();
      open();
    }

    final invite = current.invite;
    if (invite != null) {
      return [
        _InviteRow(
          invite: invite,
          onTap: () => run(() => circles.openInvite(invite)),
        ),
      ];
    }
    final circle = current.circle;
    if (circle == null) {
      return const [];
    }
    final q = circle.question;
    final story = circle.latestStory;
    return [
      PlayHubSectionLabel(circle.title),
      _CircleStatusLine(circle: circle),
      const SizedBox(height: 8),
      if (circle.canContinue && !circle.continuing) ...[
        PlayHubIslandRow(
          semanticLabel: 'Your circle ends soon. Keep going?',
          onTap: () => run(() => circles.openEnding(circle)),
          leading: const _RowIcon(Icons.autorenew_rounded, accent: true),
          title: 'Keep going?',
          subtitle: 'It ends in a couple of days',
          badge: const _NewDot(),
        ),
        const SizedBox(height: 8),
      ],
      PlayHubIslandRow(
        semanticLabel: q == null ? 'This week' : 'This week: ${q.question}',
        onTap: () => run(() => circles.openQuestion(circle)),
        leading: const _RowIcon(Icons.forum_outlined),
        title: q?.question ?? 'This week',
        subtitle: _questionLine(circle, q),
        badge:
            (circle.unreadReplies > 0 ||
                (circle.isMember && (q?.canReply ?? false)))
            ? const _NewDot()
            : null,
      ),
      const SizedBox(height: 8),
      PlayHubIslandRow(
        semanticLabel: 'Stories',
        onTap: () => run(() => unawaited(circles.openStories(circle))),
        leading: const _RowIcon(Icons.auto_stories_outlined),
        title: story == null ? 'Stories' : "This week's story",
        subtitle: story == null
            ? 'The first one comes on Sunday'
            : _firstLine(story.text),
        badge: circle.unreadStories > 0 ? const _NewDot() : null,
      ),
      if (circle.others.isNotEmpty) ...[
        const SizedBox(height: 12),
        const PlayHubSectionLabel('Members'),
        for (final m in circle.others) ...[
          _MemberRow(
            member: m,
            onTap: () => run(
              () => ref
                  .read(mapMarkerUiProvider.notifier)
                  .openFriendCard(
                    userId: m.userId,
                    name: m.name,
                    avatarUrl: m.avatarUrl,
                  ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
      if (circle.isMember)
        Center(
          child: TextButton(
            onPressed: () => run(() => circles.openLeave(circle)),
            child: Text(
              'Leave circle',
              style: AppTypography.bodySmall(
                context,
                color: AppColors.textSecondary(context),
              ),
            ),
          ),
        ),
    ];
  }

  static String _questionLine(Circle circle, CircleQuestion? q) {
    if (q == null) {
      return circle.status == CircleStatus.forming
          ? 'Starts once 3 of you have joined'
          : 'A new question comes on Monday';
    }
    final n = q.replies.length;
    final answers = n == 1 ? '1 answer' : '$n answers';
    if (q.myReply != null) {
      return 'You answered · $answers';
    }
    return circle.isMember && q.canReply ? 'Tap to answer · $answers' : answers;
  }

  static String _firstLine(String text) {
    final line = text.trim().split('\n').first;
    return line.isEmpty ? 'Tap to read' : line;
  }
}

/// "Week 2 of 4 · 5 members", or how far a forming / ended circle is.
class _CircleStatusLine extends StatelessWidget {
  const _CircleStatusLine({required this.circle});

  final Circle circle;

  @override
  Widget build(BuildContext context) {
    final members = circle.members.length;
    final who = members == 1 ? '1 member' : '$members members';
    final text = switch (circle.status) {
      CircleStatus.forming => 'Starting soon · $who',
      CircleStatus.ended => 'This circle has ended · add the others as friends',
      CircleStatus.active =>
        circle.question?.week == null
            ? who
            : 'Week ${circle.question!.week} · $who',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        text,
        style: AppTypography.bodySmall(
          context,
          color: AppColors.textSecondary(context),
        ),
      ),
    );
  }
}

class _InviteRow extends StatelessWidget {
  const _InviteRow({required this.invite, required this.onTap});

  final CircleInvite invite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final npc = invite.npc;
    final url = npc?.imageUrl;
    final key = npc?.npcId;
    final line = invite.invitedCount > 0
        ? "You're invited · ${invite.joinedCount} of ${invite.invitedCount} joined"
        : "You're invited";
    return PlayHubIslandRow(
      semanticLabel: '${invite.title}. $line',
      onTap: onTap,
      leading: (url != null && key != null)
          ? NoaAvatar(
              url: url,
              cacheKey: key,
              size: PlayHubIslandRow.avatarSize,
              fit: BoxFit.contain,
            )
          : const _RowIcon(Icons.groups_2_outlined, accent: true),
      title: invite.title,
      subtitle: line,
      badge: const _NewDot(),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.onTap});

  final CircleMember member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final url = member.avatarUrl;
    return PlayHubIslandRow(
      semanticLabel: '${member.name}. See their card',
      onTap: onTap,
      leading: url != null
          ? NoaAvatar(
              url: url,
              cacheKey: member.avatarId ?? member.userId,
              size: PlayHubIslandRow.avatarSize,
              fit: BoxFit.contain,
            )
          : const _RowIcon(Icons.person_outline),
      title: member.name,
      subtitle: 'See their card',
    );
  }
}

class _RowIcon extends StatelessWidget {
  const _RowIcon(this.icon, {this.accent = false});

  final IconData icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Icon(
      icon,
      color: accent ? AppColors.primary : AppColors.textSecondary(context),
    );
  }
}

/// The same red dot as the tab and 👾.
class _NewDot extends StatelessWidget {
  const _NewDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
    );
  }
}
