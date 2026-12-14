import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Canonical, theme-aware typography for the whole app.
///
/// Prefer these helpers over bare [TextStyle] without a [color].
abstract final class AppTextStyles {
  static Color primaryColor(BuildContext context) =>
      AppColors.textPrimary(context);

  static Color secondaryColor(BuildContext context) =>
      AppColors.textSecondary(context);

  static Color hintColor(BuildContext context) =>
      AppColors.textSecondary(context);

  static TextStyle primary(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = AppFonts.liteWeight,
  }) {
    return AppTypography.body(
      context,
      fontSize: fontSize,
      fontWeight: fontWeight,
    );
  }

  static TextStyle emphasis(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = AppFonts.boldWeight,
  }) {
    return AppTypography.body(
      context,
      fontSize: fontSize,
      fontWeight: fontWeight,
    );
  }

  static TextStyle title(
    BuildContext context, {
    double fontSize = 18,
    FontWeight fontWeight = AppFonts.boldWeight,
  }) {
    return AppTypography.sectionTitle(context, fontSize: fontSize);
  }

  static TextStyle sectionTitle(BuildContext context) {
    return AppTypography.sectionTitle(context);
  }

  static TextStyle secondary(
    BuildContext context, {
    double fontSize = 12,
    FontWeight fontWeight = AppFonts.liteWeight,
  }) {
    return AppTypography.caption(context, fontSize: fontSize);
  }

  static TextStyle caption(
    BuildContext context, {
    double fontSize = 11,
    FontWeight fontWeight = AppFonts.liteWeight,
  }) {
    return AppTypography.caption(context, fontSize: fontSize);
  }

  static TextStyle input(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
  }) {
    return AppTypography.input(context, fontSize: fontSize);
  }

  static TextStyle hint(
    BuildContext context, {
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w400,
  }) {
    return AppTypography.placeholder(context, fontSize: fontSize);
  }

  static TextStyle body(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium ??
        AppTypography.body(context, fontSize: 12);
  }
}

extension AppTextStylesContext on BuildContext {
  TextStyle get textPrimary => AppTextStyles.primary(this);
  TextStyle get textEmphasis => AppTextStyles.emphasis(this);
  TextStyle get textTitle => AppTextStyles.title(this);
  TextStyle get textSecondary => AppTextStyles.secondary(this);
  TextStyle get textHint => AppTextStyles.hint(this);
}
