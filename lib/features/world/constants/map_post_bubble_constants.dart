/// Post speech bubbles on the map (Posts & Chat).
abstract final class MapPostBubbleConstants {
  MapPostBubbleConstants._();

  /// Wait for the camera to rest before asking for the posts in view.
  static const Duration areaDebounce = Duration(milliseconds: 450);

  /// Most bubbles drawn at once (by priority): enough to feel alive, few
  /// enough to keep image memory small (~160 KB each once decoded).
  static const int maxBubbles = 30;

  /// Author faces are decoded at this width (px) before drawing.
  static const int faceDecodePx = 128;

  /// Gap above the avatar's head (logical px), Global and Local.
  static const double liftGapGlobal = 2;
  static const double liftGapLocal = 4;
}
