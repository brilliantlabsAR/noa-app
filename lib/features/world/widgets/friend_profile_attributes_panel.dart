import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/features/avatar/widgets/attributes_my_npcs_section.dart';
import 'package:noa/features/avatar/widgets/attributes_summary_hero_box.dart';
import 'package:noa/features/avatar/widgets/attributes_traits_section.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/api/friend_stats_detail.dart';
import 'package:noa/models/game/player_npc_summary.dart';

/// A friend's card below the name box: the sections of their own Attributes
/// page — level progress, character bio and the NPCs they made — from the
/// friend stats response. Story is left out: it is written from the friend's
/// private conversations. A section the server left out is hidden.
class FriendProfileAttributesPanel extends StatelessWidget {
  const FriendProfileAttributesPanel({
    super.key,
    required this.profile,
    this.onShowNpcOnMap,
  });

  final FriendProfileData profile;

  /// Tap on an NPC the server sent a location for: fly the map there.
  final ValueChanged<PlayerNpcSummary>? onShowNpcOnMap;

  /// False when the server sent none of the sections (or they are empty).
  static bool hasContent(FriendProfileData profile) =>
      _showProgress(profile) || _showBio(profile) || _showNpcs(profile);

  static bool _showProgress(FriendProfileData profile) =>
      profile.growthPointsToNextLevel != null;

  static bool _showBio(FriendProfileData profile) =>
      (profile.characterBio?.trim() ?? '').isNotEmpty;

  static bool _showNpcs(FriendProfileData profile) =>
      profile.npcs?.isNotEmpty ?? false;

  @override
  Widget build(BuildContext context) {
    final showProgress = _showProgress(profile);
    final showBio = _showBio(profile);
    final showNpcs = _showNpcs(profile);
    final onShowNpcOnMap =
        (profile.npcs ?? const <FriendNpcSummary>[]).any(
          (n) => n.lat != null && n.long != null,
        )
        ? this.onShowNpcOnMap
        : null;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: GrowthHudTheme.shellBackground(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showProgress)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: AttributesSummaryHeroBox(
                level: profile.level ?? 0,
                growthPointsToNextLevel: profile.growthPointsToNextLevel!,
                pointsIntoCurrentLevel: profile.pointsIntoCurrentLevel,
              ),
            ),
          if (showBio) ...[
            if (showProgress) const SizedBox(height: 12),
            AttributesTraitsSection(characterBio: profile.characterBio!),
          ],
          if (showNpcs) ...[
            if (showProgress || showBio) const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppTypography.structuralLabel(
                      StatCardConstants.friendNpcsHeading,
                    ),
                    style: GrowthHudTheme.summaryHeading(
                      context,
                      fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // No card: the owner's NPC card offers Delete. A tile with
                  // a location flies the map to it; one without stays inert.
                  PlayerNpcGrid(
                    npcs: [for (final npc in profile.npcs!) _asTile(npc)],
                    onNpcTap: onShowNpcOnMap == null
                        ? null
                        : (npc) {
                            if (npc.lat != null && npc.long != null) {
                              onShowNpcOnMap(npc);
                            }
                          },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The My NPCs tile draws art only for a ready NPC; a friend's NPC with no
  /// image yet shows the default portrait.
  static PlayerNpcSummary _asTile(FriendNpcSummary npc) {
    return PlayerNpcSummary(
      npcId: npc.id,
      name: npc.name,
      speciesForm: '',
      message: '',
      generationStatus: npc.imageUrl == null ? 'pending' : 'ready',
      imageUrl: npc.imageUrl,
      lat: npc.lat,
      long: npc.long,
    );
  }
}
