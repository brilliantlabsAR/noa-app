import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/simple/utils/save_file_name.dart';

void main() {
  group('SaveFileName.sanitize', () {
    test('strips path separators and empty names', () {
      expect(SaveFileName.sanitize(''), 'output');
      expect(SaveFileName.sanitize(r'a/b\c'), 'a_b_c');
      expect(SaveFileName.sanitize('  note  '), 'note');
    });
  });

  group('SaveFileName.withExtension', () {
    test('keeps existing extension', () {
      expect(
        SaveFileName.withExtension(
          name: 'clip.wav',
          format: 'png',
          bytes: Uint8List(0),
        ),
        'clip.wav',
      );
    });

    test('adds format extension when missing', () {
      expect(
        SaveFileName.withExtension(
          name: 'photo',
          format: 'png',
          bytes: Uint8List(0),
        ),
        'photo.png',
      );
      expect(
        SaveFileName.withExtension(
          name: 'notes',
          format: 'txt',
          bytes: Uint8List(0),
        ),
        'notes.txt',
      );
    });

    test('sniffs png magic when format is bytes', () {
      final png = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]);
      expect(
        SaveFileName.withExtension(name: 'shot', format: 'bytes', bytes: png),
        'shot.png',
      );
    });
  });
}
