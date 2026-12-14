import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';

void main() {
  const target = SpeakerIdConstants.enrollEmbedWindowSamples;

  test('audioForEmbed tiles a short clip to 2 s', () {
    final short = List<double>.generate(8000, (i) => i.toDouble());
    final out = SpeakerIdService.audioForEmbed(short);
    expect(out.length, target);
    expect(out[0], 0.0);
    expect(out[8000], 0.0);
    expect(out[8001], 1.0);
  });

  test('audioForEmbed caps a long clip at 2 s', () {
    final long = List<double>.generate(48000, (i) => i.toDouble());
    final out = SpeakerIdService.audioForEmbed(long);
    expect(out.length, target);
    expect(out.last, (target - 1).toDouble());
  });

  test('audioForEmbed leaves an exact 2 s clip unchanged', () {
    final exact = List<double>.generate(target, (i) => i.toDouble());
    expect(identical(SpeakerIdService.audioForEmbed(exact), exact), isTrue);
  });

  test('enrollmentEmbedWindow picks the loudest 2 s', () {
    const w = SpeakerIdConstants.enrollEmbedWindowSamples;
    final samples = List<double>.filled(w * 2, 0.01);
    for (var i = w; i < w * 2; i++) {
      samples[i] = 0.5;
    }
    final window = SpeakerIdService.enrollmentEmbedWindow(samples);
    expect(window.length, w);
    expect(window.every((s) => s == 0.5), isTrue);
  });

  test('takeQualityRms uses loudest 2 s not full-clip average', () {
    const w = SpeakerIdConstants.enrollEmbedWindowSamples;
    // Loud speech then long hush — full-clip average would be near silence.
    final samples = List<double>.filled(
      w + SpeakerIdConstants.sampleRate * 2,
      0,
    );
    for (var i = 0; i < w; i++) {
      samples[i] = 0.2;
    }
    final full = SpeakerIdService.computeRms(samples);
    final quality = SpeakerIdService.takeQualityRms(samples);
    expect(quality, closeTo(0.2, 1e-9));
    expect(quality, greaterThan(full));
    expect(quality, greaterThan(SpeakerIdConstants.minRms));
  });

  test('takeQualityRms falls back to full clip when shorter than 2 s', () {
    final short = List<double>.filled(8000, 0.1);
    expect(
      SpeakerIdService.takeQualityRms(short),
      SpeakerIdService.computeRms(short),
    );
  });

  test('indexOfWeakestEmbedding picks the outlier vs the mean', () {
    // Three similar unit vectors and one orthogonal-ish outlier.
    final a = SpeakerIdService.l2Normalize([1.0, 0.0, 0.0]);
    final b = SpeakerIdService.l2Normalize([0.95, 0.1, 0.0]);
    final c = SpeakerIdService.l2Normalize([0.9, 0.15, 0.0]);
    final bad = SpeakerIdService.l2Normalize([0.0, 0.0, 1.0]);
    expect(SpeakerIdService.indexOfWeakestEmbedding([a, b, bad, c]), 2);
  });

  test(
    'enrollment capture is 5 s post-onset (preroll excluded from budget)',
    () {
      expect(SpeakerIdConstants.enrollmentDurationSec, 5.0);
      expect(SpeakerIdConstants.enrollmentMaxDurationSec, 5.0);
      expect(SpeakerIdConstants.enrollmentEndSilenceSec, 0.75);
      expect(SpeakerIdConstants.enrollmentOnsetMinRms, 0.012);
      expect(
        SpeakerIdConstants.enrollmentOnsetMinRms,
        greaterThan(SpeakerIdConstants.minRms),
      );
      expect(
        SpeakerIdConstants.enrollmentSpeechPrerollSamples,
        SpeakerIdConstants.sampleRate + SpeakerIdConstants.sampleRate ~/ 2,
      );
      expect(SpeakerIdConstants.enrollmentOnsetIgnoreSamples, 8000);
      expect(
        SpeakerIdConstants.enrollmentMaxDurationSec,
        SpeakerIdConstants.enrollmentDurationSec,
      );
      expect(
        SpeakerIdConstants.minEnrollmentSamples,
        SpeakerIdConstants.sampleRate + SpeakerIdConstants.sampleRate ~/ 2,
      );
      expect(SpeakerIdConstants.enrollEmbedWindowSamples, 2 * 16000);
    },
  );

  test('enrollmentCrossCheckWindow is null when the tail is hush', () {
    const w = SpeakerIdConstants.enrollEmbedWindowSamples;
    final samples = List<double>.filled(
      w + SpeakerIdConstants.sampleRate * 3,
      0,
    );
    for (var i = 0; i < w; i++) {
      samples[i] = 0.4;
    }
    expect(SpeakerIdService.enrollmentCrossCheckWindow(samples), isNull);
  });

  test('enrollmentCrossCheckWindow finds a second speechy 2 s', () {
    const w = SpeakerIdConstants.enrollEmbedWindowSamples;
    final samples = List<double>.filled(w * 2 + 8000, 0.2);
    final alt = SpeakerIdService.enrollmentCrossCheckWindow(samples);
    expect(alt, isNotNull);
    expect(alt!.length, w);
  });

  test(
    'enrollmentCrossCheckWindow is null for quiet tail after a loud phrase',
    () {
      const w = SpeakerIdConstants.enrollEmbedWindowSamples;
      final samples = List<double>.filled(
        w + SpeakerIdConstants.sampleRate * 3,
        0.02,
      );
      for (var i = 0; i < w; i++) {
        samples[i] = 0.5;
      }
      expect(SpeakerIdService.enrollmentCrossCheckWindow(samples), isNull);
    },
  );
}
