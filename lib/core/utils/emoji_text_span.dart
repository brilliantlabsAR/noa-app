import 'package:flutter/painting.dart';

/// Emoji in chat bubbles drawn a little larger than the pixel font, which
/// makes them look tiny at the same font size.
abstract final class EmojiTextSpan {
  EmojiTextSpan._();

  /// One emoji: a pictograph with its variation / skin-tone marks and any
  /// zero-width-joined parts (👨‍👩‍👧), or a two-letter flag (🇮🇳).
  static final RegExp _emoji = RegExp(
    // The lint checks without `unicode: true`, so \p{…} looks invalid to it.
    // ignore: valid_regexps
    r'(?:\p{Regional_Indicator}{2}|\p{Extended_Pictographic}'
    r'[\u{FE0F}\u{FE0E}\p{Emoji_Modifier}\u{20E3}]*'
    r'(?:\u{200D}\p{Extended_Pictographic}[\u{FE0F}\p{Emoji_Modifier}]*)*)',
    unicode: true,
  );

  /// Emoji inside normal text.
  static const double inlineScale = 1.3;

  /// A message of only a few emoji (e.g. "😭") shows them big.
  static const double jumboScale = 2.2;

  /// Most emoji a message can have and still show big.
  static const int jumboMaxCount = 3;

  /// True when [text] is only 1–[jumboMaxCount] emoji (spaces allowed).
  static bool isJumbo(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final count = _emoji.allMatches(trimmed).length;
    if (count == 0 || count > jumboMaxCount) {
      return false;
    }
    return trimmed.replaceAll(_emoji, '').trim().isEmpty;
  }

  /// [text] as spans in [style], with its emoji scaled up: big when the
  /// message is only emoji, a little larger inside text.
  static TextSpan build(String text, TextStyle style) {
    final base = style.fontSize ?? 14;
    if (isJumbo(text)) {
      return TextSpan(
        text: text.trim(),
        style: style.copyWith(fontSize: base * jumboScale, height: 1.1),
      );
    }
    final emojiStyle = style.copyWith(fontSize: base * inlineScale);
    final spans = <TextSpan>[];
    var last = 0;
    for (final m in _emoji.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      spans.add(TextSpan(text: m[0], style: emojiStyle));
      last = m.end;
    }
    if (spans.isEmpty) {
      return TextSpan(text: text, style: style);
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return TextSpan(style: style, children: spans);
  }
}
