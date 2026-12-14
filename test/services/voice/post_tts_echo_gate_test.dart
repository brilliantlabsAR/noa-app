import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/services/voice/post_tts_echo_gate.dart';

void main() {
  final now = DateTime.utc(2026, 7, 19, 12);

  test('RMS gate on while agent speaking interrupt is active', () {
    expect(
      shouldApplyInterruptionRmsGate(
        realtimeInterruptActive: true,
        postResponseDeafFrames: 0,
        hangoverUntil: null,
        now: now,
      ),
      isTrue,
    );
  });

  test('RMS gate on during postResponse deaf frames', () {
    expect(
      shouldApplyInterruptionRmsGate(
        realtimeInterruptActive: false,
        postResponseDeafFrames: 10,
        hangoverUntil: null,
        now: now,
      ),
      isTrue,
    );
  });

  test('RMS gate on during hangover after deaf', () {
    expect(
      shouldApplyInterruptionRmsGate(
        realtimeInterruptActive: false,
        postResponseDeafFrames: 0,
        hangoverUntil: now.add(const Duration(milliseconds: 800)),
        now: now,
      ),
      isTrue,
    );
  });

  test('RMS gate off after hangover expires', () {
    expect(
      shouldApplyInterruptionRmsGate(
        realtimeInterruptActive: false,
        postResponseDeafFrames: 0,
        hangoverUntil: now.subtract(const Duration(milliseconds: 1)),
        now: now,
      ),
      isFalse,
    );
  });

  test('postTtsRmsHangoverMs is configured', () {
    expect(PipelineConfig.postTtsRmsHangoverMs, 600);
    expect(PipelineConfig.vadOnsetFrames, greaterThan(1));
  });

  test('Barge-in thresholds: echo-resistant but interruptible', () {
    expect(PipelineConfig.interruptionVadThreshold, 0.55);
    expect(PipelineConfig.interruptionMinSpeechMs, 160);
    expect(PipelineConfig.hybridInterruptionMinSpeechMs, 160);
    expect(PipelineConfig.interruptionTtsGuardMs, 300);
    expect(PipelineConfig.interruptionRmsEnergyThreshold, 0.015);
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker,
      0.016,
    );
    expect(
      PipelineConfig.interruptionRmsEnergyThresholdHaloMicPhoneSpeaker,
      0.012,
    );
    expect(PipelineConfig.interruptionMinSilenceMs, 400);
    expect(PipelineConfig.adaptiveRmsStepMaxGate, 0.055);
    expect(PipelineConfig.adaptiveRmsSpeechMargin, 0.008);
    expect(
      PipelineConfig.interruptionConfirmSpeechFrames,
      (160 / PipelineConfig.vadFrameMs).ceil(),
    );
    expect(
      PipelineConfig.hybridInterruptionConfirmSpeechFrames,
      (160 / PipelineConfig.vadFrameMs).ceil(),
    );
  });
}
