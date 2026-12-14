import 'package:noa/features/ai_models/models/pipeline_config.dart';

/// Hybrid barge-in uplink seed: full WW→confirm window (not post-stop tail).
class HybridBargeUplinkSeed {
  /// Result of [select] with a debug label for logs.
  static ({List<double> samples, String source}) selectWithSource({
    required List<double> interruptionBuffer,
    required int? wwSpeechOffset,
    required int? postStopOffset,
    required List<double> recentAudio,
    int recentPrefillSamples = PipelineConfig.interruptionPreFillSamples,
  }) {
    // Hybrid uplink ignores postStopOffset; fullOnDevice Whisper still uses it.
    if (interruptionBuffer.isNotEmpty) {
      final offset = (wwSpeechOffset ?? 0).clamp(0, interruptionBuffer.length);
      final fromWw = interruptionBuffer.sublist(offset);
      if (fromWw.isNotEmpty) {
        return (samples: List<double>.from(fromWw), source: 'interrupt_ww');
      }
    }

    if (recentAudio.isNotEmpty) {
      final window = recentAudio.length > recentPrefillSamples
          ? recentAudio.sublist(recentAudio.length - recentPrefillSamples)
          : recentAudio;
      return (samples: List<double>.from(window), source: 'recent');
    }

    return (samples: const <double>[], source: 'empty');
  }

  static List<double> select({
    required List<double> interruptionBuffer,
    required int? wwSpeechOffset,
    required int? postStopOffset,
    required List<double> recentAudio,
  }) {
    return selectWithSource(
      interruptionBuffer: interruptionBuffer,
      wwSpeechOffset: wwSpeechOffset,
      postStopOffset: postStopOffset,
      recentAudio: recentAudio,
    ).samples;
  }
}
