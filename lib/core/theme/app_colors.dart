import 'package:material_ui/material_ui.dart';

/// Canonical color palette and theme-paired semantic tokens.
abstract final class AppColors {
  // ── Brand ──────────────────────────────────────────────────────────────────
  static const Color primary = Color(0xFF63A6E8);
  static const Color primaryDark = Color(0xFF63A6E8);
  static const Color primaryLight = Color(0xFF63A6E8);

  // ── Semantic text (light mode) ───────────────────────────────────────────
  static const Color textPrimaryLight = Color(0xFF333333);
  static const Color textSecondaryLight = Color(0xFF8A8A8E);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnLightIsland = Color(0xFF333333);

  // ── Semantic text (dark mode) ──────────────────────────────────────────────
  static const Color textPrimaryDark = Color(0xFFFFFFFF);
  static const double textSecondaryDarkOpacity = 0.65;

  // ── Surfaces ───────────────────────────────────────────────────────────────
  static const Color surfaceLight = Color(0xFFF5F3F0);
  static const Color surfaceCardLight = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF000000);
  static const Color surfaceCardDark = Color(0xFF1A1A2E);

  // ── Accents & legacy aliases ───────────────────────────────────────────────
  static const Color accent = Color(0xFFFF6B6B);
  static const Color tertiary = Color(0xFFFFD93D);
  static const Color success = Color(0xFF4ECDC4);
  static const Color iconPink = Color(0xFFEA80FC);

  /// Idle "Talk To Noa" mic glyph (design asset PinkMicIcon).
  static const Color micPink = Color(0xFFFD4378);

  /// Talk tile when the mic could not start.
  static const Color micError = Color(0xFFE53935);

  /// Home dock candy tiles: soft colours so the map stays the hero.
  static const Color candyYellow = Color(0xFFFFCE54);
  static const Color candyPink = Color(0xFFFF8FB1);
  static const Color candyBlue = Color(0xFF82C8FF);
  static const Color candyGreen = Color(0xFFA0DC8C);
  static const Color candyPurple = Color(0xFFC3A6FF);
  static const Color iconGrey = Color(0xFF8A8A8E);

  static const Color retroGreen = Color(0xFF4ECDC4);
  static const Color retroGreenDark = Color(0xFF16213E);
  static const Color retroGreenLight = Color(0xFFE8F4F8);

  // Legacy compatibility — prefer semantic tokens above.
  static const Color textColorBlack = textPrimaryLight;
  static const Color textColorWhite = textOnPrimary;
  static const Color textColorGrey = textSecondaryLight;
  static const Color textColorLightGray = Color(0xFFE5E5EA);
  static const Color textColorPinkGrey = Color(0xFFD1C4E9);
  static const Color textColorLightGrey = textPrimaryDark;

  static const Color iconColorBlack = textPrimaryLight;
  static const Color iconColorGrey = iconGrey;
  static const Color iconColorIvory = Color(0xffF3F1F0);
  static const Color iconColorNoisePink = iconPink;

  static const Color colorNoiseBG = surfaceLight;
  static const Color colorSurface = surfaceCardLight;
  static const Color colorNoiseBGDark = surfaceCardDark;
  static const Color colorSurfaceDark = Color(0xFF16213E);

  static const Color primaryColor = primary;
  static const Color primaryColorDark = primaryDark;
  static const Color primaryColorLight = primaryLight;

  static const Color buttonBackground = primary;
  static const Color buttonText = textOnPrimary;
  static const Color buttonOutline = textOnPrimary;

  static const Color inputBackground = surfaceCardLight;
  static const Color inputBorder = primary;
  static const Color inputBorderFocused = primary;
  static const Color accentColor = accent;
  static const Color tertiaryColor = tertiary;
  static const Color successColor = success;

  static const Color colorNoiseBGBlue = Color(0xFF0000FF);
  static const Color colorSurfaceBlue = Color(0xFF0000FF);
  static const Color colorNoiseNavBG = Color(0xFF0000FF);
  static const Color sectionTitleColor = Color(0xFFEAF3FF);

  // ── Chat bubble tokens ─────────────────────────────────────────────────────
  static const Color userBubbleBg = primary;
  static const Color userBubbleText = textOnPrimary;
  static const Color aiBubbleBgLight = surfaceCardLight;
  static const Color aiBubbleTextLight = textPrimaryLight;
  static const Color aiBubbleBgDark = surfaceCardDark;
  static const Color aiBubbleTextDark = textPrimaryDark;
  static const Color aiBubbleBorder = primary;

  /// Settings overlay sections and inputs.
  /// Dark: frosted black @ 87.5%. Light: frosted white @ 87.5%.
  static const double islandSurfaceOpacity = 0.875;

  /// Home / encounter / notification bubbles — matches MiniApp [ProgramCard].
  static const double miniAppCardOpacityDark = 0.6;
  static const double miniAppCardOpacityLight = 0.9;

  static Color islandSurface(BuildContext context) {
    return Colors.white.withValues(alpha: islandSurfaceOpacity);
  }

  /// MiniApp card fill for overlay speech bubbles (not settings panels).
  static Color overlayBubbleSurface(BuildContext context) {
    return Colors.white.withValues(alpha: miniAppCardOpacityLight);
  }

  /// Pixel border on home / encounter speech bubbles.
  static const Color overlayBubbleBorder = Colors.black;

  /// The app's own dark surface: the background behind the map, and the panel
  /// every bottom sheet sits on (Settings, NPC creation). Flat theme grey read
  /// as a different product next to the rest of the UI.
  static const Color appSurfaceDark = Color(0xFF0B2240);

  /// Text on [islandSurface] or [overlayBubbleSurface].
  static Color islandTextPrimary(BuildContext context) => textPrimary(context);

  static Color islandTextSecondary(BuildContext context) =>
      textSecondary(context);

  /// Legacy frosted aliases — prefer [islandSurface].
  static Color frostedWhiteBubbleBg(BuildContext context) =>
      Colors.white.withValues(alpha: islandSurfaceOpacity);
  static Color frostedDarkBubbleBg(BuildContext context) =>
      Colors.black.withValues(alpha: islandSurfaceOpacity);
  static const Color frostedWhiteBubbleText = textPrimaryLight;

  // ── Theme-paired accessors ─────────────────────────────────────────────────

  static Color textPrimary(BuildContext context) => textPrimaryLight;

  static Color textSecondary(BuildContext context) => textSecondaryLight;

  static Color surface(BuildContext context) => surfaceLight;

  static Color surfaceCard(BuildContext context) => surfaceCardLight;

  /// Input fields use the settings island surface in light mode.
  static Color inputSurface(BuildContext context) => islandSurface(context);

  static Color inputText(BuildContext context) => islandTextPrimary(context);

  static Color inputHint(BuildContext context) => islandTextSecondary(context);

  static Color iconPrimary(BuildContext context) => iconColorBlack;
}
