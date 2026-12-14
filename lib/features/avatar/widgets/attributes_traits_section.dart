import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';

/// Character bio block (`character_bio`).
///
/// An empty API value stays blank (heading only) — no mock copy.
class AttributesTraitsSection extends StatelessWidget {
  const AttributesTraitsSection({super.key, required this.characterBio});

  final String characterBio;

  @override
  Widget build(BuildContext context) {
    final body = characterBio.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppTypography.structuralLabel(
              StatCardConstants.characterBioHeading,
            ),
            textAlign: TextAlign.left,
            style: GrowthHudTheme.summaryHeading(
              context,
              fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.left,
              style: GrowthHudTheme.summaryBody(
                context,
                fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
