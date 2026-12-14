/// Hardcoded value strings used as defaults in node configs.
/// Centralised so changing a default propagates everywhere.
class NodeConfigValues {
  NodeConfigValues._();

  // Device categories
  static const String categoryDisplay = 'display';
  static const String categoryCamera = 'camera';
  static const String categoryMicrophone = 'microphone';
  static const String categoryImu = 'imu';

  // Display
  static const String displayShowText = 'showText';

  // Camera
  static const String cameraCapture = 'capture';

  // Audio
  static const String audioRecord = 'record';

  /// Default Halo mic record length (seconds) for deviceControl microphone nodes.
  static const String defaultRecordDurationSeconds = '8';
  static const int defaultRecordDurationSecondsInt = 8;

  /// Longest Halo mic recording a mini-app step takes. 30 s of 16 kHz WAV is
  /// about 1.3 MB as base64, well inside the cloud step's request limit.
  static const int maxRecordDurationSeconds = 30;

  // IMU
  static const String imuGetRaw = 'getRaw';

  // HTTP
  static const String httpGet = 'GET';
  static const String httpPost = 'POST';
  static const String responseJson = 'json';
  static const String apiResponseSaveAs = 'apiResponse';
  static const String httpHeaderContentType = 'Content-Type';
  static const String httpHeaderContentTypeJson = 'application/json';

  /// Default public header for HTTP API / n8n (required at runtime for n8n).
  static Map<String, String> get httpDefaultHeaders => {
    httpHeaderContentType: httpHeaderContentTypeJson,
  };

  // Openclaw
  static const String openclawDefaultName = 'Noa';
  static const String openclawDefaultWakeMode = 'now';
  static const String openclawResultSaveAs = 'openclawResult';

  // noa_ai
  static const String noaResultKey = 'noaResult';

  // STT
  static const String defaultLanguage = 'en';

  // AI
  static const String defaultAiModel = 'gpt-5-nano';

  // Node execution error policies (config[onError])
  static const String errorPolicyThrow = 'throw';
  static const String errorPolicyContinue = 'continue';
  static const String errorPolicyStop = 'stop';
}

/// For AI Suggestion Handling
enum SuggestionType {
  creation, // Create new nodes or connections
  modification, // Modify existing nodes
  connection, // Add/modify connections between nodes
  removal, // Remove nodes or connections
}

/// Priority levels for suggestions that affect visual styling
enum SuggestionPriority {
  low, // Subtle styling
  normal, // Standard styling
  high, // Emphasized styling
  urgent, // High-contrast, attention-grabbing styling
}
