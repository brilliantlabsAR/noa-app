/// A Teleprompter text as Halo can draw it, plus the word list the phone
/// and the Lua view both index.
///
/// Halo's Dogica font has printable ASCII only, so curly quotes, dashes and
/// common Latin accents are folded to ASCII and anything else is dropped.
/// [text] is the words joined by single spaces: Lua splits it on spaces, so
/// word `i` here is word `i + 1` on the glass.
class TeleprompterScript {
  TeleprompterScript._(this.text, this.words, this.keys);

  factory TeleprompterScript.parse(
    String raw, {
    int maxWords = defaultMaxWords,
  }) {
    final folded = asciiFold(raw);
    final words = folded
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(maxWords)
        .toList(growable: false);
    final keys = words.map(matchKey).toList(growable: false);
    return TeleprompterScript._(words.join(' '), words, keys);
  }

  /// Lua keeps every word in memory; paging comes before longer scripts.
  static const int defaultMaxWords = 600;

  final String text;

  /// Words as shown on the glass.
  final List<String> words;

  /// [matchKey] of each word; empty for punctuation-only words ("-", "...").
  final List<String> keys;

  int get length => words.length;

  bool get isEmpty => words.isEmpty;

  /// Lower-case letters and digits only: the form speech-to-text output and
  /// script words are compared in.
  static String matchKey(String word) {
    return word.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  }

  static const Map<String, String> _fold = {
    '\u2018': "'",
    '\u2019': "'",
    '\u201A': "'",
    '\u201B': "'",
    '\u2032': "'",
    '\u201C': '"',
    '\u201D': '"',
    '\u201E': '"',
    '\u2033': '"',
    '\u2013': '-',
    '\u2014': '-',
    '\u2015': '-',
    '\u2212': '-',
    '\u2026': '...',
    '\u00A0': ' ',
    '\u2009': ' ',
    '\u200A': ' ',
    '\u202F': ' ',
    '\u00E0': 'a',
    '\u00E1': 'a',
    '\u00E2': 'a',
    '\u00E3': 'a',
    '\u00E4': 'a',
    '\u00E5': 'a',
    '\u00E7': 'c',
    '\u00E8': 'e',
    '\u00E9': 'e',
    '\u00EA': 'e',
    '\u00EB': 'e',
    '\u00EC': 'i',
    '\u00ED': 'i',
    '\u00EE': 'i',
    '\u00EF': 'i',
    '\u00F1': 'n',
    '\u00F2': 'o',
    '\u00F3': 'o',
    '\u00F4': 'o',
    '\u00F5': 'o',
    '\u00F6': 'o',
    '\u00F9': 'u',
    '\u00FA': 'u',
    '\u00FB': 'u',
    '\u00FC': 'u',
    '\u00FD': 'y',
    '\u00FF': 'y',
    '\u00DF': 'ss',
    '\u00C0': 'A',
    '\u00C1': 'A',
    '\u00C2': 'A',
    '\u00C3': 'A',
    '\u00C4': 'A',
    '\u00C5': 'A',
    '\u00C7': 'C',
    '\u00C8': 'E',
    '\u00C9': 'E',
    '\u00CA': 'E',
    '\u00CB': 'E',
    '\u00CC': 'I',
    '\u00CD': 'I',
    '\u00CE': 'I',
    '\u00CF': 'I',
    '\u00D1': 'N',
    '\u00D2': 'O',
    '\u00D3': 'O',
    '\u00D4': 'O',
    '\u00D5': 'O',
    '\u00D6': 'O',
    '\u00D9': 'U',
    '\u00DA': 'U',
    '\u00DB': 'U',
    '\u00DC': 'U',
    '\u00DD': 'Y',
  };

  /// Printable ASCII; whitespace of any kind becomes a space.
  static String asciiFold(String raw) {
    final out = StringBuffer();
    for (final rune in raw.runes) {
      final ch = String.fromCharCode(rune);
      if (rune >= 0x20 && rune <= 0x7E) {
        out.write(ch);
        continue;
      }
      if (rune == 0x09 || rune == 0x0A || rune == 0x0D) {
        out.write(' ');
        continue;
      }
      final mapped = _fold[ch];
      if (mapped != null) {
        out.write(mapped);
      }
    }
    return out.toString();
  }
}
