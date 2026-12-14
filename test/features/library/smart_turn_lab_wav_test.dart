import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_wav.dart';

void main() {
  group('SmartTurnLabWav', () {
    test('int16 peak samples', () {
      final bytes = SmartTurnLabWav.int16Bytes([1.0, 0.0, -1.0]);
      final view = ByteData.sublistView(bytes);
      expect(view.getInt16(0, Endian.little), 32767);
      expect(view.getInt16(2, Endian.little), 0);
      expect(view.getInt16(4, Endian.little), -32767);
    });

    test('wav header is RIFF/WAVE 16-bit mono', () {
      final wav = SmartTurnLabWav.wavBytes(List<double>.filled(16, 0.1));
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, greaterThan(44));
    });

    test('sanitize strips path separators', () {
      expect(SmartTurnLabWav.sanitizeName('a/b\\c.wav'), 'a_b_c.wav');
      expect(SmartTurnLabWav.sanitizeName(''), 'clip.wav');
    });
  });
}
