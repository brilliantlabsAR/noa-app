import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/features/avatar/utils/growth_level_progress.dart';

/// Name, level and segmented GROWTH bar on a blue box: the top of the
/// Attributes page, and of a friend's card (which shows the name above, so
/// passes no [displayName]).
class AttributesSummaryHeroBox extends StatelessWidget {
  const AttributesSummaryHeroBox({
    super.key,
    this.displayName,
    required this.level,
    required this.growthPointsToNextLevel,
    this.pointsIntoCurrentLevel,
  });

  final String? displayName;
  final int level;
  final double growthPointsToNextLevel;
  final double? pointsIntoCurrentLevel;

  @override
  Widget build(BuildContext context) {
    final lvlStr = StatCardConstants.levelTemplate.replaceAll(
      '%1',
      level.toString().padLeft(2, '0'),
    );
    final progress = resolveGrowthLevelProgress(
      pointsIntoCurrentLevel: pointsIntoCurrentLevel,
      growthPointsToNextLevel: growthPointsToNextLevel,
    );

    const onBlue = GrowthHudTheme.cardTextOnBlue;
    final name = displayName;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: GrowthHudTheme.cardBlue,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (name != null) ...[
            Text(
              AppTypography.structuralLabel(name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  GrowthHudTheme.playerNameLarge(
                    context,
                    fontSize: GrowthHudLayoutConstants.statNameFontSize,
                  ).copyWith(
                    color: onBlue,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                lvlStr,
                style: GrowthHudTheme.levelHeader(context).copyWith(
                  fontSize: GrowthHudLayoutConstants.statLevelFontSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  progress.ratioLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: GrowthHudTheme.levelHeader(context).copyWith(
                    fontSize: GrowthHudLayoutConstants.statLevelFontSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                AppTypography.structuralLabel(StatCardConstants.statGrowth),
                style: GrowthHudTheme.statLabel(context)
                    .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Expanded(child: SegmentedGrowthBar(progress: progress.fraction)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ten pixel segments filled to [progress] (0…1): the Growth bar.
class SegmentedGrowthBar extends StatelessWidget {
  const SegmentedGrowthBar({
    super.key,
    required this.progress,
    this.alignment = MainAxisAlignment.end,
  });

  final double progress;
  final MainAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    const segments = StatCardConstants.growthBarSegmentCount;
    const idealWidth = StatCardConstants.growthBarSegmentWidth;
    const height = StatCardConstants.growthBarSegmentHeight;
    const gap = StatCardConstants.growthBarSegmentGap;
    final filled = (progress * segments).round().clamp(0, segments);

    return LayoutBuilder(
      builder: (context, constraints) {
        const gapsTotal = gap * (segments - 1);
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : (idealWidth * segments) + gapsTotal;
        const idealTotal = (idealWidth * segments) + gapsTotal;
        // Ideal 15px segments; shrink evenly if the row is tighter.
        final segmentWidth = idealTotal <= maxWidth
            ? idealWidth
            : ((maxWidth - gapsTotal) / segments).clamp(4.0, idealWidth);

        return Row(
          mainAxisAlignment: alignment,
          mainAxisSize: MainAxisSize.max,
          children: [
            for (var i = 0; i < segments; i++)
              Padding(
                padding: EdgeInsets.only(right: i == segments - 1 ? 0 : gap),
                child: SizedBox(
                  width: segmentWidth,
                  height: height,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: i < filled
                          ? Colors.white.withValues(alpha: 0.55)
                          : Colors.transparent,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.92),
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
