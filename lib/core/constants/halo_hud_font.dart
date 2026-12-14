/// Halo on-glass HUD text size (Lua [plain_text_view] cell + firmware Dogica).
///
/// Firmware `frame.display.set_font` only accepts multiples of 8, so glyphs
/// are 8px for 8–15 and 16px at 16. Cell width/height always equals this size.
abstract final class HaloHudFont {
  HaloHudFont._();

  static const int minSize = 8;
  static const int maxSize = 16;
  static const int defaultSize = 8;

  static int clamp(int size) {
    if (size < minSize) {
      return minSize;
    }
    if (size > maxSize) {
      return maxSize;
    }
    return size;
  }

  /// Firmware `set_font` size (must be a multiple of 8).
  static int firmwareSize(int cell) {
    if (clamp(cell) >= maxSize) {
      return 16;
    }
    return 8;
  }
}
