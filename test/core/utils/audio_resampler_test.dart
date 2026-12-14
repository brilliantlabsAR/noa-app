import 'dart:math' show pi, sin;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/audio_resampler.dart';

void main() {
  group('AudioResampler.bytesToWhisperFloat32', () {
    test(
      'decodes WAV from mic recordings without treating header as float32',
      () {
        final pcm = _sinePcm16(sampleRate: 16000, seconds: 0.1);
        final wav = _wrapPcmInWav(pcm, sampleRate: 16000);

        expect(wav.length % 4, 0, reason: 'regression: divisible-by-4 WAV');

        final floats = AudioResampler.bytesToWhisperFloat32(wav);

        expect(floats.length, pcm.length ~/ 2);
        expect(floats.any((s) => s.abs() > 0.01), isTrue);
      },
    );

    test('decodes raw 16-bit PCM LE', () {
      final pcm = _sinePcm16(sampleRate: 16000, seconds: 0.05);
      final floats = AudioResampler.bytesToWhisperFloat32(pcm);

      expect(floats.length, pcm.length ~/ 2);
      expect(floats.any((s) => s.abs() > 0.01), isTrue);
    });

    test('returns empty for invalid WAV', () {
      final badWav = Uint8List.fromList([
        ...'RIFF'.codeUnits,
        0,
        0,
        0,
        0,
        ...'WAVE'.codeUnits,
        ...'fmt '.codeUnits,
        16,
        0,
        0,
        0,
      ]);
      final floats = AudioResampler.bytesToWhisperFloat32(badWav);
      expect(floats, isEmpty);
    });
  });
}

Uint8List _sinePcm16({required int sampleRate, required double seconds}) {
  final count = (sampleRate * seconds).round();
  final out = Uint8List(count * 2);
  final view = ByteData.sublistView(out);
  for (var i = 0; i < count; i++) {
    final sample = (32767 * 0.5 * sin(i / sampleRate * 440 * 2 * pi))
        .round()
        .clamp(-32768, 32767);
    view.setInt16(i * 2, sample, Endian.little);
  }
  return out;
}

Uint8List _wrapPcmInWav(Uint8List pcm, {required int sampleRate}) {
  const bitDepth = 16;
  const headerSize = 44;
  final fileSize = headerSize + pcm.length;
  final wav = BytesBuilder();
  wav.add('RIFF'.codeUnits);
  wav.add(_le32(fileSize - 8));
  wav.add('WAVE'.codeUnits);
  wav.add('fmt '.codeUnits);
  wav.add(_le32(16));
  wav.add(_le16(1));
  wav.add(_le16(1));
  wav.add(_le32(sampleRate));
  wav.add(_le32(sampleRate * (bitDepth ~/ 8)));
  wav.add(_le16(bitDepth ~/ 8));
  wav.add(_le16(bitDepth));
  wav.add('data'.codeUnits);
  wav.add(_le32(pcm.length));
  wav.add(pcm);
  return wav.toBytes();
}

Uint8List _le32(int v) {
  final b = Uint8List(4);
  b.buffer.asByteData().setInt32(0, v, Endian.little);
  return b;
}

Uint8List _le16(int v) {
  final b = Uint8List(2);
  b.buffer.asByteData().setInt16(0, v, Endian.little);
  return b;
}
