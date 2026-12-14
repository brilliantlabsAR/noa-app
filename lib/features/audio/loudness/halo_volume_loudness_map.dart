import 'package:noa/features/audio/loudness/tts_loudness_params.dart';

/// Maps Settings Halo Volume UI (0–100% → 0.0–1.0) to firmware volume.
///
/// | UI     | Firmware volume |
/// |--------|-----------------|
/// | 0–100% | 0–60% (linear)  |
///
/// Dev Tools Boost (100–150%) only changes app PCM makeup (+15 → +24 dB);
/// firmware volume stays on the Settings value.
abstract final class HaloVolumeLoudnessMap {
  HaloVolumeLoudnessMap._();

  /// Max UI slider (100%).
  static const double uiMax = 1.0;

  /// Firmware volume at 100% on the UI slider.
  static const double firmwareMax01 = 0.6;

  /// Makeup at 100% Boost (Neuphonic-calibrated default).
  static const double makeupAtUnityDb = TtsLoudnessParams.makeupGainDb;

  /// Makeup at 150% Boost (also the Dev Tools override max).
  static const double makeupAtBoostMaxDb = 24.0;

  /// Dev Tools Boost slider max (150%).
  static const double boostUiMax = 1.5;

  /// Extra Boost span above 100% that maps to makeup.
  static const double boostUiSpan = boostUiMax - 1.0;

  /// Makeup span over Boost (+9 dB).
  static const double boostMakeupSpanDb = makeupAtBoostMaxDb - makeupAtUnityDb;

  static double clampUiVolume(double uiVolume01) {
    return uiVolume01.clamp(0.0, uiMax);
  }

  /// Firmware speaker volume 0.0–0.6.
  static double firmwareVolume01(double uiVolume01) {
    return clampUiVolume(uiVolume01) * firmwareMax01;
  }

  /// Firmware percent 0–60.
  static int firmwareVolumePercent(double uiVolume01) {
    return (firmwareVolume01(uiVolume01) * 100).round().clamp(
      0,
      (firmwareMax01 * 100).round(),
    );
  }

  /// User-facing label (UI percent, not firmware percent).
  static String volumeLabel(double uiVolume01) {
    final pct = (clampUiVolume(uiVolume01) * 100).round();
    return '$pct%';
  }

  /// Dev Tools Boost 100–150% → makeup +15 → +24 dB.
  static double boostMakeupGainDb(double boostUi) {
    final t = ((boostUi - 1.0) / boostUiSpan).clamp(0.0, 1.0);
    return makeupAtUnityDb + boostMakeupSpanDb * t;
  }

  /// Inverse of [boostMakeupGainDb]. Makeup ≤ +15 dB → 100%.
  static double boostUiFromMakeupDb(double makeupDb) {
    final db = makeupDb.clamp(0.0, makeupAtBoostMaxDb);
    if (db <= makeupAtUnityDb + 0.05) {
      return 1.0;
    }
    final t = ((db - makeupAtUnityDb) / boostMakeupSpanDb).clamp(0.0, 1.0);
    return 1.0 + boostUiSpan * t;
  }

  /// True when makeup is above the +15 dB default (Boost zone).
  static bool isBoost(double makeupDb) {
    return makeupDb > makeupAtUnityDb + 0.05;
  }
}
