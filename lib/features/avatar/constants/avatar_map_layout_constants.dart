/// Layout for the persistent self avatar over the shared map.
///
/// Design (Local pitched home+map / Global flat):
/// - Map (Local + Global): self is a native foot-anchored SymbolLayer pin.
/// - PersistentAvatarLayer stays for hatching / MiniApp / chrome fallback.
abstract final class AvatarMapLayoutConstants {
  AvatarMapLayoutConstants._();

  /// Hero avatar size on Home (design turtle size).
  static const double homeAvatarSize = 240.0;

  /// Feet offset below the map centre, so the sprite's vertical centre lands
  /// exactly on 50%: the feet are half a sprite below it.
  ///
  /// This used to be a fraction of the layer height (0.14), tuned against an
  /// ~850px phone back when a notification bar took the top of the frame. On
  /// anything taller the fraction grew past 120px and pushed the avatar — and
  /// the map framed around it — below centre. Pixels centre it on every
  /// device. Must stay half of `MapMotionConstants.localCameraTopPaddingPx`
  /// so the native self pin and the Flutter hero share a pixel row.
  static const double homeFeetBelowCenter = homeAvatarSize / 2;

  /// Size/position transition when Home chrome flips on tab settle.
  static const Duration layoutAnimation = Duration(milliseconds: 260);

  /// Attributes tap target inset inside the hero avatar box (body only).
  static const double attributesHitWidthFraction = 0.70;
  static const double attributesHitHeightFraction = 0.85;
}
