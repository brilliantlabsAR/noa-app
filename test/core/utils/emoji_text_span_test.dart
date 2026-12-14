import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/emoji_text_span.dart';

void main() {
  const style = TextStyle(fontSize: 10);

  group('EmojiTextSpan.isJumbo', () {
    test('only a few emoji is jumbo', () {
      expect(EmojiTextSpan.isJumbo('😭'), isTrue);
      expect(EmojiTextSpan.isJumbo(' 😭🔥 '), isTrue);
      expect(EmojiTextSpan.isJumbo('👍🏽'), isTrue);
      expect(EmojiTextSpan.isJumbo('👨‍👩‍👧'), isTrue);
      expect(EmojiTextSpan.isJumbo('🇮🇳'), isTrue);
      expect(EmojiTextSpan.isJumbo('❤️'), isTrue);
    });

    test('text, too many emoji or nothing is not jumbo', () {
      expect(EmojiTextSpan.isJumbo('yo! 😭'), isFalse);
      expect(EmojiTextSpan.isJumbo('😭😭😭😭'), isFalse);
      expect(EmojiTextSpan.isJumbo('nice match'), isFalse);
      expect(EmojiTextSpan.isJumbo('3'), isFalse);
      expect(EmojiTextSpan.isJumbo(''), isFalse);
    });
  });

  group('EmojiTextSpan.build', () {
    test('emoji-only message is drawn big', () {
      final span = EmojiTextSpan.build('😭', style);
      expect(span.text, '😭');
      expect(span.style!.fontSize, 10 * EmojiTextSpan.jumboScale);
    });

    test('emoji inside text are a little larger, text unchanged', () {
      final span = EmojiTextSpan.build('yo 🔥 ok', style);
      final parts = span.children!.cast<TextSpan>();
      expect(parts.map((s) => s.text), ['yo ', '🔥', ' ok']);
      expect(parts[0].style, isNull);
      expect(parts[1].style!.fontSize, 10 * EmojiTextSpan.inlineScale);
      expect(span.toPlainText(), 'yo 🔥 ok');
    });

    test('plain text stays one span', () {
      final span = EmojiTextSpan.build('nice match punk', style);
      expect(span.children, isNull);
      expect(span.text, 'nice match punk');
    });
  });
}
