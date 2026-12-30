/// Canonical config field name strings.
///
/// Use these instead of hardcoded string literals in schema field lists,
/// executor config reads, and guided builder resolvers.
class NodeFieldKeys {
  NodeFieldKeys._();

  // Shared / common
  static const String saveAs = 'saveAs';
  static const String inputPath = 'inputPath';
  static const String textInputPath = 'textInputPath';
  static const String imageInputPath = 'imageInputPath';
  static const String audioInputPath = 'audioInputPath';
  static const String audioKey = 'audioKey';

  // Device — common
  static const String category = 'category';

  // Device — display
  static const String displayAction = 'displayAction';
  static const String text = 'text';
  static const String duration = 'duration';
  static const String emoji = 'emoji';
  static const String color = 'color';

  // Device — camera
  static const String cameraAction = 'cameraAction';
  static const String captureFormat = 'captureFormat';
  static const String quality = 'quality';

  // Device — microphone
  static const String audioAction = 'audioAction';
  static const String recordDuration = 'recordDuration';
  static const String returnAudioBytes = 'returnAudioBytes';

  // Device — IMU
  static const String imuAction = 'imuAction';

  // Teleprompter
  static const String follow = 'follow';
  static const String wpm = 'wpm';
  static const String fontSize = 'fontSize';
  static const String rows = 'rows';
  static const String endAction = 'endAction';

  // Live Captions / Live Translator (also fontSize, rows, endAction, language)
  static const String idleSeconds = 'idleSeconds';
  static const String targetLanguage = 'targetLanguage';
  static const String showOriginal = 'showOriginal';
  static const String engine = 'engine';

  // HTTP
  static const String method = 'method';
  static const String url = 'url';
  static const String headers = 'headers';
  static const String body = 'body';
  static const String timeout = 'timeout';
  static const String timeoutMs = 'timeoutMs';
  static const String responseType = 'responseType';

  /// HTTP / n8n: upload the newest earlier photo / recording with a
  /// POST, PUT or PATCH. Unset means on (older apps); new steps start off.
  static const String attachImage = 'attachImage';
  static const String attachAudio = 'attachAudio';

  // Openclaw
  static const String token = 'token';
  static const String message = 'message';
  static const String name = 'name';
  static const String wakeMode = 'wakeMode';

  // AI — shared
  static const String model = 'model';
  static const String prompt = 'prompt';

  /// Generate Image / Noa AI: the backend sends the user's avatar ahead of
  /// any wired photo. Read only from the saved node config; unset means off.
  static const String useAvatar = 'useAvatar';

  // AI — text
  static const String systemPrompt = 'systemPrompt';
  static const String userPrompt = 'userPrompt';
  static const String allowedTools = 'allowedTools';
  static const String toolParams = 'toolParams';
  static const String temperature = 'temperature';
  static const String maxTokens = 'maxTokens';

  // AI — image
  static const String imageKey = 'imageKey';
  static const String resolution = 'resolution';
  static const String style = 'style';

  // AI — translate
  static const String targetLang = 'targetLang';
  static const String sourceLang = 'sourceLang';
  static const String textKey = 'textKey';
  static const String language = 'language';
  static const String sourceLanguage = 'sourceLanguage';
  static const String context = 'context';

  // Query text (shared by cloud AI nodes)
  static const String query = 'query';

  // Save file
  static const String fileName = 'fileName';
  static const String directory = 'directory';
  static const String format = 'format';
  static const String operation = 'operation';

  // Port name keys (FL Nodes data port ids — not config field keys)
  static const String portValue = 'value';
  static const String portResult = 'result';
  static const String portNext = 'next';

  // noa_ai
  static const String saveAsNoaResult = 'noaResult';

  // Execution / context
  static const String onError = 'onError';
  static const String contextVarsSend = 'contextVarsSend';

  // Incoming webhook trigger (binding created in editor UI)
  static const String webhookUrl = 'webhookUrl';
  static const String webhookId = 'webhookId';
  static const String apiKeyId = 'apiKeyId';

  // Display extras
  static const String richText = 'richText';
}
