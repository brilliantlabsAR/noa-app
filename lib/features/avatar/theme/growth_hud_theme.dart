import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Growth HUD stat card styling.
abstract final class GrowthHudTheme {
  static const Color cardBlue = AppColors.primary;
  static const Color cardTextOnBlue = AppColors.textOnPrimary;

  /// Outer stat card — matches home bubble / MiniApp card fill.
  static Color shellBackground(BuildContext context) =>
      AppColors.overlayBubbleSurface(context);

  static Color shellTextPrimary(BuildContext context) =>
      AppColors.textPrimary(context);

  static TextStyle pageTitle(BuildContext context) =>
      AppTypography.pageTitle(context);

  static TextStyle statLabel(BuildContext context, {Color? color}) =>
      AppTypography.statLabel(context, color: color ?? cardTextOnBlue);

  static TextStyle levelHeader(BuildContext context) => statLabel(context);

  static TextStyle playerNameLarge(
    BuildContext context, {
    required double fontSize,
  }) =>
      pageTitle(context)
          .copyWith(fontSize: fontSize, color: cardBlue, height: 1.2);

  static TextStyle summaryHeading(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.sectionTitle(
    context,
    fontSize: fontSize,
  ).copyWith(color: cardBlue, height: 1.2);

  static TextStyle summaryBody(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    color: shellTextPrimary(context),
  ).copyWith(height: 1.7);

  static TextStyle headerTitle(
    BuildContext context, {
    required double fontSize,
  }) => pageTitle(context).copyWith(
    fontSize: fontSize,
    color: cardBlue,
    height: 1.05,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.5,
  );
}
