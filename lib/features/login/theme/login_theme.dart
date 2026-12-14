import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Login and pre-auth flow styling.
abstract final class LoginTheme {
  static const Color downloadPageBackground = AppColors.surfaceLight;

  static TextStyle pageTitle(BuildContext context) =>
      AppTypography.pageTitle(context, fontSize: 24);

  static TextStyle pageSubtitle(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textSecondary(context));

  static TextStyle otpDigit(BuildContext context) =>
      AppTypography.numberEmphasis(context, fontSize: 24);

  static TextStyle otpHint(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle authButtonLabel(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textPrimaryLight);

  static TextStyle legalText(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle downloadProgress(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textPrimaryLight);

  static TextStyle downloadCaption(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle modeTogglePrompt(BuildContext context) =>
      pageSubtitle(context);

  static TextStyle modeToggleAction(BuildContext context) =>
      AppTypography.statLabel(
        context,
        fontSize: 12,
        color: AppColors.primary,
      ).copyWith(decoration: TextDecoration.underline);

  static TextStyle linkAccent(BuildContext context) =>
      legalText(context).copyWith(
        color: AppColors.primary,
        decoration: TextDecoration.underline,
        decorationColor: AppColors.primary,
      );

  static TextStyle backLink(BuildContext context) => AppTypography.statLabel(
    context,
    fontSize: 12,
    color: AppColors.textSecondary(context),
  ).copyWith(decoration: TextDecoration.underline);

  static TextStyle errorCaption(BuildContext context) =>
      otpHint(context).copyWith(color: Colors.red);

  static TextStyle downloadTitle(
    BuildContext context, {
    required Color color,
  }) => AppTypography.pageTitle(context, fontSize: 20).copyWith(color: color);
}
