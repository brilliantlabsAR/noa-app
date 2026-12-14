import 'package:noa/features/ai_models/models/pipeline_config.dart';

/// Speech from a barge try that SID rejected while TTS kept playing, joined
/// onto the next try's capture so STT still gets the owner's first words.
///
/// Positions are absolute mic sample counts, so the join never repeats or
/// skips audio: a gap between the two tries is filled from the recent ring,
/// and an overlap with the new capture's prefill is cut from the carry.
class BargeRejectedCarry {
  const BargeRejectedCarry._();

  /// Carry to put in front of a capture that starts at [captureStartPos].
  ///
  /// [recentAudio] ends at the current mic position and its last
  /// [prefillSamples] are the new capture's prefill. Empty when the carry is
  /// too old / too far back, or when the gap has already left the ring.
  static List<double> join({
    required List<double> carry,
    required int carryEndPos,
    required int captureStartPos,
    required int ageMs,
    required List<double> recentAudio,
    required int prefillSamples,
    int maxGapSamples = PipelineConfig.bargeCarryMaxGapSamples,
    int maxAgeMs = PipelineConfig.bargeCarryMaxAgeMs,
  }) {
    if (carry.isEmpty) {
      return const [];
    }
    final gap = captureStartPos - carryEndPos;
    if (ageMs > maxAgeMs || gap > maxGapSamples) {
      return const [];
    }
    if (gap <= 0) {
      // The new prefill already holds the tail of the carry.
      final keep = (carry.length + gap).clamp(0, carry.length);
      return carry.sublist(0, keep);
    }
    final gapEnd = recentAudio.length - prefillSamples;
    final gapStart = gapEnd - gap;
    if (gapStart < 0 || gapEnd > recentAudio.length) {
      return const [];
    }
    return [...carry, ...recentAudio.sublist(gapStart, gapEnd)];
  }
}
