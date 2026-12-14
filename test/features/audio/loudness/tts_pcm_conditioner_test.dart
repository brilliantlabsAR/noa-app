import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/audio/loudness/tts_loudness_params.dart';
import 'package:noa/features/audio/loudness/tts_pcm_conditioner.dart';

Uint8List _pcmFromFloats(List<double> samples) {
  final out = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    out.setInt16(
      i * 2,
      (clamped * 32767.0).round().clamp(-32768, 32767),
      Endian.little,
    );
  }
  return out.buffer.asUint8List();
}

List<double> _floatsFromPcm(Uint8List pcm) {
  final n = pcm.length ~/ 2;
  final view = ByteData.sublistView(pcm, 0, n * 2);
  return List<double>.generate(
    n,
    (i) => view.getInt16(i * 2, Endian.little) / 32768.0,
  );
}

double _peakAbs(List<double> samples) {
  var peak = 0.0;
  for (final s in samples) {
    final a = s.abs();
    if (a > peak) {
      peak = a;
    }
  }
  return peak;
}

double _rms(List<double> samples) {
  if (samples.isEmpty) {
    return 0.0;
  }
  var sum = 0.0;
  for (final s in samples) {
    sum += s * s;
  }
  return math.sqrt(sum / samples.length);
}

void main() {
  group('TtsPcmConditioner', () {
    test('silence stays near silence', () {
      final c = TtsPcmConditioner();
      final out = c.process(Uint8List(1600 * 2)); // 100 ms @ 16 kHz
      final floats = _floatsFromPcm(out);
      expect(_peakAbs(floats), lessThan(1e-3));
    });

    test('empty input returns empty', () {
      final c = TtsPcmConditioner();
      expect(c.process(Uint8List(0)), isEmpty);
    });

    test('quiet speech body rises; peaks stay at or under ceiling', () {
      final c = TtsPcmConditioner();
      // ~-26 dBFS body tone (ticket speech body), 500 ms
      const bodyDb = -26.0;
      final amp = math.pow(10.0, bodyDb / 20.0).toDouble();
      final samples = List<double>.generate(8000, (i) {
        return amp * math.sin(2 * math.pi * 400 * i / 16000);
      });
      final inPcm = _pcmFromFloats(samples);
      final inRms = _rms(samples);

      // Process in streaming chunks to exercise state continuity.
      final outChunks = <int>[];
      const chunkSamples = 320; // 20 ms
      for (var off = 0; off < samples.length; off += chunkSamples) {
        final end = math.min(off + chunkSamples, samples.length);
        final chunk = _pcmFromFloats(samples.sublist(off, end));
        outChunks.addAll(c.process(chunk));
      }
      final out = Uint8List.fromList(outChunks);
      final outFloats = _floatsFromPcm(out);
      // Skip limiter priming (lookahead silence at start).
      final lookahead = (TtsLoudnessParams.limiterLookaheadMs / 1000.0 * 16000)
          .round();
      final steady = outFloats.sublist(lookahead);
      final outRms = _rms(steady);
      final outPeak = _peakAbs(steady);
      final ceiling = math.pow(10.0, TtsLoudnessParams.limiterCeilingDb / 20.0);

      expect(outRms, greaterThan(inRms * 2));
      expect(outPeak, lessThanOrEqualTo(ceiling.toDouble() + 0.02));
      expect(out.length, inPcm.length);
    });

    test('hot peaks are limited to ceiling (no int16 clip before encode)', () {
      final c = TtsPcmConditioner();
      // Full-scale burst after quiet — makeup would clip without limiter.
      final samples = List<double>.generate(3200, (i) {
        if (i < 1600) {
          return 0.05 * math.sin(2 * math.pi * 500 * i / 16000);
        }
        return 0.95 * math.sin(2 * math.pi * 500 * i / 16000);
      });
      final out = c.process(_pcmFromFloats(samples));
      final floats = _floatsFromPcm(out);
      final lookahead = (TtsLoudnessParams.limiterLookaheadMs / 1000.0 * 16000)
          .round();
      final steady = floats.sublist(lookahead);
      final ceiling = math.pow(10.0, TtsLoudnessParams.limiterCeilingDb / 20.0);
      expect(_peakAbs(steady), lessThanOrEqualTo(ceiling.toDouble() + 0.02));
    });

    test('reset clears envelope so next utterance does not inherit gain', () {
      final c = TtsPcmConditioner();
      final loud = List<double>.generate(
        1600,
        (i) => 0.5 * math.sin(2 * math.pi * 300 * i / 16000),
      );
      c.process(_pcmFromFloats(loud));
      c.reset();
      final quiet = List<double>.filled(1600, 0.0);
      final out = _floatsFromPcm(c.process(_pcmFromFloats(quiet)));
      expect(_peakAbs(out), lessThan(1e-3));
    });

    test('limiter delay preserves the first sample after priming', () {
      // Bypass HPF/comp/makeup so the delay line identity is observable.
      final c = TtsPcmConditioner(
        highPassHz: 0.0001,
        compressorThresholdDb: 0.0,
        makeupGainDb: 0.0,
        limiterCeilingDb: 0.0,
        limiterLookaheadMs: 5.0,
      );
      const lookahead = 80; // 5 ms @ 16 kHz
      // Impulse at sample 0, then zeros — must appear at index [lookahead].
      final samples = List<double>.filled(lookahead + 8, 0.0);
      samples[0] = 0.5;
      final out = _floatsFromPcm(c.process(_pcmFromFloats(samples)));
      expect(out.length, samples.length);
      for (var i = 0; i < lookahead; i++) {
        expect(out[i].abs(), lessThan(1e-3), reason: 'priming silence at $i');
      }
      expect(
        out[lookahead],
        closeTo(0.5, 0.02),
        reason: 'first input must not be overwritten before emit',
      );
    });

    test('HPF attenuates DC offset', () {
      final c = TtsPcmConditioner(
        // Bypass makeup/limiter dominance: tiny makeup, high ceiling.
        makeupGainDb: 0.0,
        limiterCeilingDb: 0.0,
        compressorThresholdDb: 0.0,
      );
      final dc = List<double>.filled(8000, 0.25);
      final out = _floatsFromPcm(c.process(_pcmFromFloats(dc)));
      final lookahead = (TtsLoudnessParams.limiterLookaheadMs / 1000.0 * 16000)
          .round();
      final steady = out.sublist(lookahead + 1000); // after HPF settle
      expect(_rms(steady), lessThan(0.05));
    });
  });
}
