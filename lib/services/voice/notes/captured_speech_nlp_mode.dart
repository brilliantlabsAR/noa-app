/// Dev Tools GLiNEREL mode for captured speech.
enum CapturedSpeechNlpMode {
  /// No block (builds without GLiNEREL always; others when picked).
  off('off', 'Off'),

  /// Each note line is tagged just before it is sent (up to the time limit).
  immediate('immediate', 'Immediate'),

  /// Note lines are kept on disk, then tagged and sent while the phone is
  /// idle (no note, conversation, voice or Halo audio). Default where GLiNEREL ships.
  later('later', 'Later');

  const CapturedSpeechNlpMode(this.token, this.label);

  /// Saved setting value.
  final String token;

  /// Dev Tools label.
  final String label;

  static CapturedSpeechNlpMode fromToken(String? token) {
    for (final mode in values) {
      if (mode.token == token) {
        return mode;
      }
    }
    return off;
  }
}
