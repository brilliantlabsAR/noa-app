/// On-device speech languages (speech recognition + Noa's voice).
///
/// Every language has an on-device voice ([TtsEngine]: Phonon for English,
/// Pocket TTS for the rest) on iOS and Android.
enum VoiceLanguage {
  english('english', 'en', 'English'),
  french('french', 'fr', 'French'),
  german('german', 'de', 'German'),
  italian('italian', 'it', 'Italian'),
  spanish('spanish', 'es', 'Spanish'),
  portuguese('portuguese', 'pt', 'Portuguese'),
  dutch('dutch', 'nl', 'Dutch'),
  japanese('japanese', 'ja', 'Japanese'),
  korean('korean', 'ko', 'Korean'),
  chinese('chinese', 'zh', 'Chinese'),
  hindi('hindi', 'hi', 'Hindi'),
  polish('polish', 'pl', 'Polish'),
  turkish('turkish', 'tr', 'Turkish'),
  greek('greek', 'el', 'Greek'),
  russian('russian', 'ru', 'Russian');

  const VoiceLanguage(this.ttsToken, this.whisperCode, this.displayName);

  /// Saved setting value.
  final String ttsToken;

  /// BCP-47 code passed to Whisper `config['language']`.
  final String whisperCode;

  /// Human-readable label shown in the UI.
  final String displayName;

  /// Languages offered in Settings.
  static List<VoiceLanguage> get available => values;

  /// A language code from a MiniApp config ("ES", "pt-br") as one of these
  /// languages, or null when speech-to-text does not offer it.
  static VoiceLanguage? fromCode(String? code) {
    final base = (code ?? '').trim().toLowerCase().split(RegExp('[-_]')).first;
    for (final lang in values) {
      if (lang.whisperCode == base) {
        return lang;
      }
    }
    return null;
  }

  static VoiceLanguage? fromTtsToken(String? token) {
    if (token == null || token.isEmpty) {
      return null;
    }
    for (final lang in values) {
      if (lang.ttsToken == token) {
        return lang;
      }
    }
    return null;
  }

  /// The saved [token], or [defaultLanguage] when nothing is saved or the
  /// saved language is no longer offered (Urdu, dropped with NeuTTS).
  static VoiceLanguage fromSaved(String? token) {
    final lang = fromTtsToken(token);
    if (lang == null) {
      return defaultLanguage;
    }
    return lang;
  }

  /// Default when nothing is persisted.
  static VoiceLanguage get defaultLanguage => english;
}
