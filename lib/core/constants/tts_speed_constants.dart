/// On-device speech speed (`speed_factor` on infer, pitch preserved).
///
/// The SDKs accept 0.5–3 (iOS) and 0.5–1.5 (Android, out of range throws).
/// The slider stops at 1.3x, the cap set when the voice was NeuTTS: faster
/// playback outran how fast NeuTTS generated and speech came out broken
/// up. Phonon generates about 4x faster than NeuTTS; the cap is unchanged.
abstract final class TtsSpeedConstants {
  TtsSpeedConstants._();

  static const double min = 1.0;
  static const double max = 1.3;
  static const double defaultSpeed = 1.2;

  /// Slider steps of 0.05x.
  static const int divisions = 6;

  static double clamp(double speed) => speed.clamp(min, max).toDouble();

  static String label(double speed) => '${clamp(speed).toStringAsFixed(2)}x';
}
