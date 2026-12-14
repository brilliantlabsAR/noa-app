import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Programs library, store, modals, and editor chrome styling.
abstract final class ProgramTheme {
  // ── Semantic status colors ─────────────────────────────────────────────────
  static const Color success = Color(0xFF4CAF50);
  static const Color warning = Color(0xFFFF9800);
  static const Color error = Color(0xFFFF5252);
  static const Color errorIcon = Color(0xFFEF5350);
  static const Color forkAccent = Color(0xFFE91E63);
  static const Color runningGreen = success;

  // ── Editor accent variants ─────────────────────────────────────────────────
  static const Color editorAccentLight = Color(0xFF1565C0);

  // ── FAB action colors (retro pixel palette) ──────────────────────────────────
  static const Color fabPlay = Color(0xFF4eaef9);
  static const Color fabStop = Color(0xFFfe9696);
  static const Color fabExpanded = Color(0xFF96fe96);
  static const Color fabAddNode = Color(0xFF96fe96);
  static const Color fabSave = Color(0xFFffaa00);

  // ── Slate field surfaces (save/play media nodes) ───────────────────────────
  static const Color slateFieldBgLight = Color(0xFFF1F5F9);
  static const Color slateFieldBorderLight = Color(0xFFCBD5E1);
  static const Color headersEditorBgLight = Color(0xFFF6F8FF);

  // ── Sheet / modal surfaces ─────────────────────────────────────────────────
  static const Color sheetBackgroundLight = Color(0xFFFFFFFF);
  static const Color sheetTileSurfaceLight = Color(0xFFE8EDF5);
  static const Color cardSurfaceLight = Color(0xFFFFFFFF);
  static const Color editorPanelBorderLight = Color(0xFFEEEEEE);
  static const Color editorSearchFillLight = Color(0xFFF0F0F5);
  static const Color labelMutedLight = Color(0xFF7070A0);
  static const Color bannerOverlayLight = Color(0xFF1A1A2E);

  static Color sheetBackground(BuildContext context) => sheetBackgroundLight;

  static Color modalScrim(BuildContext context) =>
      Colors.black.withValues(alpha: 0.6);

  /// Bottom sheets share one look — see [OverlaySheetChrome]: the palette's
  /// pale blue, not a white card, so Settings, NPC creation and this one read
  /// as the same surface.
  static Color modalBackground(BuildContext context) =>
      AppColors.retroGreenLight;

  static Color cardSurface(BuildContext context) => cardSurfaceLight;

  static Color insetSurface(BuildContext context) => sheetTileSurfaceLight;

  static Color border(BuildContext context) =>
      Colors.black.withValues(alpha: 0.08);

  static Color divider(BuildContext context) =>
      Colors.black.withValues(alpha: 0.06);

  static Color editorPanelBorder(BuildContext context) =>
      editorPanelBorderLight;

  static Color editorSearchFill(BuildContext context) => editorSearchFillLight;

  static Color editorSheetBg(BuildContext context) => Colors.white;

  static Color dialogBackground(BuildContext context) => cardSurface(context);

  static Color bannerOverlay(BuildContext context) => bannerOverlayLight;

  // ── Text ───────────────────────────────────────────────────────────────────
  static Color textPrimary(BuildContext context) =>
      AppColors.textPrimary(context);

  static Color textSecondary(BuildContext context) =>
      AppColors.textSecondary(context);

  static Color labelMuted(BuildContext context) => labelMutedLight;

  static Color editorAccent(BuildContext context) => editorAccentLight;

  static TextStyle sheetTitle(BuildContext context) =>
      AppTypography.pageTitle(context);

  static TextStyle sheetSubtitle(BuildContext context) =>
      AppTypography.body(context, color: textSecondary(context));

  static TextStyle metaLabel(BuildContext context) =>
      AppTypography.caption(context).copyWith(color: labelMuted(context));

  static TextStyle metaValue(BuildContext context) =>
      AppTypography.body(context, fontSize: 14);

  static TextStyle tagLabel(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle chipLabel(BuildContext context, {bool selected = false}) =>
      AppTypography.body(
        context,
        fontSize: 14,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      );

  static TextStyle editorAutoSave(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle bannerMono(
    BuildContext context, {
    required Color color,
    double fontSize = 9,
    FontWeight? fontWeight,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: 'Courier',
    fontSize: fontSize,
    color: color,
    fontWeight: fontWeight,
  );

  static TextStyle reviewChipLabel(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        fontFamily: 'Courier',
        fontSize: 9,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      );

  static TextStyle reviewBannerLabel(BuildContext context) =>
      AppTypography.body(context, fontSize: 11, fontWeight: FontWeight.bold);

  static TextStyle dialogBody(BuildContext context) =>
      AppTypography.body(context, fontSize: 13).copyWith(height: 1.4);

  static TextStyle fabActionLabel(BuildContext context) => AppTypography.body(
    context,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: Colors.black,
  );

  static TextStyle panelCategoryHeader(
    BuildContext context, {
    required Color color,
  }) => AppTypography.statLabel(
    context,
    fontSize: 10,
    color: color,
  ).copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8);

  static TextStyle snackbarTitle(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.bold);

  static TextStyle snackbarBullet(BuildContext context) =>
      AppTypography.body(context, fontSize: 16);

  static Color accentFallback(int? programColor) {
    if (programColor != null && programColor != 0) {
      return Color(programColor);
    }
    return AppColors.primary;
  }

  static Color editorFieldBorder(BuildContext context) => AppColors.primary;

  static Color editorFieldBackground(BuildContext context) =>
      AppColors.surfaceCardLight;
}
