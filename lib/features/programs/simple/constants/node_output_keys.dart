class NodeOutputKeys {
  NodeOutputKeys._();

  // ── AI / Cloud ────────────────────────────────────────────────────────────
  static const String noaResult = 'noaResult';
  static const String editedImage = 'editedImage';
  static const String translatedText = 'translatedText';
  static const String agentResponse = 'agentResponse';

  // ── HTTP / Webhook ────────────────────────────────────────────────────────
  static const String response = 'response';
  static const String statusCode = 'statusCode';
  static const String webhookPayload = 'webhookPayload';
  static const String payload = 'payload';

  // ── Device / Sensor ───────────────────────────────────────────────────────
  static const String imageBytes = 'imageBytes';
  static const String audioBytes = 'audioBytes';
  static const String imuData = 'imuData';
  static const String displayResult = 'displayResult';

  /// Set on a Show on Glasses result that went to the phone (no Halo):
  /// `shownOn: phone`, with the picture under [shownImage].
  static const String shownOn = 'shownOn';
  static const String shownOnPhone = 'phone';
  static const String shownImage = 'shownImage';

  // ── Speech / Text ─────────────────────────────────────────────────────────
  static const String transcript = 'transcript';

  // ── Vision / Text ─────────────────────────────────────────────────────────
  static const String caption = 'caption';

  // ── Generic / Legacy ──────────────────────────────────────────────────────
  static const String result = 'result';
  static const String loopResult = 'loopResult';
  static const String filteredResult = 'filteredResult';
  static const String mergedResult = 'mergedResult';
  static const String savedPath = 'savedPath';

  // ── Teleprompter ──────────────────────────────────────────────────────────
  static const String wordsRead = 'wordsRead';
  static const String totalWords = 'totalWords';
  static const String completed = 'completed';
  static const String durationMs = 'durationMs';
  static const String wpm = 'wpm';

  // ── Live Captions / Live Translator ───────────────────────────────────────
  static const String wordCount = 'wordCount';
  static const String language = 'language';
  static const String translation = 'translation';
  static const String sentenceCount = 'sentenceCount';
  static const String sourceLanguage = 'sourceLanguage';

  // ── Pick File ─────────────────────────────────────────────────────────────
  static const String fileText = 'fileText';
  static const String fileName = 'fileName';

  // ── Binary output keys ─────────────────────────────────────────────────────
  /// The authoritative set of output keys that carry raw binary data (image or
  /// audio bytes). These keys MUST NEVER be placed into a text-typed config slot
  /// (`textInputPath`, `text`) — doing so causes the executor to stringify
  /// megabytes of pixel/sample data and crash the device with OOM.
  ///
  /// All components that filter slot pickers or validate config should check
  /// against this set rather than maintaining their own copy.
  static const Set<String> binaryOutputKeys = {
    imageBytes, // camera capture, aiImage
    editedImage, // aiImageEdit
    audioBytes, // microphone, stt
  };

  /// Returns true when [key] is a binary output key that must never be
  /// placed into a text slot.
  static bool isBinary(String key) => binaryOutputKeys.contains(key);

  /// Output keys that carry an image / audio. Auto-wire matches slots by these
  /// sets, not by guessing from the key name (`editedImage` has a capital I).
  static const Set<String> imageOutputKeys = {imageBytes, editedImage};
  static const Set<String> audioOutputKeys = {audioBytes};

  static bool isImageKey(String key) =>
      imageOutputKeys.contains(key) || key.toLowerCase().contains('image');

  static bool isAudioKey(String key) =>
      audioOutputKeys.contains(key) || key.toLowerCase().contains('audio');

  // ── Human-readable display labels for slot picker dropdowns ───────────────
  /// Returns the short human-readable label used in the slot dropdown
  /// for a given output key. E.g. `imageBytes` → `'image'`.
  static String labelFor(String key) {
    return switch (key) {
      imageBytes => 'image',
      audioBytes => 'audio',
      noaResult => 'result',
      transcript => 'transcript',
      caption => 'caption',
      response => 'response',
      statusCode => 'status',
      editedImage => 'edited image',
      translatedText => 'translation',
      agentResponse => 'response',
      webhookPayload => 'payload',
      payload => 'payload',
      displayResult => 'result',
      imuData => 'sensor data',
      savedPath => 'saved path',
      fileText => 'file text',
      fileName => 'file name',
      loopResult => 'result',
      filteredResult => 'result',
      mergedResult => 'result',
      result => 'result',
      _ => key,
    };
  }
}
