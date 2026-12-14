import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/core/constants/node_config_values.dart';

part 'program_models.freezed.dart';
part 'program_models.g.dart';

// Program node types supported in MVP
enum ProgramNodeType {
  aiCommand, // centralized AI→Frame command block
  frameDisplay, // rich text display (safe path while Lua unverified)
  microphone,
  camera,
  imu,
  externalApi,
  aiHandleText,
  aiHandleImage,
  aiHandleTool,
  aiTranslate,
  transcribe,
  deviceControl,
  aiHandleMultimodal,
  playMedia,
  aiImageEdit,
}

// Simple color representation using ARGB hex (e.g., 0xFF4eaef9)
typedef ArgbColor = int;

@freezed
sealed class CapabilityFlags with _$CapabilityFlags {
  const factory CapabilityFlags({@Default(true) bool luaRichTextOnly}) =
      _CapabilityFlags;

  factory CapabilityFlags.fromJson(Map<String, dynamic> json) =>
      _$CapabilityFlagsFromJson(json);
}

@freezed
sealed class ProgramNode with _$ProgramNode {
  const factory ProgramNode({
    required String id,
    required ProgramNodeType type,
    String? label,
    // Using dynamic config to keep MVP flexible; schemas live in NodeRegistry
    @Default(<String, dynamic>{}) Map<String, dynamic> config,
    // Canvas position (editor only)
    @Default(OffsetJson(0, 0)) OffsetJson position,
  }) = _ProgramNode;

  factory ProgramNode.fromJson(Map<String, dynamic> json) =>
      _$ProgramNodeFromJson(json);
}

// Minimal serializable offset (since dart:ui Offset isn’t JSON by default in build_runner)
@freezed
sealed class OffsetJson with _$OffsetJson {
  const factory OffsetJson(double x, double y) = _OffsetJson;

  factory OffsetJson.fromJson(Map<String, dynamic> json) =>
      _$OffsetJsonFromJson(json);
}

@freezed
sealed class ProgramConnection with _$ProgramConnection {
  const factory ProgramConnection({
    required String fromNodeId,
    required String toNodeId,
    // Optional port labels for future expansion
    String? fromPort,
    String? toPort,
    // Optional data passing configuration for this edge
    String? passAs,
    String? passFromKey,
  }) = _ProgramConnection;

  factory ProgramConnection.fromJson(Map<String, dynamic> json) =>
      _$ProgramConnectionFromJson(json);
}

@freezed
sealed class Program with _$Program {
  const factory Program({
    required String id,
    required String name,
    @Default('') String description,
    @Default('✨') String icon,
    @Default(0xFF4eaef9) ArgbColor color,
    @Default(false) bool favorite,
    @Default(true) bool active,
    String? voiceCommand,
    // Legacy fields - deprecated, kept for compatibility during migration
    @Deprecated('Use flnodesProject instead')
    @Default(<ProgramNode>[])
    List<ProgramNode> nodes,
    @Deprecated('Use flnodesProject instead')
    @Default(<ProgramConnection>[])
    List<ProgramConnection> connections,
    // New FlNodes project JSON storage
    @Default(<String, dynamic>{}) Map<String, dynamic> flnodesProject,
    @Default('1.0.0') String version,
    DateTime? createdAt,
    DateTime? updatedAt,
    // View state persistence for editor
    @Default(1.0) double zoom,
    @Default(OffsetJson(0, 0)) OffsetJson viewportOffset,
    // Tags for categorization (e.g., 'app', 'template', 'node')
    @Default(<String>[]) List<String> tags,

    // ── Store / provenance fields ─────────────────────────────────────────
    /// ID of the original store program this was forked from (installed from).
    /// Null for creator-owned programs.
    String? forkedFromId,

    /// The version string of the original at install time.
    /// Used to detect when a newer version is available from the creator.
    String? forkedFromVersion,

    /// Set by server cascade when the creator unpublishes or deletes.
    /// When true the card is shown greyed-out with an "Unavailable" overlay.
    @Default(false) bool parentUnpublished,

    /// User preference: backend applies fork updates on new store publishes when
    /// true. Mobile does not poll; refresh via FCM + `GET /api/programs/`.
    @Default(false) bool autoUpdate,

    /// Whether this program is currently published to the Store.
    /// Kept in sync from the top-level API `published` document attribute.
    @Default(false) bool published,

    /// Moderation state: draft, pending, approved, rejected, etc.
    @Default('') String publishStatus,

    /// Moderator or system remark when [publishStatus] is rejected.
    String? publishRemark,

    /// From list/detail API (`isLiked`, `userHasLiked`, etc.) — no per-card fetch.
    @Default(false) bool isLiked,

    /// From list/detail API.
    @Default(0) int likeCount,

    /// Original creator display name (top-level API field).
    @Default('') String authorName,

    /// Creator avatar URL when genesis is complete.
    @Default('') String authorAvatar,

    /// Stable creator avatar id for [NoaAvatar] cache.
    String? authorAvatarId,

    /// Stable creator avatar version for [NoaAvatar] cache.
    int? authorAvatarVersion,

    /// The card picture's own cache key from the server
    /// (`<avatarId>@<version>:happy_bust`): [authorAvatar] is the happy-bust
    /// pose, which must not share the map's full-body `avatarId@version`.
    String? authorAvatarCacheKey,

    /// Creator genesis state string (e.g. `not_started`, `hatched`).
    @Default('') String authorGenesisState,

    /// Creator genesis onboarding step for embryo fallback artwork.
    @Default(0) int authorGenesisOnboardingStep,

    /// Whether the creator finished genesis onboarding.
    @Default(false) bool authorIsGenesisCompleted,

    /// Name of the original store app when this is a fork/remix.
    @Default('') String forkedFromName,

    /// Server-managed list of JSON-encoded version snapshots.
    /// Each entry: { tag, changelog, flnodesProject, publishedAt }.
    /// Read-only on the client — written only by the backend.
    @Default(<String>[]) List<String> versionHistory,
  }) = _Program;

  factory Program.fromJson(Map<String, dynamic> json) =>
      _$ProgramFromJson(json);
}

// Awake-only trigger mapping for Frame inputs
@freezed
sealed class TriggerMapping with _$TriggerMapping {
  const factory TriggerMapping({
    // Single tap while asleep is always Wake (implicit, not stored here)
    String? doubleTapProgramId,
    String? longPressProgramId,
    String? holdProgramId,
    @Default(400) int patternMaxIntervalMs,
    @Default(<PatternBinding>[]) List<PatternBinding> patterns,
  }) = _TriggerMapping;

  factory TriggerMapping.fromJson(Map<String, dynamic> json) =>
      _$TriggerMappingFromJson(json);
}

@freezed
sealed class VoiceCommand with _$VoiceCommand {
  const factory VoiceCommand({
    required String phrase,
    required String programId,
    @Default(true) bool enabled,
  }) = _VoiceCommand;

  factory VoiceCommand.fromJson(Map<String, dynamic> json) =>
      _$VoiceCommandFromJson(json);
}

// Lightweight node schema representation for dynamic editors
@freezed
sealed class NodeParamSchema with _$NodeParamSchema {
  const factory NodeParamSchema({
    required String label,
    required String type, // string | number | boolean | enum | json
    String? description,
    dynamic defaultValue,
    List<dynamic>? enumValues,
    @Default(true) bool showInBasicMode,
    @Default(false) bool required,
  }) = _NodeParamSchema;

  factory NodeParamSchema.fromJson(Map<String, dynamic> json) =>
      _$NodeParamSchemaFromJson(json);
}

@freezed
sealed class NodeSchema with _$NodeSchema {
  const factory NodeSchema({
    required String type,
    required String title,
    @Default('') String description,
    @Default('') String icon, // emoji or short icon string
    @Default(<String, NodeParamSchema>{}) Map<String, NodeParamSchema> params,
    // executor key for ProgramApi to route actions
    String? executorKey,
    @Default(<NodePort>[]) List<NodePort> ports,
  }) = _NodeSchema;

  factory NodeSchema.fromJson(Map<String, dynamic> json) =>
      _$NodeSchemaFromJson(json);
}

// Registry of available nodes for the editor and validator
class NodeRegistry {
  static final Map<ProgramNodeType, NodeSchema> schemas = {
    ProgramNodeType.aiCommand: const NodeSchema(
      type: 'ai_command',
      title: 'AI Command',
      icon: '🧠',
      description: 'Send AI-controlled commands to Frame (gated).',
      executorKey: 'ai_command',
      params: {
        'action': NodeParamSchema(
          label: 'Action',
          type: 'enum',
          defaultValue: 'display_rich_text',
          required: true,
          enumValues: [
            'display_rich_text',
            'display_text',
            'system_notify',
            'noa_connect',
            'noa_disconnect',
          ],
        ),
        'text': NodeParamSchema(
          label: 'Text',
          type: 'string',
          defaultValue: '',
        ),
        'emoji': NodeParamSchema(
          label: 'Emoji',
          type: 'string',
          defaultValue: '✨',
        ),
      },
    ),
    ProgramNodeType.transcribe: const NodeSchema(
      type: 'transcribe',
      title: 'Transcribe',
      icon: '🗣️',
      description: 'Transcribe recorded audio to text (cloud whisper).',
      executorKey: 'transcribe',
      params: {
        'audioKey': NodeParamSchema(
          label: 'Audio Context Key',
          type: 'string',
          defaultValue: 'audio',
        ),
        'language': NodeParamSchema(
          label: 'Language',
          type: 'string',
          defaultValue: '',
        ),
        'model': NodeParamSchema(
          label: 'Model',
          type: 'enum',
          defaultValue: 'whisper-large-v3-turbo',
          enumValues: ['whisper-large-v3', 'whisper-large-v3-turbo'],
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'transcript',
        ),
      },
    ),
    ProgramNodeType.frameDisplay: const NodeSchema(
      type: 'frame_display',
      title: 'Frame Display',
      icon: '🖥️',
      description: 'Display rich text on Frame.',
      executorKey: 'frame_display',
      params: {
        'text': NodeParamSchema(
          label: 'Text',
          type: 'string',
          defaultValue: '',
          required: true,
        ),
        'emoji': NodeParamSchema(
          label: 'Emoji',
          type: 'string',
          defaultValue: '✨',
        ),
      },
    ),
    ProgramNodeType.microphone: const NodeSchema(
      type: 'microphone',
      title: 'Microphone',
      icon: '🎤',
      description: 'Capture audio or transcribe speech.',
      executorKey: 'microphone',
      params: {
        'mode': NodeParamSchema(
          label: 'Mode',
          type: 'enum',
          defaultValue: 'transcribe',
          enumValues: ['record', 'transcribe'],
          description: 'Record raw audio or transcribe speech',
          required: true,
        ),
        'durationSec': NodeParamSchema(
          label: 'Duration (s)',
          type: 'number',
          defaultValue: 8,
          description: 'Recording duration',
        ),
        'sampleRate': NodeParamSchema(
          label: 'Sample Rate',
          type: 'enum',
          defaultValue: 16000,
          enumValues: [8000, 16000],
        ),
        'quality': NodeParamSchema(
          label: 'Quality',
          type: 'enum',
          defaultValue: 'MEDIUM',
          enumValues: ['LOW', 'MEDIUM', 'HIGH'],
        ),
        'output': NodeParamSchema(
          label: 'Output',
          type: 'enum',
          defaultValue: 'transcript',
          enumValues: ['audio', 'transcript'],
        ),
      },
    ),
    ProgramNodeType.camera: const NodeSchema(
      type: 'camera',
      title: 'Camera',
      icon: '📷',
      description: 'Capture an image and optionally describe it.',
      executorKey: 'camera',
      params: {
        'resolution': NodeParamSchema(
          label: 'Resolution',
          type: 'number',
          defaultValue: 720,
        ),
        'quality': NodeParamSchema(
          label: 'Quality',
          type: 'enum',
          defaultValue: 'MEDIUM',
          enumValues: ['LOW', 'MEDIUM', 'HIGH'],
        ),
        'describe': NodeParamSchema(
          label: 'Describe Output',
          type: 'enum',
          defaultValue: 'none',
          enumValues: ['none', 'describe', 'both'],
        ),
        'output': NodeParamSchema(
          label: 'Output',
          type: 'enum',
          defaultValue: 'image',
          enumValues: ['image', 'description', 'both'],
        ),
      },
    ),
    ProgramNodeType.imu: const NodeSchema(
      type: 'imu',
      title: 'IMU',
      icon: '🧭',
      description: 'Read the motion sensors.',
      executorKey: 'imu',
      params: {
        // Only actions the step runs (SimpleDeviceExecutor.imuReadLua).
        'action': NodeParamSchema(
          label: 'Action',
          type: 'enum',
          defaultValue: 'getDirection',
          enumValues: ['getDirection', 'getRaw'],
        ),
        'timeoutMs': NodeParamSchema(
          label: 'Timeout (ms)',
          type: 'number',
          defaultValue: 3000,
        ),
      },
    ),
    ProgramNodeType.externalApi: const NodeSchema(
      type: 'api',
      title: 'API Call',
      icon: '🌐',
      description: 'Call an external HTTP API and capture the response.',
      executorKey: 'api',
      params: {
        'method': NodeParamSchema(
          label: 'Method',
          type: 'enum',
          defaultValue: 'GET',
          enumValues: ['GET', 'POST', 'PUT', 'DELETE', 'PATCH'],
          required: true,
        ),
        'url': NodeParamSchema(
          label: 'URL',
          type: 'string',
          defaultValue: '',
          required: true,
        ),
        'headers': NodeParamSchema(
          label: 'Headers (JSON)',
          type: 'json',
          defaultValue: '{}',
          description: 'JSON object of headers',
        ),
        'body': NodeParamSchema(
          label: 'Body',
          type: 'string',
          defaultValue: '',
        ),
        'timeoutMs': NodeParamSchema(
          label: 'Timeout (ms)',
          type: 'number',
          defaultValue: 10000,
        ),
        'responseType': NodeParamSchema(
          label: 'Response Type',
          type: 'enum',
          defaultValue: 'json',
          enumValues: ['json', 'text', 'bytes'],
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'apiResponse',
        ),
      },
    ),
    ProgramNodeType.aiHandleText: const NodeSchema(
      type: 'ai_handle_text',
      title: 'AI Handle Text',
      icon: '🧠',
      description:
          'Send text to AI with system/user prompts and allowed tools.',
      executorKey: 'ai_text',
      params: {
        'model': NodeParamSchema(
          label: 'Model',
          type: 'string',
          defaultValue: 'gpt-5-nano',
        ),
        'systemPrompt': NodeParamSchema(
          label: 'System Prompt',
          type: 'string',
          defaultValue: '',
        ),
        'userPrompt': NodeParamSchema(
          label: 'User Prompt',
          type: 'string',
          defaultValue: '',
          required: true,
        ),
        'allowedTools': NodeParamSchema(
          label: 'Allowed Tools (JSON)',
          type: 'json',
          defaultValue: '[]',
          description: 'List of tool names the AI may call',
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'aiText',
        ),
      },
    ),
    ProgramNodeType.aiHandleImage: const NodeSchema(
      type: 'ai_handle_image',
      title: 'AI Handle Image',
      icon: '🧠',
      description: 'Send an image + prompt to AI for analysis.',
      executorKey: 'ai_image',
      params: {
        'model': NodeParamSchema(
          label: 'Model',
          type: 'string',
          defaultValue: 'gpt-5-nano',
        ),
        'prompt': NodeParamSchema(
          label: 'Prompt',
          type: 'string',
          defaultValue: 'Describe this image',
        ),
        'imageKey': NodeParamSchema(
          label: 'Image Context Key',
          type: 'string',
          defaultValue: 'image',
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'ai_image',
        ),
      },
    ),
    ProgramNodeType.aiHandleTool: const NodeSchema(
      type: 'ai_handle_tool',
      title: 'AI Handle Tool',
      icon: '🧠',
      description: 'Allow AI to call a limited set of tools/actions.',
      executorKey: 'ai_tool',
      params: {
        'allowedTools': NodeParamSchema(
          label: 'Allowed Tools (JSON)',
          type: 'json',
          defaultValue: '[]',
          description: 'E.g., ["memories.search", "notes.create"]',
        ),
        'toolParams': NodeParamSchema(
          label: 'Default Tool Params (JSON)',
          type: 'json',
          defaultValue: '{}',
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'aiToolResult',
        ),
      },
    ),
    ProgramNodeType.aiTranslate: const NodeSchema(
      type: 'ai_translate',
      title: 'AI Translate',
      icon: '🌍',
      description: 'Translate input text to a target language using AI.',
      executorKey: 'ai_translate',
      params: {
        'model': NodeParamSchema(
          label: 'Model',
          type: 'string',
          defaultValue: 'gpt-5-nano',
        ),
        'targetLang': NodeParamSchema(
          label: 'Target Language',
          type: 'string',
          defaultValue: 'es',
          required: true,
        ),
        'textKey': NodeParamSchema(
          label: 'Text Context Key',
          type: 'string',
          defaultValue: 'text',
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'translation',
        ),
      },
    ),
    ProgramNodeType.deviceControl: const NodeSchema(
      type: 'device_control',
      title: 'Device Control',
      icon: '🛠️',
      description:
          'Unified control for display, IMU, sleep, location, camera, and mic.',
      executorKey: 'device_control',
      params: {
        // High-level category to route action
        'category': NodeParamSchema(
          label: 'Category',
          type: 'enum',
          defaultValue: 'display',
          enumValues: [
            'display',
            'imu',
            'sleep',
            'location',
            'camera',
            'microphone',
            'brightness',
          ],
          required: true,
        ),
        // Shared
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: '',
        ),
        // Display
        'displayAction': NodeParamSchema(
          label: 'Display Action',
          type: 'enum',
          defaultValue: 'showText',
          enumValues: ['showText'],
        ),
        'text': NodeParamSchema(
          label: 'Text',
          type: 'string',
          defaultValue: '',
        ),
        'emoji': NodeParamSchema(
          label: 'Emoji',
          type: 'string',
          defaultValue: '✨',
        ),
        'brightness': NodeParamSchema(
          label: 'Brightness',
          type: 'number',
          defaultValue: 0,
        ),
        // IMU — only actions the step runs (SimpleDeviceExecutor.imuReadLua).
        'imuAction': NodeParamSchema(
          label: 'IMU Action',
          type: 'enum',
          defaultValue: 'getDirection',
          enumValues: ['getDirection', 'getRaw'],
        ),
        'timeoutMs': NodeParamSchema(
          label: 'Timeout (ms)',
          type: 'number',
          defaultValue: 3000,
        ),
        // Sleep
        'sleepNow': NodeParamSchema(
          label: 'Sleep Now',
          type: 'boolean',
          defaultValue: false,
        ),
        // Location (phone)
        'getLocation': NodeParamSchema(
          label: 'Get Location',
          type: 'boolean',
          defaultValue: true,
        ),
        // Camera
        'cameraAction': NodeParamSchema(
          label: 'Camera Action',
          type: 'enum',
          defaultValue: 'capture',
          enumValues: ['capture', 'describe', 'both'],
        ),
        'resolution': NodeParamSchema(
          label: 'Resolution',
          type: 'number',
          defaultValue: 720,
        ),
        'quality': NodeParamSchema(
          label: 'Quality',
          type: 'enum',
          defaultValue: 'MEDIUM',
          enumValues: ['LOW', 'MEDIUM', 'HIGH'],
        ),
        // Microphone (aligned with simple editor / executor)
        'audioAction': NodeParamSchema(
          label: 'Audio Action',
          type: 'enum',
          defaultValue: 'record',
          enumValues: ['record', 'stop'],
        ),
        'recordDuration': NodeParamSchema(
          label:
              'Record Duration (s, max ${NodeConfigValues.maxRecordDurationSeconds})',
          type: 'number',
          defaultValue: 8,
        ),
        'returnAudioBytes': NodeParamSchema(
          label: 'Return Audio Bytes',
          type: 'boolean',
          defaultValue: true,
        ),
        'sampleRate': NodeParamSchema(
          label: 'Sample Rate',
          type: 'enum',
          defaultValue: 16000,
          enumValues: [8000, 16000],
        ),
        // Battery & connectivity
        'getBattery': NodeParamSchema(
          label: 'Get Battery',
          type: 'boolean',
          defaultValue: false,
        ),
        'getConnectivity': NodeParamSchema(
          label: 'Get Connectivity',
          type: 'boolean',
          defaultValue: false,
        ),
      },
    ),
    ProgramNodeType.aiImageEdit: const NodeSchema(
      type: 'aiImageEdit',
      title: 'AI Image Edit',
      icon: '🖌️',
      description: 'Edit or transform an image using AI (Gemini).',
      executorKey: 'aiImageEdit',
      params: {
        'prompt': NodeParamSchema(
          label: 'Prompt',
          type: 'string',
          defaultValue: 'Edit this image to...',
          required: true,
        ),
        'imageInputPath': NodeParamSchema(
          label: 'Image Path',
          type: 'string',
          defaultValue: 'image',
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As',
          type: 'string',
          defaultValue: 'imageBytes',
        ),
      },
      ports: [
        NodePort(
          name: 'image_input',
          label: 'Image',
          description: 'Input image to edit',
        ),
      ],
    ),
    ProgramNodeType.aiHandleMultimodal: const NodeSchema(
      type: 'noaAi',
      title: 'Noa AI',
      icon: '✨',
      description: 'Perform AI analysis using image, audio, and prompt.',
      executorKey: 'noaAi',
      params: {
        'prompt': NodeParamSchema(
          label: 'Prompt',
          type: 'string',
          defaultValue: 'What do you see and hear?',
          required: true,
        ),
        'saveAs': NodeParamSchema(
          label: 'Save As (context key)',
          type: 'string',
          defaultValue: 'noaResult',
        ),
      },
      ports: [
        NodePort(
          name: 'image_input',
          label: 'Image',
          description: 'Input photo from camera',
          color: '#FF9800',
        ),
        NodePort(
          name: 'audio_input',
          label: 'Audio',
          description: 'Input audio from microphone',
          color: '#2196F3',
        ),
      ],
    ),
    ProgramNodeType.playMedia: const NodeSchema(
      type: 'playMedia',
      title: 'Play Media',
      icon: '▶️',
      description: 'Display images or play audio.',
      executorKey: 'play_media',
      params: {
        'imageInputPath': NodeParamSchema(
          label: 'Image Path',
          type: 'string',
          defaultValue: '',
        ),
        'audioInputPath': NodeParamSchema(
          label: 'Audio Path',
          type: 'string',
          defaultValue: '',
        ),
        'inputPath': NodeParamSchema(
          label: 'Input Path (Fallback)',
          type: 'string',
          defaultValue: '',
        ),
      },
    ),
  };
}

@freezed
sealed class NodePort with _$NodePort {
  const factory NodePort({
    required String name,
    @Default('') String label,
    @Default('') String description,
    @Default('') String color,
  }) = _NodePort;

  factory NodePort.fromJson(Map<String, dynamic> json) =>
      _$NodePortFromJson(json);
}

// Node preset metadata and payload loaded from assets
@freezed
sealed class NodePreset with _$NodePreset {
  const factory NodePreset({
    required String id,
    required ProgramNodeType nodeType,
    required String name,
    @Default('') String description,
    @Default(<String, dynamic>{}) Map<String, dynamic> config,
  }) = _NodePreset;

  factory NodePreset.fromJson(Map<String, dynamic> json) =>
      _$NodePresetFromJson(json);
}

@freezed
sealed class PatternBinding with _$PatternBinding {
  const factory PatternBinding({
    @Default(<int>[]) List<int> pattern,
    required String programId,
  }) = _PatternBinding;

  factory PatternBinding.fromJson(Map<String, dynamic> json) =>
      _$PatternBindingFromJson(json);
}
