/// Tail of local PCM to inject after hybrid cue-mute so Soniox hears the
/// first words without dumping the full clip (LiveKit packet buffer overflow).
abstract final class HybridUplinkCatchup {
  HybridUplinkCatchup._();

  /// Last [maxSamples] of [samples] (16 kHz). Empty when there is nothing
  /// to inject.
  static List<double> tail(List<double> samples, int maxSamples) {
    if (samples.isEmpty || maxSamples < 1) {
      return const <double>[];
    }
    if (samples.length <= maxSamples) {
      return List<double>.of(samples);
    }
    return samples.sublist(samples.length - maxSamples);
  }
}
