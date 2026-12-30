import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_config_values.dart';
import 'package:noa/core/constants/node_type_ids.dart';

/// Base configuration class for all nodes.
abstract class NodeConfig {
  /// Required fields that must be present
  List<String> get requiredFields;

  /// Optional fields that may be present
  List<String> get optionalFields;

  /// Default values for optional fields
  Map<String, dynamic> get defaultValues;

  /// Field type definitions for validation
  Map<String, Type> get fieldTypes;

  /// All valid fields (required + optional)
  List<String> get allFields => [...requiredFields, ...optionalFields];

  /// Validation constraints for fields
  Map<String, List<ValidationConstraint>> get validationConstraints;
}

/// Base class for all field-level validation constraints.
abstract class ValidationConstraint {
  String get errorMessage;
  bool validate(dynamic value);
}

/// Range validation for numeric values
class RangeConstraint extends ValidationConstraint {
  final num? min;
  final num? max;

  RangeConstraint({this.min, this.max});

  @override
  String get errorMessage =>
      'Value must be between ${min ?? 'any'} and ${max ?? 'any'}';

  @override
  bool validate(dynamic value) {
    if (value is! num) {
      return false;
    }
    if (min != null && value < min!) {
      return false;
    }
    if (max != null && value > max!) {
      return false;
    }
    return true;
  }
}

/// Length validation for strings
class LengthConstraint extends ValidationConstraint {
  final int? min;
  final int? max;

  LengthConstraint({this.min, this.max});

  @override
  String get errorMessage =>
      'Length must be between ${min ?? 0} and ${max ?? 'unlimited'} characters';

  @override
  bool validate(dynamic value) {
    if (value is! String) {
      return false;
    }
    if (min != null && value.length < min!) {
      return false;
    }
    if (max != null && value.length > max!) {
      return false;
    }
    return true;
  }
}

/// URL validation
class UrlConstraint extends ValidationConstraint {
  @override
  String get errorMessage => 'Must be a valid URL';

  @override
  bool validate(dynamic value) {
    if (value is! String || value.trim().isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(value.trim());
    if (uri == null) {
      return false;
    }
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}

/// Enum validation — ensures a string value is one of the allowed enum values.
class EnumConstraint extends ValidationConstraint {
  final List<String> validValues;

  EnumConstraint(List<Enum> enumValues)
    : validValues = enumValues
          .map((e) => (e as dynamic).value as String)
          .toList();

  @override
  String get errorMessage => 'Must be one of: ${validValues.join(', ')}';

  @override
  bool validate(dynamic value) {
    if (value is! String) {
      return false;
    }
    return validValues.contains(value);
  }
}

// ── Individual Node Configurations ────────────────────────────────────────────

/// Configuration for device control nodes
class DeviceControlNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['category'];

  @override
  List<String> get optionalFields => [
    'displayAction',
    'text',
    // textInputPath replaces richText for pipeline-driven display.
    // imageInputPath allows passing upstream image bytes to the display.
    'textInputPath',
    'imageInputPath',
    'duration',
    'cameraAction',
    'captureFormat',
    'quality',
    'audioAction',
    'recordDuration',
    'returnAudioBytes',
    // IMU-specific: get_raw or detect_gesture
    'imuAction',
  ];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {
    'category': String,
    'displayAction': String,
    'text': String,
    'textInputPath': String,
    'imageInputPath': String,
    // duration/recordDuration/quality are entered as text → stored as String.
    // The executor coerces to int at runtime.
    'duration': String,
    'quality': String,
    'cameraAction': String,
    'captureFormat': String,
    'audioAction': String,
    'recordDuration': String,
    'returnAudioBytes': bool,
    'imuAction': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'category': [EnumConstraint(DeviceCategory.values)],
    'displayAction': [EnumConstraint(DisplayAction.values)],
    'cameraAction': [EnumConstraint(CameraAction.values)],
    'captureFormat': [EnumConstraint(CaptureFormat.values)],
    'quality': [EnumConstraint(CameraQuality.values)],
    'audioAction': [EnumConstraint(AudioAction.values)],
    // imuAction: plain strings ('get_raw', 'detect_gesture') — no enum yet.
  };
}

/// Configuration for HTTP API nodes
class HttpApiNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['method', 'url', 'saveAs'];

  @override
  List<String> get optionalFields => [
    'headers',
    'body',
    'timeout',
    'timeoutMs',
    'responseType',
    'attachImage',
    'attachAudio',
  ];

  // attachImage / attachAudio have no default here: unset means off, so a
  // photo or recording is only sent when the step's switch says so.
  @override
  Map<String, dynamic> get defaultValues => {
    'method': 'GET',
    'responseType': 'json',
    'saveAs': NodeConfigValues.apiResponseSaveAs,
    'headers': Map<String, String>.from(NodeConfigValues.httpDefaultHeaders),
  };

  @override
  Map<String, Type> get fieldTypes => {
    'method': String,
    'url': String,
    'headers': Map,
    'body': dynamic,
    'timeout': int,
    'timeoutMs': int,
    'responseType': String,
    'saveAs': String,
    'attachImage': bool,
    'attachAudio': bool,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'method': [EnumConstraint(HttpMethod.values)],
    'url': [UrlConstraint()],
    'timeout': [RangeConstraint(min: 0)],
    'timeoutMs': [RangeConstraint(min: 0)],
    'responseType': [EnumConstraint(ResponseType.values)],
  };
}

/// Configuration for n8n webhooks (inherits HTTP API)
class N8nNodeConfig extends HttpApiNodeConfig {
  @override
  Map<String, dynamic> get defaultValues => {
    'method': 'POST',
    'responseType': 'json',
    'saveAs': NodeConfigValues.apiResponseSaveAs,
    'headers': Map<String, String>.from(NodeConfigValues.httpDefaultHeaders),
  };
}

/// Configuration for Openclaw nodes
class OpenclawNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['url', 'token', 'saveAs'];

  @override
  List<String> get optionalFields => ['message', 'name', 'wakeMode'];

  @override
  Map<String, dynamic> get defaultValues => {
    'name': NodeConfigValues.openclawDefaultName,
    'wakeMode': NodeConfigValues.openclawDefaultWakeMode,
    'saveAs': NodeConfigValues.openclawResultSaveAs,
  };

  @override
  Map<String, Type> get fieldTypes => {
    'url': String,
    'token': String,
    'message': String,
    'name': String,
    'wakeMode': String,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Configuration for AI text nodes
class AiTextNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => [
    'prompt',
    'model',
    'maxTokens',
    'temperature',
    'saveAs',
  ];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {
    'prompt': String,
    'model': String,
    'maxTokens': int,
    'temperature': double,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'maxTokens': [RangeConstraint(min: 1)],
    'temperature': [RangeConstraint(min: 0.0, max: 2.0)],
  };
}

/// Configuration for AI image nodes
class AiImageNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => ['prompt', 'model', 'detail', 'saveAs'];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {
    'prompt': String,
    'model': String,
    'detail': String,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'detail': [EnumConstraint(ImageDetail.values)],
  };
}

/// Configuration for AI translate nodes
class AiTranslateNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['targetLang'];

  @override
  List<String> get optionalFields => ['textKey', 'sourceLang', 'saveAs'];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {
    'targetLang': String,
    'textKey': String,
    'sourceLang': String,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'targetLang': [LengthConstraint(min: 2, max: 10)],
    'sourceLang': [LengthConstraint(min: 2, max: 10)],
  };
}

/// Configuration for AI tool nodes
class AiToolNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => ['toolName', 'toolParams', 'saveAs'];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {
    'toolName': String,
    'toolParams': Map,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'toolName': [EnumConstraint(UtilityToolName.values)],
  };
}

/// Configuration for save_file nodes
class SaveFileNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['fileName'];

  @override
  List<String> get optionalFields => ['inputPath', 'saveAs', 'format'];

  @override
  Map<String, dynamic> get defaultValues => {
    'fileName': 'output',
    'saveAs': 'fileInfo',
    'format': 'bytes',
    'operation': 'saveFile',
  };

  @override
  Map<String, Type> get fieldTypes => {
    'inputPath': String,
    'fileName': String,
    'saveAs': String,
    'format': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'format': [EnumConstraint(FileFormat.values)],
  };
}

/// Configuration for Pick File nodes (phone picker on every run).
class PickFileNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['fileKind'];

  @override
  List<String> get optionalFields => ['prompt'];

  @override
  Map<String, dynamic> get defaultValues => {
    'fileKind': PickFileKind.image.value,
  };

  @override
  Map<String, Type> get fieldTypes => {'fileKind': String, 'prompt': String};

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    'fileKind': [EnumConstraint(PickFileKind.values)],
  };
}

/// Configuration for Live Captions nodes. The editor's Live Captions section
/// owns every field; the executor clamps them.
class LiveCaptionsNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => [
    NodeFieldKeys.language,
    NodeFieldKeys.fontSize,
    NodeFieldKeys.rows,
    NodeFieldKeys.idleSeconds,
    NodeFieldKeys.endAction,
  ];

  @override
  Map<String, dynamic> get defaultValues => {
    NodeFieldKeys.language: 'auto',
    NodeFieldKeys.fontSize: 16,
    NodeFieldKeys.rows: 3,
    NodeFieldKeys.idleSeconds: 120,
    NodeFieldKeys.endAction: TeleprompterEnd.clear.value,
  };

  @override
  Map<String, Type> get fieldTypes => {
    NodeFieldKeys.language: String,
    NodeFieldKeys.fontSize: int,
    NodeFieldKeys.rows: int,
    NodeFieldKeys.idleSeconds: int,
    NodeFieldKeys.endAction: String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    NodeFieldKeys.fontSize: [RangeConstraint(min: 8, max: 32)],
    NodeFieldKeys.rows: [RangeConstraint(min: 2, max: 8)],
    NodeFieldKeys.idleSeconds: [RangeConstraint(min: 30, max: 600)],
    NodeFieldKeys.endAction: [EnumConstraint(TeleprompterEnd.values)],
  };
}

/// Configuration for Live Translator nodes: Live Captions plus the
/// translation fields.
class LiveTranslatorNodeConfig extends LiveCaptionsNodeConfig {
  @override
  List<String> get optionalFields => [
    ...super.optionalFields.where((f) => f != NodeFieldKeys.language),
    NodeFieldKeys.sourceLanguage,
    NodeFieldKeys.targetLanguage,
    NodeFieldKeys.showOriginal,
    NodeFieldKeys.engine,
  ];

  @override
  Map<String, dynamic> get defaultValues => {
    ...super.defaultValues..remove(NodeFieldKeys.language),
    NodeFieldKeys.sourceLanguage: 'auto',
    NodeFieldKeys.showOriginal: false,
    NodeFieldKeys.engine: TranslationEngine.auto.value,
  };

  @override
  Map<String, Type> get fieldTypes => {
    ...super.fieldTypes..remove(NodeFieldKeys.language),
    NodeFieldKeys.sourceLanguage: String,
    NodeFieldKeys.targetLanguage: String,
    NodeFieldKeys.showOriginal: bool,
    NodeFieldKeys.engine: String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    ...super.validationConstraints,
    NodeFieldKeys.engine: [EnumConstraint(TranslationEngine.values)],
  };
}

/// Configuration for Teleprompter nodes. The editor's Teleprompter section
/// owns follow / wpm / fontSize / rows / endAction; the executor clamps them.
class TeleprompterNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => [
    NodeFieldKeys.text,
    NodeFieldKeys.textInputPath,
    NodeFieldKeys.follow,
    NodeFieldKeys.wpm,
    NodeFieldKeys.fontSize,
    NodeFieldKeys.rows,
    NodeFieldKeys.endAction,
  ];

  @override
  Map<String, dynamic> get defaultValues => {
    NodeFieldKeys.follow: TeleprompterMode.voice.value,
    NodeFieldKeys.wpm: 140,
    NodeFieldKeys.fontSize: 16,
    NodeFieldKeys.rows: 4,
    NodeFieldKeys.endAction: TeleprompterEnd.clear.value,
  };

  @override
  Map<String, Type> get fieldTypes => {
    NodeFieldKeys.text: String,
    NodeFieldKeys.textInputPath: String,
    NodeFieldKeys.follow: String,
    NodeFieldKeys.wpm: int,
    NodeFieldKeys.fontSize: int,
    NodeFieldKeys.rows: int,
    NodeFieldKeys.endAction: String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {
    NodeFieldKeys.follow: [EnumConstraint(TeleprompterMode.values)],
    NodeFieldKeys.wpm: [RangeConstraint(min: 60, max: 240)],
    NodeFieldKeys.fontSize: [RangeConstraint(min: 8, max: 32)],
    NodeFieldKeys.rows: [RangeConstraint(min: 2, max: 8)],
    NodeFieldKeys.endAction: [EnumConstraint(TeleprompterEnd.values)],
  };
}

/// Configuration for AI image edit nodes
class AiImageEditNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => [
    'prompt',
    'imageInputPath',
    'useAvatar',
    'saveAs',
  ];

  // useAvatar has no default on purpose: unset means off, so older apps are
  // unchanged.
  @override
  Map<String, dynamic> get defaultValues => {
    'prompt': 'Edit this image to...',
    'saveAs': 'imageBytes',
  };

  @override
  Map<String, Type> get fieldTypes => {
    'prompt': String,
    'imageInputPath': String,
    'useAvatar': bool,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Configuration for Play Media nodes
class PlayMediaNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => [
    'imageInputPath',
    'audioInputPath',
    'inputPath',
    'saveAs',
  ];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {
    'imageInputPath': String,
    'audioInputPath': String,
    'inputPath': String,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Configuration for Noa AI nodes
class NoaAiNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => [
    'prompt',
    'imageInputPath',
    'audioInputPath',
    'useAvatar',
    'saveAs',
  ];

  // useAvatar has no default on purpose: unset means off.
  @override
  Map<String, dynamic> get defaultValues => {
    'prompt': 'What do you see and hear?',
    'saveAs': 'noaResult',
  };

  @override
  Map<String, Type> get fieldTypes => {
    'prompt': String,
    'imageInputPath': String,
    'audioInputPath': String,
    'useAvatar': bool,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Configuration for TTS (Text-to-Speech) nodes.
///
/// Either [textInputPath] (upstream text source) or typed [text] is enough.
/// Runtime prefers [textInputPath] when both are set.
class TtsNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => [];

  @override
  List<String> get optionalFields => ['textInputPath', 'text'];

  @override
  Map<String, dynamic> get defaultValues => {};

  @override
  Map<String, Type> get fieldTypes => {'text': String, 'textInputPath': String};

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Configuration for STT (Speech-to-Text) nodes
class SttNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['audioInputPath'];

  @override
  List<String> get optionalFields => ['language', 'saveAs'];

  @override
  Map<String, dynamic> get defaultValues => {'language': 'en'};

  @override
  Map<String, Type> get fieldTypes => {
    'audioInputPath': String,
    'language': String,
    'saveAs': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Configuration for Caption (image → text via the on-device VLM) nodes.
/// Prompt the Describe Image step uses when the user leaves theirs empty.
/// Shorter than the ambient caption prompt: a mini app shows or speaks it.
abstract final class CaptionNodeDefaults {
  CaptionNodeDefaults._();

  static const String prompt =
      'Describe what is in this image in two or three short sentences. '
      'Mention the main objects, any people (without identifying them), '
      'and any text you can read.';
}

class CaptionNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['imageInputPath'];

  @override
  List<String> get optionalFields => ['saveAs', 'prompt'];

  @override
  Map<String, dynamic> get defaultValues => {'saveAs': 'caption'};

  @override
  Map<String, Type> get fieldTypes => {
    'imageInputPath': String,
    'saveAs': String,
    'prompt': String,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

/// Incoming webhook trigger — binding URL is created in the editor UI.
class WebhookTriggerNodeConfig extends NodeConfig {
  @override
  List<String> get requiredFields => ['webhookUrl'];

  @override
  List<String> get optionalFields => ['saveAs', 'webhookId', 'apiKeyId'];

  @override
  Map<String, dynamic> get defaultValues => {'saveAs': 'webhookPayload'};

  @override
  Map<String, Type> get fieldTypes => {
    'webhookUrl': String,
    'saveAs': String,
    'webhookId': String,
    'apiKeyId': int,
  };

  @override
  Map<String, List<ValidationConstraint>> get validationConstraints => {};
}

// ── Registry & Factory ─────────────────────────────────────────────────────

/// Configuration registry for all node types.
class NodeConfigRegistry {
  static Map<String, NodeConfig> get _configs => {
    NodeTypeIds.deviceControl: DeviceControlNodeConfig(),
    NodeTypeIds.httpApi: HttpApiNodeConfig(),
    NodeTypeIds.n8n: N8nNodeConfig(),
    NodeTypeIds.openclaw: OpenclawNodeConfig(),
    NodeTypeIds.aiText: AiTextNodeConfig(),
    NodeTypeIds.aiImage: AiImageNodeConfig(),
    NodeTypeIds.aiTranslate: AiTranslateNodeConfig(),
    NodeTypeIds.aiTool: AiToolNodeConfig(),
    NodeTypeIds.saveFile: SaveFileNodeConfig(),
    NodeTypeIds.pickFile: PickFileNodeConfig(),
    NodeTypeIds.teleprompter: TeleprompterNodeConfig(),
    NodeTypeIds.liveCaptions: LiveCaptionsNodeConfig(),
    NodeTypeIds.liveTranslator: LiveTranslatorNodeConfig(),
    NodeTypeIds.noaAi: NoaAiNodeConfig(),
    NodeTypeIds.aiImageEdit: AiImageEditNodeConfig(),
    NodeTypeIds.playMedia: PlayMediaNodeConfig(),
    NodeTypeIds.tts: TtsNodeConfig(),
    NodeTypeIds.stt: SttNodeConfig(),
    NodeTypeIds.caption: CaptionNodeConfig(),
    NodeTypeIds.webhookTrigger: WebhookTriggerNodeConfig(),
  };

  static NodeConfig? getConfig(String nodeType) => _configs[nodeType];
  static List<String> get availableTypes => _configs.keys.toList();
  static bool isSupported(String nodeType) => _configs.containsKey(nodeType);
}

/// Validation result for node configuration
class NodeValidationResult {
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;
  final Map<String, dynamic>? normalizedConfig;

  const NodeValidationResult({
    required this.isValid,
    required this.errors,
    required this.warnings,
    this.normalizedConfig,
  });

  factory NodeValidationResult.success(Map<String, dynamic> config) {
    return NodeValidationResult(
      isValid: true,
      errors: [],
      warnings: [],
      normalizedConfig: config,
    );
  }

  factory NodeValidationResult.failure(
    List<String> errors, [
    List<String>? warnings,
    Map<String, dynamic>? normalizedConfig,
  ]) {
    return NodeValidationResult(
      isValid: false,
      errors: errors,
      warnings: warnings ?? [],
      normalizedConfig: normalizedConfig,
    );
  }

  Map<String, dynamic> toJson() => {
    'isValid': isValid,
    'errors': errors,
    'warnings': warnings,
    'normalizedConfig': normalizedConfig,
  };
}

/// Factory for creating default node configurations
class NodeConfigFactory {
  static Map<String, dynamic> createDefault(
    String nodeType, [
    Map<String, dynamic>? overrides,
  ]) {
    final config = NodeConfigRegistry.getConfig(nodeType);
    if (config == null) {
      throw ArgumentError('Unsupported node type: $nodeType');
    }
    final result = <String, dynamic>{};
    result.addAll(config.defaultValues);
    if (overrides != null) {
      result.addAll(overrides);
    }
    return result;
  }

  static Map<String, dynamic> createComplete(
    String nodeType, [
    Map<String, dynamic>? values,
  ]) {
    final config = NodeConfigRegistry.getConfig(nodeType);
    if (config == null) {
      throw ArgumentError('Unsupported node type: $nodeType');
    }
    final result = createDefault(nodeType, values);
    for (final field in config.requiredFields) {
      if (!result.containsKey(field) || result[field] == null) {
        result[field] = _defaultForType(config.fieldTypes[field] ?? String);
      }
    }
    return result;
  }

  static dynamic _defaultForType(Type type) {
    if (type == String) return '';
    if (type == int) return 0;
    if (type == double) return 0.0;
    if (type == bool) return false;
    if (type == Map) return <String, dynamic>{};
    if (type == List) return <dynamic>[];
    return null;
  }
}
