import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';

void main() {
  test('Halo stop-then-verify confirm is ~180ms (5–6 VAD frames)', () {
    final frames =
        (PipelineConfig.haloStopThenVerifyConfirmMs / PipelineConfig.vadFrameMs)
            .ceil()
            .clamp(1, 1000);
    expect(PipelineConfig.haloStopThenVerifyConfirmMs, 180);
    expect(frames, 6);
    expect(frames * PipelineConfig.vadFrameMs, lessThanOrEqualTo(200));
  });

  test('Halo post-stop SID gather is ~350ms after settle', () {
    expect(PipelineConfig.haloPostStopSidSettleMs, 80);
    expect(PipelineConfig.haloPostStopSidGatherMs, 350);
  });

  test('Halo barge SID threshold allows mid-TTS quiet owner', () {
    expect(SpeakerIdConstants.verifyInterruptionThresholdHaloBle, 0.18);
    expect(SpeakerIdConstants.bargeAcceptMinRms, 0.022);
    expect(SpeakerIdConstants.bargePostStopSidMinRms, 0.010);
    expect(
      SpeakerIdConstants.bargePostStopSidMinRms,
      lessThan(SpeakerIdConstants.bargeAcceptMinRms),
    );
  });

  group('Halo mid-TTS echo-level SID floor', () {
    test('field echo clips (rms 0.011–0.025, SID ≤0.398) are rejected', () {
      const echo = [
        (0.0109, 0.261),
        (0.0234, 0.205),
        (0.0131, 0.255),
        (0.0117, 0.235),
        (0.0125, 0.189),
        (0.0165, 0.230),
        // 16:11–16:12 session: passed the earlier 0.28 floor.
        (0.0252, 0.296),
        (0.0137, 0.319),
        (0.0177, 0.374),
        (0.0146, 0.398),
        (0.0182, 0.289),
      ];
      for (final (rms, score) in echo) {
        expect(
          score,
          lessThan(SpeakerIdConstants.haloMidTtsBargeThreshold(rms)),
          reason: 'echo rms=$rms score=$score must not barge',
        );
      }
    });

    test('field owner barges (rms ≥0.044) keep the 0.18 floor', () {
      const owner = [
        (0.0901, 0.395),
        (0.1003, 0.343),
        (0.0788, 0.255),
        (0.0487, 0.377),
        (0.1403, 0.466),
        (0.0447, 0.240),
        (0.0937, 0.301),
      ];
      for (final (rms, score) in owner) {
        final min = SpeakerIdConstants.haloMidTtsBargeThreshold(rms);
        expect(min, SpeakerIdConstants.verifyInterruptionThresholdHaloBle);
        expect(score, greaterThanOrEqualTo(min));
      }
    });

    test('normal speaking voice clears the echo band', () {
      // Quietest field owner barge sits above the echo band with margin.
      expect(SpeakerIdConstants.haloBargeEchoLevelMaxRms, lessThan(0.0447));
      expect(SpeakerIdConstants.haloBargeEchoLevelMaxRms, greaterThan(0.0252));
      // Strong owner match still passes at echo-level energy.
      expect(
        0.47,
        greaterThanOrEqualTo(
          SpeakerIdConstants.haloMidTtsBargeThreshold(0.016),
        ),
      );
    });
  });

  test('Phone barge confirm stays short for soft-duck path', () {
    expect(PipelineConfig.interruptionMinSpeechMs, 160);
    expect(PipelineConfig.hybridInterruptionMinSpeechMs, 160);
  });

  test('Halo mic + Halo speaker energy floor allows soft barge', () {
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker,
      0.016,
    );
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker,
      lessThan(SpeakerIdConstants.bargeAcceptMinRms),
    );
  });

  test('Halo mic + phone speaker uses low energy floor (far speaker)', () {
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicPhoneSpeaker,
      0.012,
    );
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicPhoneSpeaker,
      lessThan(PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker),
    );
  });

  test(
    'Barge listen grace covers post-accept pause-resume suppress window',
    () {
      expect(
        PipelineConfig.bargeListenGraceMs,
        greaterThan(PipelineConfig.pauseResumeSplitMs),
      );
      expect(PipelineConfig.bargeListenGraceMs, 5000);
    },
  );

  test('Barge post_stop STT seed requires real PCM (not race crumbs)', () {
    expect(PipelineConfig.bargePostStopSeedMinSamples, 3200);
    expect(
      PipelineConfig.bargePostStopSeedMinSamples,
      greaterThanOrEqualTo(SpeakerIdConstants.sampleRate ~/ 5),
    );
  });

  test('Phone post-stop SID gather is 250ms (~410ms total turnaround)', () {
    expect(PipelineConfig.phonePostStopSidGatherMs, 250);
    expect(
      PipelineConfig.phonePostStopSidGatherMs,
      lessThan(PipelineConfig.haloPostStopSidGatherMs),
    );
  });

  test('Interruption prefill is 300ms to capture onset without TTS bleed', () {
    expect(PipelineConfig.interruptionPreFillSamples, 4800);
    expect(PipelineConfig.interruptionPreFillSamples, lessThan(16000));
  });
}
