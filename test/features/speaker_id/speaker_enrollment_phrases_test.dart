import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';

void main() {
  group('SpeakerIdConstants enrollment phrases', () {
    test('phraseForTake maps 1..5 to curated Hey Noa lines', () {
      expect(
        SpeakerIdConstants.phraseForTake(1),
        'Hey Noa, what is the weather today?',
      );
      expect(
        SpeakerIdConstants.phraseForTake(2),
        'Hey Noa, what time is it right now?',
      );
      expect(
        SpeakerIdConstants.phraseForTake(3),
        'Hey Noa, tell me something interesting.',
      );
      expect(
        SpeakerIdConstants.phraseForTake(4),
        'Hey Noa, how are you doing today?',
      );
      expect(
        SpeakerIdConstants.phraseForTake(5),
        'Hey Noa, remind me what day it is.',
      );
    });

    test('phraseForTake clamps out of range', () {
      expect(
        SpeakerIdConstants.phraseForTake(0),
        SpeakerIdConstants.enrollmentPhrases.first,
      );
      expect(
        SpeakerIdConstants.phraseForTake(99),
        SpeakerIdConstants.enrollmentPhrases.last,
      );
    });

    test('displayPromptForTake wraps Say quotes', () {
      expect(
        SpeakerIdConstants.displayPromptForTake(2),
        'Say "Hey Noa, what time is it right now?"',
      );
    });

    test('calibrationPhraseVersion stays 4', () {
      expect(SpeakerIdConstants.calibrationPhraseVersion, 4);
    });
  });
}
