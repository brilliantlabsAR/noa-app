import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// One Ask / Make / Play row on the welcome screen: a pixel title in its
/// accent colour and one plain line under it.
class WelcomePillar extends StatelessWidget {
  const WelcomePillar({
    super.key,
    required this.title,
    required this.body,
    required this.accent,
  });

  final String title;
  final String body;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.sectionTitle(
              context,
              fontSize: 24,
            ).copyWith(color: accent, letterSpacing: 2),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: AppTypography.body(
              context,
              fontSize: 13,
              color: AppColors.textColorLightGray,
            ),
          ),
        ],
      ),
    );
  }
}
