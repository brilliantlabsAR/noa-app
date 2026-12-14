import 'dart:math' as math;

/// Loudness trace for a barge-in onset: did the owner's first words reach the
/// phone before the interrupt capture started (app look-back too short), or
/// was the mic already near silent there (firmware AEC muting the onset)?
class BargeOnsetTrace {
  const BargeOnsetTrace._();

  /// RMS per [blockSamples] (100 ms at 16 kHz) as whole dBFS, oldest first.
  /// Digital silence reads -99.
  static List<int> rmsDbBlocks(
    List<double> samples, {
    int blockSamples = 1600,
  }) {
    final out = <int>[];
    for (var i = 0; i + blockSamples <= samples.length; i += blockSamples) {
      var sum = 0.0;
      for (var j = i; j < i + blockSamples; j++) {
        sum += samples[j] * samples[j];
      }
      final rms = math.sqrt(sum / blockSamples);
      out.add(rms <= 1e-5 ? -99 : (20 * math.log(rms) / math.ln10).round());
    }
    return out;
  }
}
