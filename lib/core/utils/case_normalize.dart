/// Lightweight identifier normalization for API payloads.
abstract final class CaseNormalize {
  CaseNormalize._();

  /// Legacy / deprecated types folded into the 3 primary cloud AI nodes.
  static const Map<String, String> consolidatedCloudAiTypes = {
    'aiText': 'noaAi',
    'aiHandleText': 'noaAi',
    'aiTranslate': 'noaAi',
    'aiTool': 'noaAi',
    'aiHandleTool': 'noaAi',
    'aiImage': 'aiImageEdit',
    'aiHandleImage': 'aiImageEdit',
    'aiHandleMultimodal': 'noaAi',
  };

  /// Infrastructure / editor legacy names → catalog ids.
  static const Map<String, String> legacyTypeAliases = {
    'externalApi': 'httpApi',
    'frameDisplay': 'deviceControl',
    'frame_display': 'deviceControl',
    'api': 'httpApi',
    'textToSpeech': 'tts',
    'text_to_speech': 'tts',
    'whisperStt': 'stt',
    'whisper_stt': 'stt',
    'transcribe': 'stt',
  };

  /// CamelCase type before consolidation (for config migration).
  static String preConsolidationType(String? value) {
    return snakeToCamel(value);
  }

  /// Normalizes a node type id: snake_case → camelCase → legacy → consolidated AI.
  static String normalizeNodeType(String? value) {
    final camel = snakeToCamel(value);
    if (camel.isEmpty) {
      return '';
    }
    final legacy = legacyTypeAliases[camel] ?? camel;
    return consolidatedCloudAiTypes[legacy] ?? legacy;
  }

  /// Converts `snake_case` to `camelCase`. Values without `_` pass through.
  static String snakeToCamel(String? value) {
    if (value == null) {
      return '';
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty || !trimmed.contains('_')) {
      return trimmed;
    }

    final parts = trimmed.split('_').where((part) => part.isNotEmpty).toList();
    if (parts.isEmpty) {
      return '';
    }

    final buffer = StringBuffer(parts.first.toLowerCase());
    for (var i = 1; i < parts.length; i++) {
      final part = parts[i].toLowerCase();
      if (part.isEmpty) {
        continue;
      }
      buffer
        ..write(part[0].toUpperCase())
        ..write(part.length > 1 ? part.substring(1) : '');
    }
    return buffer.toString();
  }

  /// Primary cloud AI nodes (execute via backend).
  static const Set<String> primaryCloudAiTypes = {'noaAi', 'aiImageEdit'};

  /// Speech / audio nodes that always run on-device.
  static const Set<String> onDeviceSpeechTypes = {'tts', 'stt'};

  static bool isPrimaryCloudAi(String type) =>
      primaryCloudAiTypes.contains(normalizeNodeType(type));

  static bool isOnDeviceSpeech(String type) =>
      onDeviceSpeechTypes.contains(normalizeNodeType(type));

  /// Vision nodes that always run on-device (local VLM caption).
  static const Set<String> onDeviceVisionTypes = {'caption'};

  static bool isOnDeviceVision(String type) =>
      onDeviceVisionTypes.contains(normalizeNodeType(type));
}
