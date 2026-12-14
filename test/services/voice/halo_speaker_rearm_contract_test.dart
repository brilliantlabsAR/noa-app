import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';

/// Documents the silent-speaker recovery contract.
///
/// Runtime paths that must not leave Halo/phone silent when TTS should play:
/// 1. On-device TTS on Halo: every arm + post-stream sets force rearm; enqueue auto-rearms
///    when [clearHaloSpeakerQueue] marked needs-rearm.
/// 2. Cloud/hybrid RTC: suppressAgentPcmForBargeIn + clearBuffer → next PCM
///    ensureHaloSpeakerPlayback(force) / enqueue auto-rearm.
/// 3. Standby clearBuffer → same enqueue safety net.
/// 4. Phone TTS: stopSpeaking / stream end clears engine ready so next
///    speak rebuilds startStream.
/// 5. Route cues: ensureHaloSpeakerPlayback(forcePlaybackRearm: true).
void main() {
  test('Halo barge energy floors stay below soft-talk shout', () {
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker,
      lessThanOrEqualTo(0.018),
    );
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicPhoneSpeaker,
      lessThan(PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker),
    );
  });

  test('Barge listen grace outlasts pause-resume split', () {
    expect(
      PipelineConfig.bargeListenGraceMs,
      greaterThan(PipelineConfig.pauseResumeSplitMs),
    );
  });
}
