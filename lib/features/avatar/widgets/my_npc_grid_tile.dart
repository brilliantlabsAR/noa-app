import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/models/game/player_npc_summary.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// Single My-NPC cell — portrait + name (same cell as the old Victories grid).
class MyNpcGridTile extends StatelessWidget {
  const MyNpcGridTile({super.key, required this.npc, this.onTap});

  final PlayerNpcSummary npc;

  /// Opens the NPC's card; null keeps the tile inert.
  final VoidCallback? onTap;

  /// Soft pale-blue wash behind portrait (matches miniapp active surface tone).
  static const Color portraitSurface = Color(0xFFDCEAF8);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth = constraints.maxWidth;
        final cellHeight = constraints.maxHeight;
        const labelHeight = 28.0;
        const labelGap = 4.0;
        final artworkMax = cellHeight - labelHeight - labelGap;
        final artworkSize = (cellWidth * 0.92)
            .clamp(0.0, artworkMax)
            .clamp(0.0, cellWidth);

        return GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: cellWidth,
            height: cellHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: artworkSize,
                    height: artworkSize,
                    decoration: BoxDecoration(
                      color: portraitSurface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: MyNpcPortrait(npc: npc, size: artworkSize * 0.88),
                  ),
                ),
                const SizedBox(height: labelGap),
                SizedBox(
                  height: labelHeight,
                  width: cellWidth,
                  child: Text(
                    AppTypography.structuralLabel(npc.name),
                    style:
                        GrowthHudTheme.summaryBody(
                          context,
                          fontSize:
                              GrowthHudLayoutConstants.statSummaryFontSize,
                        ).copyWith(
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                        ),
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// An answered shadow whose name is still owed: its picture once drawn
/// (else its shadow shape), named "??". Tap opens the name step. Same cell
/// as [MyNpcGridTile].
class WaitingShadowGridTile extends StatelessWidget {
  const WaitingShadowGridTile({
    super.key,
    required this.assetPath,
    required this.onTap,
    this.imageUrl,
    this.cacheKey,
  });

  static const String name = '??';

  final String assetPath;
  final VoidCallback onTap;

  /// The drawn picture (signed) and its stable key (the NPC id).
  final String? imageUrl;
  final String? cacheKey;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth = constraints.maxWidth;
        const labelHeight = 28.0;
        const labelGap = 4.0;
        final artworkSize = (cellWidth * 0.92)
            .clamp(0.0, constraints.maxHeight - labelHeight - labelGap)
            .clamp(0.0, cellWidth);
        return Semantics(
          button: true,
          label: 'Shadow waiting for its name',
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Column(
              children: [
                Container(
                  width: artworkSize,
                  height: artworkSize,
                  decoration: BoxDecoration(
                    color: MyNpcGridTile.portraitSurface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child:
                      (imageUrl?.isNotEmpty ?? false) &&
                          (cacheKey?.isNotEmpty ?? false)
                      ? NoaAvatar(
                          url: imageUrl,
                          cacheKey: cacheKey,
                          size: artworkSize * 0.88,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.none,
                          assetPath: assetPath,
                        )
                      : Image.asset(
                          assetPath,
                          width: artworkSize * 0.88,
                          height: artworkSize * 0.88,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.none,
                        ),
                ),
                const SizedBox(height: labelGap),
                SizedBox(
                  height: labelHeight,
                  child: Text(
                    name,
                    style:
                        GrowthHudTheme.summaryBody(
                          context,
                          fontSize:
                              GrowthHudLayoutConstants.statSummaryFontSize,
                        ).copyWith(
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The NPC's art, or the embryo placeholder until it is drawn. Shared by
/// the grid tile and the My NPC card.
class MyNpcPortrait extends StatelessWidget {
  const MyNpcPortrait({super.key, required this.npc, required this.size});

  final PlayerNpcSummary npc;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = npc.imageUrl?.trim() ?? '';

    // Not drawn yet (or no art): the embryo placeholder, like PvC NPCs.
    if (npc.isReady && url.isNotEmpty && npc.npcId.isNotEmpty) {
      return NoaAvatar(
        url: url,
        cacheKey: npc.npcId,
        size: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        assetPath: AvatarConstants.pvcNpcDefaultAvatarAsset,
      );
    }

    return Image.asset(
      AvatarConstants.pvcNpcDefaultAvatarAsset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );
  }
}
