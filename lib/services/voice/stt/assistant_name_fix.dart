/// Whisper writes the assistant's name the way the common first name is
/// spelled: "Hey Noah, how are you?". The app is Noa, so every transcript
/// spells it that way before it is shown or sent.
abstract final class AssistantNameFix {
  static final RegExp _noah = RegExp(r'\bnoah\b', caseSensitive: false);

  /// [text] with "Noah" written as "Noa" (case kept: NOAH → NOA,
  /// "Noah's" → "Noa's").
  static String apply(String text) {
    return text.replaceAllMapped(_noah, (m) {
      final word = m[0]!;
      if (word == word.toUpperCase()) {
        return 'NOA';
      }
      return word[0] == 'N' ? 'Noa' : 'noa';
    });
  }
}
