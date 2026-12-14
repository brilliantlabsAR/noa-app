import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Shared widgets under `lib/widgets/` (global, not feature-specific).
abstract final class SharedWidgetTheme {
  // ── Palette ────────────────────────────────────────────────────────────────
  static const Color dropdownText = Color(0xFF292929);
  static const Color dropdownDisabledBackground = Color(0xFFD0D0D0);
  static const Color dropdownError = Color(0xFFFF0044);
  static const Color buttonLabelOnLight = Color(0xFF0D0D0D);
  static const Color agentAccentLight = Color(0xFF4eaef9);

  static TextStyle pageHeaderTitle(BuildContext context) =>
      AppTypography.pageTitle(context);

  static TextStyle pageHeaderSkip(BuildContext context) => AppTypography.body(
    context,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary(context),
  ).copyWith(letterSpacing: 1.2);

  static Color pageHeaderCloseIcon({required bool encounterActive}) =>
      encounterActive ? AppColors.textOnPrimary : dropdownText;

  static Color pageHeaderDevToolsIcon(BuildContext context) =>
      AppColors.primary;

  static TextStyle logoTitle(BuildContext context) =>
      AppTypography.pageTitle(context, fontSize: 24);

  static TextStyle logoSubtitle(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary(context),
  ).copyWith(height: 1.5);

  static TextStyle dropdownItem(
    BuildContext context, {
    bool selected = false,
    double opacity = 1.0,
  }) => AppTypography.body(
    context,
    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
    color: dropdownText.withValues(alpha: opacity),
  );

  static TextStyle dropdownLabel(BuildContext context) => AppTypography.caption(
    context,
    fontSize: 12,
  ).copyWith(color: AppColors.primary.withValues(alpha: 0.75));

  static TextStyle dropdownErrorText(BuildContext context) =>
      AppTypography.caption(
        context,
        fontSize: 10,
      ).copyWith(color: dropdownError);

  static Color dropdownSelectedBackground(BuildContext context) =>
      AppColors.primary.withValues(alpha: 0.12);

  static Color dropdownBorder(BuildContext context) => AppColors.primary;

  static TextStyle userCardName(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.w700);

  static TextStyle userCardMeta(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textSecondary(context));

  static TextStyle userCardLabel(BuildContext context) => userCardMeta(context);

  static TextStyle userCardValue(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.w700);

  static TextStyle collapsibleTitle(BuildContext context) =>
      AppTypography.sectionTitle(
        context,
        fontSize: AppConstants.getSubtitleSize(context),
      ).copyWith(letterSpacing: AppConstants.letterSpacingWide);

  static TextStyle collapsibleSubtitle(BuildContext context) =>
      AppTypography.caption(context, fontSize: 11);

  static TextStyle collapsibleBody(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle registeredDevicesEmpty(BuildContext context) =>
      AppTypography.bodySmall(context, color: AppColors.textSecondary(context));

  static TextStyle registeredDeviceName(
    BuildContext context, {
    bool isCurrent = false,
  }) => AppTypography.body(
    context,
    fontWeight: FontWeight.w500,
    color: isCurrent ? AppColors.iconPink : null,
  );

  static TextStyle registeredDeviceSecondary(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static TextStyle registeredDeviceBadge(BuildContext context) =>
      AppTypography.caption(
        context,
        fontSize: 8,
      ).copyWith(color: AppColors.iconPink, fontWeight: FontWeight.bold);

  static TextStyle registeredDeviceInput(BuildContext context) =>
      AppTypography.bodySmall(context, fontSize: 12);

  static TextStyle registeredDeviceInputHint(BuildContext context) =>
      registeredDeviceSecondary(context);

  static TextStyle registeredDeviceClearAction(BuildContext context) =>
      AppTypography.bodySmall(
        context,
        color: Colors.red.withValues(alpha: 0.7),
      );

  static TextStyle agentManagementSubtitle(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static TextStyle agentManagementErrorTitle(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle agentManagementRetry(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle agentManagementEmpty(BuildContext context) =>
      agentManagementSubtitle(context);

  static TextStyle agentManagementTile(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, fontWeight: FontWeight.bold);

  static Color agentManagementAccent(BuildContext context) => agentAccentLight;

  static TextStyle buttonLabel(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.bold, fontSize: 12);

  static TextStyle toastMessage(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textPrimary(context));

  static TextStyle pixel3dTitle(
    BuildContext context, {
    required double fontSize,
  }) {
    return AppTypography.pageTitle(context, fontSize: fontSize).copyWith(
      color: AppColors.textOnPrimary,
      shadows: [
        Shadow(
          offset: const Offset(0, 2),
          color: AppColors.primary,
          blurRadius: 0,
        ),
        Shadow(
          offset: const Offset(0, 4),
          color: AppColors.primaryDark,
          blurRadius: 0,
        ),
        Shadow(
          offset: Offset.zero,
          color: AppColors.textPrimaryLight,
          blurRadius: 8,
        ),
        Shadow(
          offset: const Offset(2, 2),
          color: AppColors.textSecondaryLight,
          blurRadius: 4,
        ),
        const Shadow(
          offset: Offset(-1, -1),
          color: Colors.black26,
          blurRadius: 2,
        ),
        Shadow(
          offset: Offset.zero,
          color: AppColors.primaryDark.withValues(alpha: 0.3),
          blurRadius: 6,
        ),
      ],
    );
  }

  /// Wrap [ListTile] / [SwitchListTile] so ink renders inside frosted panels
  /// ([CollapsibleContainer], settings cards) without framework warnings.
  static Widget listTileSurface({required Widget child}) {
    return Material(
      type: MaterialType.transparency,
      color: Colors.transparent,
      child: child,
    );
  }
}
