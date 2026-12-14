import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Settings overlay typography, spacing, and colors.
abstract final class SettingsTheme {
  static const double sectionSpacing = 16;
  static const double blockSpacing = 12;
  static const double pickerSpacing = 8;
  static const double insetHorizontal = 4;

  static Color muted(BuildContext context) => AppColors.textSecondary(context);

  static Color primaryText(BuildContext context) =>
      AppColors.textPrimary(context);

  static Color accent(BuildContext context) => AppColors.primary;

  /// Settings collapsible section block fill — frosted black/white @ 87.5%.
  static Color sectionBlockBackground(BuildContext context) =>
      AppColors.islandSurface(context);

  static TextStyle pageTitle(BuildContext context) =>
      AppTypography.pageTitle(context, fontSize: 20);

  static TextStyle sectionTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 12);

  static TextStyle subsectionTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 11);

  static TextStyle pickerHeading(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static TextStyle pickerValue(BuildContext context) =>
      AppTypography.body(context, fontSize: 13, fontWeight: FontWeight.w700);

  static TextStyle optionLabel(BuildContext context, {bool selected = false}) =>
      AppTypography.body(
        context,
        fontSize: 12,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      );

  static TextStyle caption(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static TextStyle linkTitle(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, fontWeight: FontWeight.w700);

  static TextStyle destructiveAction(BuildContext context) =>
      AppTypography.body(
        context,
        fontWeight: FontWeight.w700,
        color: AppColors.accent,
      );

  static TextStyle dialogTitle(BuildContext context) =>
      AppTypography.sectionTitle(context);

  static TextStyle dialogBody(BuildContext context) =>
      AppTypography.body(context);

  static TextStyle dialogCancel(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textPrimary(context));

  static TextStyle dialogAction(BuildContext context, {Color? color}) =>
      AppTypography.caption(
        context,
        fontSize: 10,
      ).copyWith(color: color ?? Colors.white);

  static TextStyle captionSmall(BuildContext context) =>
      AppTypography.caption(context, fontSize: 11);

  /// Matches Voice & conversation bodyMedium-scale type (avoids clipped 17px rows).
  static TextStyle listTileTitle(BuildContext context, {Color? color}) =>
      AppTypography.body(
        context,
        fontSize: AppTypography.bodySize,
        fontWeight: FontWeight.w500,
        color: color ?? primaryText(context),
      ).copyWith(height: 1.35, letterSpacing: 0);

  static TextStyle listTileSubtitle(BuildContext context) =>
      AppTypography.bodySmall(
        context,
        fontSize: AppTypography.bodySmallSize,
        color: muted(context),
      ).copyWith(height: 1.35);

  static TextStyle warningBody(BuildContext context) =>
      AppTypography.body(context, fontSize: 12).copyWith(height: 1.35);

  static TextStyle statusLine(BuildContext context, {Color? color}) =>
      AppTypography.body(context, fontSize: 12, color: color);

  static TextStyle versionBadge(BuildContext context, {Color? color}) =>
      AppTypography.caption(
        context,
        fontSize: 10,
      ).copyWith(color: color, letterSpacing: 1.0);

  static TextStyle apiKeyMeta(BuildContext context, {Color? color}) =>
      AppTypography.caption(context, fontSize: 8).copyWith(color: color);

  static TextStyle audioOptionLabel(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(
    context,
    fontSize: 11,
  ).copyWith(color: color, fontWeight: FontWeight.w500);

  static Color apiKeyBorder(BuildContext context) => AppColors.primary;

  static Widget sectionDivider(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: blockSpacing),
      child: Divider(
        height: 1,
        color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
      ),
    );
  }
}
