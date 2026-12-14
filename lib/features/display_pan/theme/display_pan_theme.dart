import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Display pan / Frame preview widget styling.
abstract final class DisplayPanTheme {
  static TextStyle sectionLabel(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 12);

  static TextStyle valueLabel(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle axisLabel(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static Color accent(BuildContext context) => AppColors.primary;

  static Color trackColor(BuildContext context) =>
      AppColors.primary.withValues(alpha: 0.35);
}
