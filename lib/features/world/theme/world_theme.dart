import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// World map, friend profile, and search styling.
abstract final class WorldTheme {
  // ── Palette ────────────────────────────────────────────────────────────────
  static const Color typeaheadSkyBlue = Color(0xFF84BFFF);
  static const Color typeaheadHighlight = Color(0xFF1A4785);
  static const Color acceptGreen = Color(0xFF66BB6A);
  static const Color profileGradientTop = Color(0xFFE8AAEF);
  static const Color profileGradientBottom = Color(0xFFBE90D4);
  static const Color profileMutedLabel = Color(0xFF333355);
  static const Color profileMutedSecondary = Color(0xFF666688);
  static const Color profileButtonPrimary = Color(0xFF84BFFF);
  static const Color profileButtonDisabled = Color(0xFF9FC8FF);
  static const Color profileChallengeQuoteBg = Color(0xFFF0F0FF);
  static const Color profileReject = AppColors.accent;
  static const Color profileAccept = AppColors.success;
  static const Color motionBannerBackground = Color(0xE61A1A28);
  static const Color motionBannerHeart = Color(0xFFFF6B8A);

  // ── Map zoom-mode controls (top-right +/− / pitch / GPS) ───────────────────
  static const Color mapControlBackground = Colors.white;
  static const Color mapControlIcon = Color(0xFF4A7BF7);
  static const Color mapControlDivider = Color(0xFFE4EAF5);

  static Color mapAccent(BuildContext context) => AppColors.primary;

  static Color typeaheadBackground(BuildContext context) =>
      typeaheadSkyBlue.withValues(alpha: 0.92);

  static TextStyle typeaheadEmptyMessage(BuildContext context) =>
      AppTypography.body(
        context,
        fontSize: AppConstants.fontSizeSubtitle,
        color: AppColors.textSecondary(context),
      );

  static TextStyle typeaheadRowIndex(BuildContext context) =>
      AppTypography.body(
        context,
        fontSize: AppConstants.fontSizeSubtitle,
        color: AppColors.textOnPrimary,
      );

  static TextStyle typeaheadRowName(BuildContext context) =>
      typeaheadRowIndex(context);

  static TextStyle typeaheadNameHighlight(BuildContext context) =>
      typeaheadRowName(context)
          .copyWith(color: typeaheadHighlight, fontWeight: FontWeight.bold);

  static TextStyle typeaheadStatusLabel(BuildContext context) =>
      AppTypography.caption(context, fontSize: 9);

  static TextStyle typeaheadAcceptLabel(BuildContext context) =>
      AppTypography.body(context, fontSize: 9, color: AppColors.textOnPrimary);

  static TextStyle searchResultName(BuildContext context) =>
      AppTypography.body(context);

  static TextStyle searchResultMeta(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle clusterSheetTitle(BuildContext context) =>
      AppTypography.sectionTitle(
        context,
        fontSize: 16,
      ).copyWith(color: AppColors.textOnPrimary);

  static TextStyle clusterSheetSubtitle(BuildContext context) =>
      AppTypography.body(context, fontSize: 13, color: Colors.white60);

  static TextStyle clusterSheetRow(BuildContext context) => AppTypography.body(
    context,
    color: AppColors.textOnPrimary,
    fontWeight: FontWeight.w600,
  );

  static TextStyle markerNamePill(BuildContext context) =>
      AppTypography.bodySmall(
        context,
        fontSize: 11,
        color: AppColors.textOnPrimary,
      ).copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.3);

  static TextStyle mapCredit(BuildContext context) => AppTypography.bodySmall(
    context,
    fontSize: 9,
    color: mapControlIcon,
  ).copyWith(fontWeight: FontWeight.w600, height: 1.0, shadows: mapCreditHalo);

  /// Soft white halo behind the map credit, which sits on the map with no
  /// background.
  static const List<Shadow> mapCreditHalo = [
    Shadow(color: Colors.white, blurRadius: 3),
    Shadow(color: Colors.white, blurRadius: 6),
  ];

  static TextStyle avatarBadgeCount(BuildContext context) =>
      AppTypography.bodySmall(
        context,
        fontSize: 9,
        color: AppColors.textOnPrimary,
      ).copyWith(fontWeight: FontWeight.bold, height: 1.0);

  static TextStyle friendNotificationTitle(BuildContext context) =>
      AppTypography.pageTitle(
        context,
        fontSize: 18,
      ).copyWith(color: AppColors.textPrimaryLight);

  static TextStyle friendNotificationBody(BuildContext context) =>
      AppTypography.body(
        context,
        color: AppColors.textPrimaryLight.withValues(alpha: 0.75),
      );

  static TextStyle motionBannerTitle(BuildContext context) =>
      AppTypography.pageTitle(context, fontSize: 20).copyWith(
        color: AppColors.textOnPrimary,
        fontWeight: FontWeight.w700,
        height: 1.15,
      );

  static TextStyle motionBannerMessage(BuildContext context) =>
      AppTypography.body(
        context,
        fontSize: 15,
        color: Colors.white70,
      ).copyWith(height: 1.25);

  static TextStyle friendProfileName(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.pageTitle(
    context,
    fontSize: fontSize,
  ).copyWith(color: Colors.black);

  static TextStyle friendProfileQuote(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    fontWeight: FontWeight.bold,
    color: Colors.black,
  );

  static TextStyle friendProfileLevel(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.statLabel(
    context,
    fontSize: fontSize,
    color: profileMutedLabel,
  );

  static TextStyle friendProfileXp(
    BuildContext context, {
    required double fontSize,
  }) =>
      AppTypography.statLabel(context, fontSize: fontSize, color: Colors.black);

  static TextStyle friendProfileStatLabel(
    BuildContext context, {
    required double fontSize,
  }) => friendProfileLevel(context, fontSize: fontSize);

  static TextStyle friendProfileStatValue(
    BuildContext context, {
    required double fontSize,
  }) =>
      AppTypography.statLabel(context, fontSize: fontSize, color: Colors.black);

  static TextStyle friendProfileLoadingStats(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    color: profileMutedSecondary,
  );

  static TextStyle friendProfileButtonLabel(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    fontWeight: FontWeight.bold,
    color: AppColors.textOnPrimary,
  );

  static TextStyle friendProfileChallengeQuote(
    BuildContext context, {
    required double fontSize,
  }) =>
      AppTypography.body(context, fontSize: fontSize, color: profileMutedLabel);

  static Color avatarPlaceholder(BuildContext context) =>
      AppColors.textSecondary(context);
}
