import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/tts_stream_flush.dart';

void main() {
  group('TtsStreamFlush.takeReady', () {
    test('flushes the first complete word like LiveKit deltas', () {
      final pending = StringBuffer();
      pending.write('The ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: false),
        'The ',
      );
      expect(pending.toString(), isEmpty);
    });

    test('does not flush a partial first token without a word boundary', () {
      final pending = StringBuffer('Hel');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: false),
        isNull,
      );
      expect(pending.toString(), 'Hel');
    });

    test('after first flush waits for four words or punctuation', () {
      final pending = StringBuffer('Samsung S24 Ultra ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        isNull,
      );
      pending.write('is great. Next');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        'Samsung S24 Ultra is great.',
      );
      expect(pending.toString(), ' Next');
    });

    test('flushes later chunk on four complete words', () {
      final pending = StringBuffer('one two three four ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        'one two three four ',
      );
      expect(pending.toString(), isEmpty);
    });

    test('does not cut inside a decimal streamed across deltas', () {
      final pending = StringBuffer('The screen is 5.');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        isNull,
      );
      pending.write('5 in. Nice');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        'The screen is 5.5 in.',
      );
      expect(pending.toString(), ' Nice');
    });

    test('does not cut a thousands comma', () {
      final pending = StringBuffer('About 1,000 steps ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        isNull,
      );
      pending.write('today. ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        'About 1,000 steps today.',
      );
    });

    test('keeps a number with its unit instead of a word-group flush', () {
      final pending = StringBuffer('it is twelve by 5 ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        isNull,
      );
      pending.write('in, and ');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        'it is twelve by 5 in,',
      );
    });

    test('still cuts a sentence that ends in a number', () {
      final pending = StringBuffer('I am 25. Next');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: true),
        'I am 25.',
      );
    });

    test('flushes on newline', () {
      final pending = StringBuffer('line one\nmore');
      expect(
        TtsStreamFlush.takeReady(pending: pending, hasFlushedOnce: false),
        'line one\n',
      );
      expect(pending.toString(), 'more');
    });
  });
}
