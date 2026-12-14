/// Enrolled-user match thresholds for memory-note speaker split (Nemotron).
abstract final class SpeakerSegmentationConstants {
  SpeakerSegmentationConstants._();

  /// Phone / glassless enrolled-user match.
  static const double userMatchThresholdPhone = 0.30;

  /// Halo BLE LC3 enroll/verify often lands ~0.25–0.45 vs phone 0.5+.
  /// Align with wake verify (`SpeakerIdConstants.verifyThresholdHaloBle`).
  static const double userMatchThresholdHaloBle = 0.25;

  static double userMatchThresholdForSession({required bool glasslessPhone}) {
    return glasslessPhone ? userMatchThresholdPhone : userMatchThresholdHaloBle;
  }
}
