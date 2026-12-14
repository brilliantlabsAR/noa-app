/// Validated TTS loudness chain params for Halo LC3 downlink (16 kHz mono).
///
/// Ticket-calibrated starting point before LC3 encode (tuned with NeuTTS,
/// the earlier voice).
/// Do not change sample rate — firmware voicing EQ is tuned at 16 kHz.
abstract final class TtsLoudnessParams {
  TtsLoudnessParams._();

  static const int sampleRateHz = 16000;

  /// First-order high-pass cutoff (DC / rumble guard).
  static const double highPassHz = 50.0;

  /// Compressor envelope attack.
  static const double compressorAttackMs = 5.0;

  /// Compressor envelope release.
  static const double compressorReleaseMs = 100.0;

  /// Compressor threshold (dBFS).
  static const double compressorThresholdDb = -28.0;

  /// Compressor ratio (N:1).
  static const double compressorRatio = 4.0;

  /// Fixed makeup after compressor (Neuphonic-calibrated).
  static const double makeupGainDb = 15.0;

  /// Lookahead brick-wall ceiling (dBFS).
  static const double limiterCeilingDb = -2.0;

  /// Limiter lookahead (ms) — short delay so streaming peaks cannot clip.
  static const double limiterLookaheadMs = 5.0;
}
