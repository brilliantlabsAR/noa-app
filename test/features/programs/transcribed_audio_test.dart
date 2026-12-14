import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/utils/transcribed_audio.dart';

void main() {
  group('TranscribedAudio', () {
    test('knows a recording it saw, as the same object', () {
      final seen = TranscribedAudio();
      final audio = Uint8List.fromList([1, 2, 3, 4]);
      seen.add(audio);
      expect(seen.contains(audio), isTrue);
    });

    test('knows a copy with the same bytes', () {
      final seen = TranscribedAudio();
      seen.add(Uint8List.fromList([1, 2, 3, 4]));
      expect(seen.contains(Uint8List.fromList([1, 2, 3, 4])), isTrue);
    });

    test('a different recording is not skipped', () {
      final seen = TranscribedAudio();
      seen.add(Uint8List.fromList([1, 2, 3, 4]));
      expect(seen.contains(Uint8List.fromList([1, 2, 3, 5])), isFalse);
      expect(seen.contains(Uint8List.fromList([1, 2, 3])), isFalse);
    });

    test('empty audio is never recorded', () {
      final seen = TranscribedAudio();
      seen.add(Uint8List(0));
      expect(seen.contains(Uint8List(0)), isFalse);
    });

    test('clear forgets everything (next run sends audio again)', () {
      final seen = TranscribedAudio();
      final audio = Uint8List.fromList([9, 9, 9]);
      seen.add(audio);
      seen.clear();
      expect(seen.contains(audio), isFalse);
    });
  });
}
