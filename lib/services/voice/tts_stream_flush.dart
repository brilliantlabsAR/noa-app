/// When [TtsAudioService.speakStream] may start a TTS infer.
///
/// First complete word starts the first infer; later chunks flush on
/// punctuation or a short word group. Cloud / hybrid never call speakStream.
abstract final class TtsStreamFlush {
  TtsStreamFlush._();

  static final _cutPattern = RegExp(r'[.!?;:,]|\n+');
  static final _whitespace = RegExp(r'\s+');

  /// First infer: one complete word.
  static const int firstMinCompleteWords = 1;

  /// Later infers: enough words that playback can cover the next ~0.5s infer.
  static const int laterMinCompleteWords = 4;

  static const int laterMinChars = 48;

  /// Takes a ready prefix from [pending], or `null` if more text should wait.
  static String? takeReady({
    required StringBuffer pending,
    required bool hasFlushedOnce,
  }) {
    final text = pending.toString();
    if (text.isEmpty) {
      return null;
    }

    var cut = -1;
    for (final match in _cutPattern.allMatches(text)) {
      if (_isInsideNumber(text, match.start)) {
        continue;
      }
      cut = match.end;
    }
    if (cut > 0) {
      return _takePrefix(pending, text, cut);
    }

    // "5 " may be followed by its unit ("in.") — keep them in one infer so
    // the TTS normaliser sees "5 in." and reads inches.
    if (_endsWithNumberWord(text)) {
      return null;
    }
    final words = completeWordCount(text);
    final minWords = hasFlushedOnce
        ? laterMinCompleteWords
        : firstMinCompleteWords;
    if (words >= minWords && endsOnWordBoundary(text)) {
      return _takePrefix(pending, text, text.length);
    }
    if (hasFlushedOnce &&
        text.trim().length >= laterMinChars &&
        endsOnWordBoundary(text)) {
      return _takePrefix(pending, text, text.length);
    }
    return null;
  }

  /// `.` / `,` right after a digit is a decimal or thousands mark ("5.5",
  /// "1,000") when a digit follows — or may be, while it ends the text.
  static bool _isInsideNumber(String text, int index) {
    final mark = text[index];
    if (mark != '.' && mark != ',') {
      return false;
    }
    if (index == 0 || !_isDigit(text.codeUnitAt(index - 1))) {
      return false;
    }
    if (index + 1 >= text.length) {
      return true;
    }
    return _isDigit(text.codeUnitAt(index + 1));
  }

  static bool _endsWithNumberWord(String text) {
    final trimmed = text.trimRight();
    if (trimmed.isEmpty) {
      return false;
    }
    final lastWord = trimmed.split(_whitespace).last;
    return _numberWord.hasMatch(lastWord);
  }

  static final _numberWord = RegExp(r'^[0-9][0-9.,]*$');

  static bool _isDigit(int codeUnit) {
    return codeUnit >= 0x30 && codeUnit <= 0x39;
  }

  static int completeWordCount(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return 0;
    }
    final parts = trimmed.split(_whitespace);
    if (endsOnWordBoundary(text)) {
      return parts.length;
    }
    return parts.length - 1;
  }

  static bool endsOnWordBoundary(String text) {
    if (text.isEmpty) {
      return false;
    }
    final last = text[text.length - 1];
    return last == ' ' || last == '\n' || last == '\t';
  }

  static String _takePrefix(StringBuffer pending, String text, int cut) {
    final prefix = text.substring(0, cut);
    pending
      ..clear()
      ..write(text.substring(cut));
    return prefix;
  }
}
