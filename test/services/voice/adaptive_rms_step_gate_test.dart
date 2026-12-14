import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/services/voice/adaptive_rms_step_gate.dart';

void main() {
  group('AdaptiveRmsStepGate', () {
    test('cold baseline returns static floor', () {
      final g = AdaptiveRmsStepGate();
      expect(g.baseline, isNull);
      expect(g.effectiveGate, PipelineConfig.interruptionRmsEnergyThreshold);
      expect(
        g.observe(rms: 0.01, updateBaseline: false),
        PipelineConfig.interruptionRmsEnergyThreshold,
      );
      expect(g.baseline, isNull);
      expect(g.passesRms(0.01), isFalse);
      expect(
        g.passesRms(PipelineConfig.interruptionRmsEnergyThreshold),
        isTrue,
      );
    });

    test('EMA updates only when updateBaseline is true', () {
      final g = AdaptiveRmsStepGate(frameMs: 32, tauMs: 300);
      g.observe(rms: 0.02, updateBaseline: true);
      expect(g.baseline, closeTo(0.02, 1e-9));
      final gateFrozen = g.observe(rms: 0.04, updateBaseline: false);
      expect(g.baseline, closeTo(0.02, 1e-9));
      expect(
        gateFrozen,
        closeTo(0.02 * PipelineConfig.adaptiveRmsStepRatio, 1e-9),
      );
      g.observe(rms: 0.04, updateBaseline: true);
      expect(g.baseline!, greaterThan(0.02));
      expect(g.baseline!, lessThan(0.04));
    });

    test('gate is max(floor, min(maxGate, baseline * ratio))', () {
      final g = AdaptiveRmsStepGate(
        staticFloor: 0.015,
        ratio: 1.25,
        maxGate: PipelineConfig.adaptiveRmsStepMaxGate,
        speechMargin: 0.008,
        peakRatio: 0, // EMA bar only
      );
      g.observe(rms: 0.01, updateBaseline: true);
      // 0.01 * 1.25 = 0.0125 < floor → floor
      expect(g.effectiveGate, 0.015);

      g.reset();
      g.observe(rms: 0.02, updateBaseline: true);
      expect(g.effectiveGate, closeTo(0.025, 1e-9));

      g.reset();
      g.observe(rms: 0.05, updateBaseline: true);
      // 0.05 * 1.25 = 0.0625 → capped at maxGate
      expect(g.effectiveGate, PipelineConfig.adaptiveRmsStepMaxGate);
    });

    test('maxGate hard-caps even if baseline climbs', () {
      final g = AdaptiveRmsStepGate(
        maxGate: PipelineConfig.adaptiveRmsStepMaxGate,
        ratio: 1.25,
        peakRatio: 0, // EMA bar only
      );
      for (var i = 0; i < 40; i++) {
        g.observe(rms: 0.08, updateBaseline: true);
      }
      expect(g.baseline!, greaterThan(0.05));
      expect(g.effectiveGate, PipelineConfig.adaptiveRmsStepMaxGate);
    });

    test('speech margin lets barge clear without shouting over leak', () {
      final g = AdaptiveRmsStepGate(
        staticFloor: 0.015,
        ratio: 1.25,
        maxGate: PipelineConfig.adaptiveRmsStepMaxGate,
        speechMargin: 0.008,
      );
      g.observe(rms: 0.022, updateBaseline: true);
      // Absolute gate ≈ 0.0275; speech at 0.029 is above leak+margin and gate.
      expect(g.passesRms(0.023), isFalse); // near leak
      expect(g.passesRms(0.022 + 0.008), isTrue); // margin path
      expect(g.passesRms(0.03), isTrue); // conversational
    });

    test('reset clears baseline back to cold floor', () {
      final g = AdaptiveRmsStepGate();
      g.observe(rms: 0.025, updateBaseline: true);
      expect(g.baseline, isNotNull);
      g.reset();
      expect(g.baseline, isNull);
      expect(g.effectiveGate, PipelineConfig.interruptionRmsEnergyThreshold);
    });

    test('freeze during barge candidate keeps prior gate', () {
      final g = AdaptiveRmsStepGate(
        ratio: 1.25,
        maxGate: PipelineConfig.adaptiveRmsStepMaxGate,
      );
      g.observe(rms: 0.022, updateBaseline: true);
      final before = g.effectiveGate;
      for (var i = 0; i < 10; i++) {
        g.observe(rms: 0.06, updateBaseline: false);
      }
      expect(g.effectiveGate, before);
      expect(g.baseline, closeTo(0.022, 1e-9));
    });

    test('allows loud Halo leak baseline under raised maxGate', () {
      final g = AdaptiveRmsStepGate();
      for (var i = 0; i < 30; i++) {
        g.observe(rms: 0.04, updateBaseline: true);
      }
      expect(g.baseline!, greaterThan(0.03));
      expect(
        g.effectiveGate,
        lessThanOrEqualTo(PipelineConfig.adaptiveRmsStepMaxGate),
      );
      expect(g.effectiveGate, greaterThan(0.028));
      expect(g.passesRms(0.035), isFalse);
      expect(g.passesRms(g.effectiveGate), isTrue);
    });

    group('echo peak', () {
      test('a loud echo syllable above the average does not pass', () {
        final g = AdaptiveRmsStepGate();
        // Noa's echo: quiet frames with one loud syllable (field log ~0.045).
        for (var i = 0; i < 20; i++) {
          g.observe(rms: i == 10 ? 0.045 : 0.015, updateBaseline: true);
        }
        // The average alone would pass a 0.045 syllable (avg + 0.008).
        expect(
          g.baseline! + PipelineConfig.adaptiveRmsSpeechMargin,
          lessThan(0.045),
        );
        expect(g.passesRms(0.045), isFalse);
      });

      test('a user clearly louder than the echo peak passes', () {
        final g = AdaptiveRmsStepGate();
        for (var i = 0; i < 20; i++) {
          g.observe(rms: i == 10 ? 0.045 : 0.015, updateBaseline: true);
        }
        expect(g.passesRms(0.07), isTrue);
      });

      test('the peak decays so a quieter Noa lowers the bar', () {
        final g = AdaptiveRmsStepGate(frameMs: 32, peakHalfLifeMs: 1000);
        g.observe(rms: 0.06, updateBaseline: true);
        final high = g.peakGate;
        for (var i = 0; i < 63; i++) {
          // ~2 s of quiet echo: two half-lives.
          g.observe(rms: 0.01, updateBaseline: true);
        }
        expect(g.peakGate, lessThan(high / 3));
      });

      test('the peak bar is capped and frozen during a barge candidate', () {
        final g = AdaptiveRmsStepGate();
        g.observe(rms: 0.2, updateBaseline: true);
        expect(g.peakGate, PipelineConfig.adaptiveRmsPeakMaxGate);
        final before = g.echoPeak;
        g.observe(rms: 0.3, updateBaseline: false);
        expect(g.echoPeak, before);
        g.reset();
        expect(g.echoPeak, isNull);
        expect(g.peakGate, 0);
      });
    });
  });
}
