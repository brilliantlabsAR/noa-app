import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Canonical typography for the whole app.
///
/// **Bold + Uppercase** — structure (page titles, section titles, stats, placeholders).
/// **Lite** — readability (body, descriptions, menu items, user input).
abstract final class AppTypography {
  // ── Sizes ──────────────────────────────────────────────────────────────────
  static const double pageTitleSize = 20;
  static const double sectionTitleSize = 18;
  static const double bodySize = 14;
  static const double bodySmallSize = 12;
  static const double captionSize = 11;
  static const double placeholderSize = 14;
  static const double statLabelSize = 12;

  // ── Bold + Uppercase (structure) ───────────────────────────────────────────

  static TextStyle pageTitle(
    BuildContext context, {
    double fontSize = pageTitleSize,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelBold,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary(context),
      height: 1.2,
      letterSpacing: 0.5,
    );
  }

  static TextStyle sectionTitle(
    BuildContext context, {
    double fontSize = sectionTitleSize,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelBold,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary(context),
      height: 1.2,
      letterSpacing: 0.5,
    );
  }

  static TextStyle statLabel(
    BuildContext context, {
    double fontSize = statLabelSize,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelBold,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: color ?? AppColors.textPrimary(context),
      height: 1.2,
      letterSpacing: 0.5,
    );
  }

  static TextStyle placeholder(
    BuildContext context, {
    double fontSize = placeholderSize,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelBold,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary(context),
      height: 1.3,
      letterSpacing: 0.3,
    );
  }

  // ── Lite (readability) ─────────────────────────────────────────────────────

  static TextStyle body(
    BuildContext context, {
    double fontSize = bodySize,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelLite,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? AppColors.textPrimary(context),
      height: 1.5,
    );
  }

  static TextStyle bodySmall(
    BuildContext context, {
    double fontSize = bodySmallSize,
    Color? color,
  }) {
    return body(
      context,
      fontSize: fontSize,
      color: color ?? AppColors.textPrimary(context),
    );
  }

  static TextStyle caption(
    BuildContext context, {
    double fontSize = captionSize,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelLite,
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
      color: AppColors.textSecondary(context),
      height: 1.35,
    );
  }

  static TextStyle input(
    BuildContext context, {
    double fontSize = bodySize,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelLite,
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      color: color ?? AppColors.textPrimary(context),
      height: 1.4,
    );
  }

  static TextStyle numberEmphasis(
    BuildContext context, {
    double fontSize = bodySize,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: AppFonts.pixelBold,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: color ?? AppColors.textPrimary(context),
      height: 1.2,
    );
  }

  static TextStyle numberInline(
    BuildContext context, {
    double fontSize = bodySize,
  }) {
    return body(context, fontSize: fontSize);
  }

  /// Applies uppercase for structural labels (titles, stats, placeholders).
  static String structuralLabel(String text) => text.toUpperCase();
}
