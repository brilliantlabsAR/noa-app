import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/widgets/game_off_badge.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/features/avatar/widgets/attributes_influences_section.dart';
import 'package:noa/features/avatar/widgets/attributes_my_npcs_section.dart';
import 'package:noa/features/avatar/widgets/attributes_summary_hero_box.dart';
import 'package:noa/features/avatar/widgets/attributes_traits_section.dart';
import 'package:noa/features/avatar/widgets/growth_hud_page_shell.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';

/// Attributes page — Growth HUD player card + character bio.
class GrowthHudStatCardPage extends ConsumerWidget {
  const GrowthHudStatCardPage({super.key, required this.cardHeight});

  final double cardHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);

    final profile = profileAsync.value;
    final displayName = ref.watch(currentUserDisplayNameProvider);
    final isGenesisCompleted = profile?.isGenesisCompleted ?? false;

    final level = isGenesisCompleted ? (profile?.level ?? 0) : 0;
    final growthPointsToNext = isGenesisCompleted
        ? (profile?.resolvedGrowthPointsToNextLevel ?? 0)
        : 0.0;
    final pointsIntoCurrent = isGenesisCompleted
        ? profile?.resolvedPointsIntoCurrentLevel
        : null;

    final characterBio = isGenesisCompleted
        ? (profile?.characterBio.trim() ?? '')
        : '';

    final keys = ref.watch(coachMarkKeysProvider);
    return GrowthHudPageShell(
      cardHeight: cardHeight,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis != Axis.vertical) {
            return false;
          }
          if (notification is ScrollUpdateNotification ||
              notification is ScrollEndNotification) {
            ref
                .read(growthHudAttributesScrollOffsetProvider.notifier)
                .setOffset(notification.metrics.pixels);
          }
          return false;
        },
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.only(
            top: GrowthHudLayoutConstants.cardInnerTopPadding,
            bottom:
                12 + GrowthHudLayoutConstants.sheetContentBottomInset(context),
          ),
          // Key must be a descendant of SingleChildScrollView so
          // Scrollable.maybeOf finds the vertical card scroller.
          child: KeyedSubtree(
            key: keys.growthHudAttributesScrollKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _AttributesHeader(),
                const _GameOffNote(),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: AttributesSummaryHeroBox(
                    displayName: displayName,
                    level: level,
                    growthPointsToNextLevel: growthPointsToNext,
                    pointsIntoCurrentLevel: pointsIntoCurrent,
                  ),
                ),
                const SizedBox(height: 12),
                AttributesTraitsSection(characterBio: characterBio),
                const AttributesInfluencesSection(),
                const SizedBox(height: 16),
                const AttributesMyNpcsSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AttributesHeader extends StatelessWidget {
  const _AttributesHeader();

  @override
  Widget build(BuildContext context) {
    final titleStyle = GrowthHudTheme.headerTitle(
      context,
      fontSize: GrowthHudLayoutConstants.headerTitleFontSize,
    ).copyWith(height: 1.05, letterSpacing: 0.5);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
      child: Row(
        children: [
          const SizedBox(width: 44),
          Expanded(
            child: Text(
              AppTypography.structuralLabel('Attributes'),
              textAlign: TextAlign.center,
              style: titleStyle,
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// Game features off: what is shown is kept, but nothing grows. Says so,
/// with a way back on.
class _GameOffNote extends ConsumerWidget {
  const _GameOffNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gameOn = ref.watch(appStateManagerProvider.select((s) => s.gameMode));
    if (gameOn) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        children: [
          const GameOffBadge(),
          const SizedBox(height: 6),
          Text(
            'Growth and levels are paused while game features are off.',
            textAlign: TextAlign.center,
            style: AppTypography.body(
              context,
              fontSize: AppTypography.bodySmallSize,
              color: AppColors.textSecondary(context),
            ),
          ),
          TextButton(
            onPressed: () {
              unawaited(
                ref.read(appStateManagerProvider.notifier).setGameMode(true),
              );
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            child: Text(
              'Turn on',
              style: AppTypography.body(
                context,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
