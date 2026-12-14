/// Halo display policy while the phone is backgrounded.
///
/// Multi-packet ISB rasters are foreground-only. HUD chrome (0x71) is
/// displayLight and is allowed in foreground and background.
abstract final class DisplayBackgroundGate {
  DisplayBackgroundGate._();

  /// True when multi-packet image sprite pipelines (ISB) are allowed.
  static bool allowsHeavyRaster({required bool isForeground}) {
    return isForeground;
  }
}
