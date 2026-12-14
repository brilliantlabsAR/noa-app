import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/vas_transcription_stream_adapter.dart';

void main() {
  group('computeAgentTranscriptionDelta', () {
    test('returns full text when previous is empty', () {
      expect(
        computeAgentTranscriptionDelta(
          previousCumulative: '',
          newCumulative: 'Hello world',
        ),
        'Hello world',
      );
    });

    test('returns suffix when new text appends', () {
      expect(
        computeAgentTranscriptionDelta(
          previousCumulative: 'Hello',
          newCumulative: 'Hello world',
        ),
        ' world',
      );
    });

    test('returns empty when cumulative unchanged', () {
      expect(
        computeAgentTranscriptionDelta(
          previousCumulative: 'Hello',
          newCumulative: 'Hello',
        ),
        '',
      );
    });

    test('returns empty when new cumulative is empty', () {
      expect(
        computeAgentTranscriptionDelta(
          previousCumulative: 'Hello',
          newCumulative: '',
        ),
        '',
      );
    });

    test('returns full replacement when stream id changed content', () {
      expect(
        computeAgentTranscriptionDelta(
          previousCumulative: 'partial wrong',
          newCumulative: 'Corrected full sentence.',
        ),
        'Corrected full sentence.',
      );
    });

    test('handles multi-chunk streaming append', () {
      var prev = '';
      final chunks = <String>['The ', 'Samsung ', 'S24 Ultra '];
      final buffer = StringBuffer();

      for (final chunk in chunks) {
        buffer.write(chunk);
        final delta = computeAgentTranscriptionDelta(
          previousCumulative: prev,
          newCumulative: buffer.toString(),
        );
        expect(delta, chunk);
        prev = buffer.toString();
      }

      final finalDelta = computeAgentTranscriptionDelta(
        previousCumulative: prev,
        newCumulative: '${buffer}is great.',
      );
      expect(finalDelta, 'is great.');
    });
  });

  group('joinUserTranscriptParts', () {
    test('returns part when prefix empty', () {
      expect(joinUserTranscriptParts(prefix: '', part: 'Hello'), 'Hello');
    });

    test('replaces when same segment grows (part starts with prefix)', () {
      expect(
        joinUserTranscriptParts(
          prefix: 'Could you',
          part: 'Could you please tell me',
        ),
        'Could you please tell me',
      );
    });

    test('appends new Soniox segment onto prior turn text', () {
      expect(
        joinUserTranscriptParts(
          prefix:
              'Okay, just listen to me. Like, I was thinking about mini apps.',
          part: 'Which is better in a real realistic.',
        ),
        'Okay, just listen to me. Like, I was thinking about mini apps. '
        'Which is better in a real realistic.',
      );
    });

    test('replaces when new segment id revises the same utterance', () {
      expect(
        joinUserTranscriptParts(
          prefix: 'Hi. I need to be placed',
          part: 'Hi. I need to replace my phone',
        ),
        'Hi. I need to replace my phone',
      );
      expect(
        joinUserTranscriptParts(
          prefix:
              'Can you please tell me some facts about the latest policy of IR',
          part: 'Can you please tell me some facts about the latest policy of IOS',
        ),
        'Can you please tell me some facts about the latest policy of IOS',
      );
    });

    test('does not duplicate when part already at end', () {
      expect(
        joinUserTranscriptParts(
          prefix: 'About your suggestions on that.',
          part: 'on that.',
        ),
        'About your suggestions on that.',
      );
    });

    test('drops duplicated trailing words on segment reset', () {
      expect(
        joinUserTranscriptParts(
          prefix: 'He is always saying',
          part: 'saying in the classroom and a really positive force.',
        ),
        'He is always saying in the classroom and a really positive force.',
      );
    });

    test('does not treat short words like "the" as overlap', () {
      expect(
        joinUserTranscriptParts(
          prefix: 'Look at the',
          part: 'the classroom next door',
        ),
        'Look at the the classroom next door',
      );
    });

    test('within-segment growth replaces only the active segment', () {
      const prefix = 'Okay, just listen to me.';
      final mid = joinUserTranscriptParts(prefix: prefix, part: 'Multiple');
      final full = joinUserTranscriptParts(
        prefix: prefix,
        part: 'Multiple mini apps by a single app.',
      );
      expect(mid, 'Okay, just listen to me. Multiple');
      expect(
        full,
        'Okay, just listen to me. Multiple mini apps by a single app.',
      );
    });
  });

  group('shouldBreakUserTranscriptJoin', () {
    test('does not break on short mid-utterance gaps', () {
      expect(
        shouldBreakUserTranscriptJoin(
          gapMs: 400,
          priorTurnText: 'Okay just listen to me about mini apps',
        ),
        isFalse,
      );
    });

    test('breaks after the production quiet gap', () {
      expect(
        shouldBreakUserTranscriptJoin(
          gapMs: 2000,
          priorTurnText: 'Okay just listen to me about mini apps',
        ),
        isTrue,
      );
    });

    test('breaks sooner after sentence-final punctuation', () {
      expect(
        shouldBreakUserTranscriptJoin(
          gapMs: 1200,
          priorTurnText: 'Okay, just listen to me.',
        ),
        isTrue,
      );
      expect(
        shouldBreakUserTranscriptJoin(
          gapMs: 800,
          priorTurnText: 'Okay, just listen to me.',
        ),
        isFalse,
      );
    });

    test('does not break when prior text is empty', () {
      expect(
        shouldBreakUserTranscriptJoin(gapMs: 5000, priorTurnText: '  '),
        isFalse,
      );
    });
  });

  group('nextCloudUserBubbleText', () {
    test('keeps longer committed text when a later fragment is only the tail', () {
      expect(
        nextCloudUserBubbleText(
          existingBubbleText:
              'With a sharp mind and a creative soul, and in addition '
              'to his good sense of humor, he also tends to be quite grounded.',
          incoming: 'quite grounded. And thoughtful in his approach.',
        ),
        'With a sharp mind and a creative soul, and in addition '
        'to his good sense of humor, he also tends to be quite grounded. '
        'And thoughtful in his approach.',
      );
    });

    test('does not shrink a longer bubble for a shorter prefix revision', () {
      expect(
        nextCloudUserBubbleText(
          existingBubbleText:
              'saying in the classroom and, uh, and a really '
              'positive force in the classroom in general. So, um, yeah, quite excited.',
          incoming: 'saying in the classroom',
        ),
        'saying in the classroom and, uh, and a really '
        'positive force in the classroom in general. So, um, yeah, quite excited.',
      );
    });

    test('grows when cumulative STT starts with the committed text', () {
      expect(
        nextCloudUserBubbleText(
          existingBubbleText: 'With a sharp mind',
          incoming: 'With a sharp mind and a creative soul.',
        ),
        'With a sharp mind and a creative soul.',
      );
    });

    test('replaces on an explicit new bubble', () {
      expect(
        nextCloudUserBubbleText(
          existingBubbleText: 'First turn.',
          incoming: 'Second turn.',
          forceNewBubble: true,
        ),
        'Second turn.',
      );
    });
  });

  group('authoritativeCloudUserBubbleText', () {
    test('uses incoming when forceNewBubble', () {
      expect(
        authoritativeCloudUserBubbleText(
          existingBubbleText: 'Eith Reader, okay.',
          incoming: 'Reader, okay. Are you there?',
          forceNewBubble: true,
        ),
        'Reader, okay. Are you there?',
      );
    });

    test('replaces corrupt joined UI with assembler cumulative', () {
      expect(
        authoritativeCloudUserBubbleText(
          existingBubbleText:
              'Eith Reader, okay. Are y Reader, okay. Are you there?',
          incoming: 'Reader, okay. Are you there?',
        ),
        'Reader, okay. Are you there?',
      );
    });

    test('grows when incoming extends existing', () {
      expect(
        authoritativeCloudUserBubbleText(
          existingBubbleText: 'What are you',
          incoming: 'What are you doing?',
        ),
        'What are you doing?',
      );
    });

    test('does not shrink when incoming is shorter prefix', () {
      expect(
        authoritativeCloudUserBubbleText(
          existingBubbleText: 'What are you doing?',
          incoming: 'What are you',
        ),
        'What are you doing?',
      );
    });
  });
}
