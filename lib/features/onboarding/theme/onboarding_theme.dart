import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Onboarding coach marks and tutorial choice styling.
abstract final class OnboardingTheme {
  static const Color choicePrimary = Color(0xFF4A90D9);

  /// Readable on map tiles / spotlight holes (white + dark shadow).
  static const List<Shadow> coachMarkTextShadow = [
    Shadow(color: Color(0xE6000000), blurRadius: 8, offset: Offset(0, 1)),
    Shadow(color: Color(0x99000000), blurRadius: 2, offset: Offset(0, 0)),
  ];

  static TextStyle coachMarkSkip(BuildContext context) => AppTypography.body(
    context,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textOnPrimary,
  ).copyWith(letterSpacing: 1.2, shadows: coachMarkTextShadow);

  static TextStyle coachMarkTitle(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.pageTitle(
    context,
    fontSize: fontSize,
  ).copyWith(color: AppColors.textPrimaryLight, letterSpacing: 1.05);

  static TextStyle coachMarkDescription(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    color: AppColors.textPrimaryLight.withValues(alpha: 0.8),
  ).copyWith(height: 1.32, letterSpacing: 0.55);

  static TextStyle tutorialChoiceLabel(
    BuildContext context, {
    required bool isPrimary,
  }) => AppTypography.body(
    context,
    fontSize: 10,
    color: isPrimary ? AppColors.textOnPrimary : choicePrimary,
  );
}
