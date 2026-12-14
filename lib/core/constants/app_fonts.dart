import 'package:material_ui/material_ui.dart';

/// Font family name constants.
///
/// The families declared in `pubspec.yaml`:
///   - `family: Dogica`       → dogica.ttf / dogicabold.ttf
///   - `family: DogicaPixel`  → dogicapixel.ttf / dogicapixelbold.ttf
class AppFonts {
  AppFonts._();

  /// Pixel / bitmap variant — the primary UI font family.
  static const String pixel = 'DogicaPixel';

  /// Regular / Lite weight (dogicapixel.ttf) — body, descriptions, input.
  static const String pixelLite = pixel;

  /// Bold weight (dogicapixelbold.ttf) — titles, stats, placeholders.
  static const String pixelBold = pixel;

  /// Smooth / outline variant — legacy; prefer [pixelLite].
  static const String smooth = 'Dogica';

  static const FontWeight liteWeight = FontWeight.w500;
  static const FontWeight boldWeight = FontWeight.w700;
}
