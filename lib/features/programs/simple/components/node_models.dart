import 'package:material_ui/material_ui.dart';

import 'package:noa/core/constants/node_type_ids.dart';

import '../constants/node_output_keys.dart';

/// Node categories for organizing the node palette
enum NodeCategory {
  cloud('Cloud', Icons.cloud, Color(0xFF673AB7)),
  ai('AI & ML', Icons.psychology, Color(0xFF9C27B0)),
  device('Device', Icons.hardware, Color(0xFFFF9800)),
  utilities('Utilities', Icons.build, Color(0xFF607D8B));

  const NodeCategory(this.displayName, this.icon, this.color);
  final String displayName;
  final IconData icon;
  final Color color;
}

// ─── Hardware Requirement ─────────────────────────────────────────────────

/// Hardware/connectivity dependency for a node type.
///
/// Used in the info sheet to warn users about what is needed to run the node.
enum NodeHardwareReq {
  /// No hardware required — pure cloud or data-processing.
  none('No special hardware', Icons.cloud_done_rounded, Color(0xFF4CAF50)),

  /// Reads Halo hardware (camera, motion sensor): the run needs a Halo.
  deviceRequired('Needs your Halo', Icons.bluetooth_rounded, Color(0xFFFF9800)),

  /// Uses Halo when it is connected, the phone when it is not.
  haloOrPhone(
    'Uses Halo, or your phone without it',
    Icons.phone_iphone_rounded,
    Color(0xFF2196F3),
  ),

  /// On-device ML — requires a supported phone with on-device AI enabled.
  vasPlatformOnly(
    'On-device AI (supported phones)',
    Icons.memory_rounded,
    Color(0xFF9C27B0),
  ),

  /// On-device vision (VLM) — requires a VLM-capable phone (see VlmCapability).
  vlmPlatformOnly(
    'On-device vision (supported phones)',
    Icons.remove_red_eye_rounded,
    Color(0xFF9C27B0),
  ),

  /// Cloud-only call — requires internet.
  cloudOnly(
    'Internet connection required',
    Icons.wifi_rounded,
    Color(0xFF2196F3),
  );

  const NodeHardwareReq(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

// ─── Slot Options ────────────────────────────────────────────────────────

/// A single selectable option in the [ContextSlotDropdown].
///
/// [label]    — human-readable name shown in the dropdown, e.g. "Noa AI → result"
/// [template] — flat `{{key}}` template inserted into the config field
/// [icon]     — the upstream node's icon from [NodeDisplayRegistry]
/// [color]    — the upstream node's accent colour
class SlotOption {
  final String label;
  final String template;
  final IconData icon;
  final Color color;

  const SlotOption({
    required this.label,
    required this.template,
    required this.icon,
    required this.color,
  });
}

// ─── Node Display Info ────────────────────────────────────────────────────

/// Node display information for the palette
class NodeDisplayInfo {
  final String idName;
  final String displayName;
  final String description;
  final IconData icon;
  final Color accentColor;
  final NodeCategory category;
  final List<String> tags;
  final bool isAdvanced;
  final bool isExperimental;

  /// Top-level keys this node puts into the execution context after running.
  /// Used to build the slot picker dropdown labels and to determine auto-fill
  /// compatibility with downstream `*InputPath` fields.
  ///
  /// e.g. Camera → `['imageBytes']`, Noa AI → `['noa_result']`
  final List<String> outputKeys;

  /// The single most useful output key — used as the default auto-fill target
  /// when a downstream node has a single compatible slot field.
  ///
  /// Empty string means the node produces no primary output (e.g. Display, TTS).
  final String primaryOutputKey;

  /// Hardware / connectivity dependency for the info sheet.
  final NodeHardwareReq hardwareReq;

  /// Human-readable hint shown in the info sheet about what this node needs
  /// to be connected to upstream (e.g. "Works best after Camera or Microphone").
  final String bestPlacedAfter;

  const NodeDisplayInfo({
    required this.idName,
    required this.displayName,
    required this.description,
    required this.icon,
    required this.accentColor,
    required this.category,
    this.tags = const [],
    this.isAdvanced = false,
    this.isExperimental = false,
    this.outputKeys = const [],
    this.primaryOutputKey = '',
    this.hardwareReq = NodeHardwareReq.none,
    this.bestPlacedAfter = '',
  });
}

/// Registry of available nodes for the display palette
class NodeDisplayRegistry {
  static const Map<String, NodeDisplayInfo> nodes = {
    // ── Cloud ──────────────────────────────────────────────────────────────
    NodeTypeIds.noaAi: NodeDisplayInfo(
      idName: NodeTypeIds.noaAi,
      displayName: 'Ask Noa',
      description: 'Perform advanced multimodal AI analysis using image, audio, and prompt',
      icon: Icons.chat_bubble_outline_rounded,
      accentColor: Color(0xFF673AB7),
      category: NodeCategory.cloud,
      tags: ['multimodal', 'vision', 'audio', 'gemini'],
      outputKeys: [NodeOutputKeys.noaResult],
      primaryOutputKey: NodeOutputKeys.noaResult,
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Camera, Microphone — to analyse image or audio.',
    ),
    NodeTypeIds.webhookTrigger: NodeDisplayInfo(
      idName: NodeTypeIds.webhookTrigger,
      displayName: 'Incoming Webhook',
      description:
          'Wait for JSON from n8n or another service, then pass it downstream',
      icon: Icons.input_rounded,
      accentColor: Color(0xFF673AB7),
      category: NodeCategory.cloud,
      tags: ['webhook', 'n8n', 'trigger', 'incoming', 'http'],
      outputKeys: [NodeOutputKeys.webhookPayload, NodeOutputKeys.payload],
      primaryOutputKey: NodeOutputKeys.webhookPayload,
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Usually the first step — Play arms the app, then wait.',
    ),
    NodeTypeIds.aiImageEdit: NodeDisplayInfo(
      idName: NodeTypeIds.aiImageEdit,
      displayName: 'Generate Image',
      description:
          'Generate or edit images with cloud AI (prompt-only or camera input)',
      icon: Icons.auto_fix_high,
      accentColor: Color(0xFF673AB7),
      category: NodeCategory.cloud,
      tags: ['gemini', 'image', 'edit', 'generate'],
      outputKeys: [NodeOutputKeys.editedImage],
      primaryOutputKey: NodeOutputKeys.editedImage,
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Camera — to edit the captured photo.',
    ),
    NodeTypeIds.httpApi: NodeDisplayInfo(
      idName: NodeTypeIds.httpApi,
      displayName: 'Call API',
      description: 'Make REST API calls to external services and endpoints',
      icon: Icons.cloud_sync_outlined,
      accentColor: Color(0xFF673AB7),
      category: NodeCategory.cloud,
      tags: ['api', 'rest', 'http', 'web'],
      outputKeys: [
        'body',
        NodeOutputKeys.statusCode,
        'rawBody',
        NodeOutputKeys.response,
      ],
      primaryOutputKey: 'body',
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Any node that produces text or image data to send.',
      isAdvanced: true,
    ),
    NodeTypeIds.n8n: NodeDisplayInfo(
      idName: NodeTypeIds.n8n,
      displayName: 'n8n Webhook',
      description: 'Make a POST request to an n8n webhook',
      icon: Icons.account_tree_outlined,
      accentColor: Color(0xFF673AB7),
      category: NodeCategory.cloud,
      tags: ['n8n', 'webhook', 'automation', 'http'],
      outputKeys: [
        'body',
        NodeOutputKeys.statusCode,
        'rawBody',
        NodeOutputKeys.response,
      ],
      primaryOutputKey: 'body',
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Any node that produces data you want to send to n8n.',
    ),
    NodeTypeIds.openclaw: NodeDisplayInfo(
      idName: NodeTypeIds.openclaw,
      displayName: 'Agent',
      description: 'Send instructions to your agent via its webhook',
      icon: Icons.smart_toy_outlined,
      accentColor: Color(0xFFFF7043),
      category: NodeCategory.cloud,
      tags: ['openclaw', 'agent', 'webhook', 'ai'],
      outputKeys: [NodeOutputKeys.agentResponse],
      primaryOutputKey: NodeOutputKeys.agentResponse,
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Ask Noa or any node that produces a text result.',
    ),

    // ── AI & ML (legacy — kept for compatibility) ──────────────────────────
    NodeTypeIds.aiText: NodeDisplayInfo(
      idName: NodeTypeIds.aiText,
      displayName: 'AI Text',
      description:
          'Generate intelligent text responses with advanced AI models',
      icon: Icons.psychology,
      accentColor: Color(0xFF9C27B0),
      category: NodeCategory.ai,
      tags: ['gpt', 'text', 'chat', 'generate'],
      outputKeys: [NodeOutputKeys.result],
      primaryOutputKey: NodeOutputKeys.result,
      hardwareReq: NodeHardwareReq.cloudOnly,
    ),
    NodeTypeIds.aiImage: NodeDisplayInfo(
      idName: NodeTypeIds.aiImage,
      displayName: 'AI Image',
      description: 'Create and analyze images using AI vision and generation',
      icon: Icons.image,
      accentColor: Color(0xFF9C27B0),
      category: NodeCategory.ai,
      tags: ['image', 'vision', 'generate', 'analyze'],
      outputKeys: [NodeOutputKeys.imageBytes],
      primaryOutputKey: NodeOutputKeys.imageBytes,
      hardwareReq: NodeHardwareReq.cloudOnly,
    ),
    NodeTypeIds.aiTool: NodeDisplayInfo(
      idName: NodeTypeIds.aiTool,
      displayName: 'AI Tool',
      description:
          'Execute function calls and tool integrations with AI reasoning',
      icon: Icons.extension,
      accentColor: Color(0xFF9C27B0),
      category: NodeCategory.ai,
      tags: ['function', 'tool', 'integration'],
      outputKeys: [NodeOutputKeys.result],
      primaryOutputKey: NodeOutputKeys.result,
      hardwareReq: NodeHardwareReq.cloudOnly,
      isAdvanced: true,
    ),
    NodeTypeIds.aiTranslate: NodeDisplayInfo(
      idName: NodeTypeIds.aiTranslate,
      displayName: 'AI Translate',
      description: 'Translate text between languages using advanced AI models',
      icon: Icons.translate,
      accentColor: Color(0xFF9C27B0),
      category: NodeCategory.ai,
      tags: ['translate', 'language', 'localization'],
      outputKeys: [NodeOutputKeys.translatedText],
      primaryOutputKey: NodeOutputKeys.translatedText,
      hardwareReq: NodeHardwareReq.cloudOnly,
      bestPlacedAfter: 'Any node that produces text.',
    ),

    // ── Device ────────────────────────────────────────────────────────────
    NodeTypeIds.deviceControl: NodeDisplayInfo(
      idName: NodeTypeIds.deviceControl,
      displayName: 'Show on Glasses',
      description:
          'Display text and graphics on Halo, or on your phone when Halo '
          'is not connected',
      icon: Icons.visibility_rounded,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: ['frame', 'display', 'camera', 'sensor'],
      outputKeys: [NodeOutputKeys.displayResult],
      primaryOutputKey: NodeOutputKeys.displayResult,
      hardwareReq: NodeHardwareReq.haloOrPhone,
      bestPlacedAfter:
          'Ask Noa, Call API, or any node that produces text to show.',
    ),
    'microphone': NodeDisplayInfo(
      idName: 'microphone',
      displayName: 'Record Audio',
      description:
          'Record audio from the Halo microphone, or the phone microphone '
          'when Halo is not connected',
      icon: Icons.mic_none_rounded,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: ['audio', 'record', 'voice', 'sound'],
      outputKeys: [NodeOutputKeys.audioBytes],
      primaryOutputKey: NodeOutputKeys.audioBytes,
      hardwareReq: NodeHardwareReq.haloOrPhone,
      bestPlacedAfter: 'First step — capture audio.',
    ),
    'camera': NodeDisplayInfo(
      idName: 'camera',
      displayName: 'Take Photo',
      description: 'Capture photos and video from Halo camera with settings',
      icon: Icons.photo_camera_outlined,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: ['photo', 'video', 'capture', 'vision'],
      outputKeys: [NodeOutputKeys.imageBytes],
      primaryOutputKey: NodeOutputKeys.imageBytes,
      hardwareReq: NodeHardwareReq.deviceRequired,
      bestPlacedAfter: 'First step — capture a photo from Halo.',
    ),
    NodeTypeIds.teleprompter: NodeDisplayInfo(
      idName: NodeTypeIds.teleprompter,
      displayName: 'Teleprompter',
      description:
          'Your speech, script, song lyrics or steps on Halo. Each word '
          'lights up as you read or sing it, or the text scrolls at your '
          'pace, or moves a line per Halo button press. Press the button for '
          'the next line, hold it to finish. Ends at the last word, or by '
          'itself after a minute with no reading. Listens by itself: no '
          'Record Audio or Transcribe step needed.',
      icon: Icons.subject_rounded,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: [
        'teleprompter',
        'script',
        'speech',
        'lyrics',
        'karaoke',
        'sing',
        'read',
        'reading',
        'practice',
        'recipe',
        'steps',
        'follow',
        'scroll',
      ],
      outputKeys: [
        NodeOutputKeys.transcript,
        NodeOutputKeys.wordsRead,
        NodeOutputKeys.totalWords,
        NodeOutputKeys.completed,
        NodeOutputKeys.durationMs,
        NodeOutputKeys.wpm,
      ],
      primaryOutputKey: NodeOutputKeys.transcript,
      hardwareReq: NodeHardwareReq.haloOrPhone,
      bestPlacedAfter:
          'Ask Noa (writes the text) or Pick File (your script or lyrics).',
    ),
    NodeTypeIds.liveCaptions: NodeDisplayInfo(
      idName: NodeTypeIds.liveCaptions,
      displayName: 'Live Captions',
      description:
          'What people around you say, as text on Halo while they talk: the '
          'newest lines stay on screen and scroll up. Speech is turned into '
          'text on your phone, so nothing is sent anywhere. Hold the Halo '
          'button to finish; it also ends by itself after a quiet spell. '
          'Halo shows Latin letters only; other scripts show on the phone.',
      icon: Icons.closed_caption_outlined,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: [
        'captions',
        'subtitles',
        'transcribe',
        'live',
        'hearing',
        'deaf',
        'listen',
        'conversation',
        'meeting',
        'lecture',
      ],
      outputKeys: [
        NodeOutputKeys.transcript,
        NodeOutputKeys.wordCount,
        NodeOutputKeys.durationMs,
        NodeOutputKeys.language,
      ],
      primaryOutputKey: NodeOutputKeys.transcript,
      hardwareReq: NodeHardwareReq.haloOrPhone,
      bestPlacedAfter:
          'First step. Follow it with Ask Noa to summarise what was said.',
    ),
    NodeTypeIds.liveTranslator: NodeDisplayInfo(
      idName: NodeTypeIds.liveTranslator,
      displayName: 'Live Translator',
      description:
          'What people around you say, translated on Halo sentence by '
          'sentence, with the original underneath if you like. Speech is '
          'turned into text on your phone; each finished sentence is '
          'translated by Noa in the cloud (uses your daily limit). Hold the '
          'Halo button to finish; it also ends by itself after a quiet '
          'spell. Halo shows Latin letters only; other scripts show on the '
          'phone.',
      icon: Icons.translate_rounded,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: [
        'translate',
        'translator',
        'interpreter',
        'language',
        'captions',
        'subtitles',
        'travel',
        'live',
        'conversation',
      ],
      outputKeys: [
        NodeOutputKeys.transcript,
        NodeOutputKeys.translation,
        NodeOutputKeys.sentenceCount,
        NodeOutputKeys.durationMs,
        NodeOutputKeys.sourceLanguage,
      ],
      primaryOutputKey: NodeOutputKeys.translation,
      hardwareReq: NodeHardwareReq.haloOrPhone,
      bestPlacedAfter:
          'First step. Follow it with Ask Noa to summarise the conversation.',
    ),
    'imu': NodeDisplayInfo(
      idName: 'imu',
      displayName: 'Motion Sensor',
      description:
          'Read motion, orientation, and gesture data from Halo sensors',
      icon: Icons.screen_rotation_rounded,
      accentColor: Color(0xFFFF9800),
      category: NodeCategory.device,
      tags: ['motion', 'orientation', 'gesture', 'sensor'],
      outputKeys: [NodeOutputKeys.imuData],
      primaryOutputKey: NodeOutputKeys.imuData,
      hardwareReq: NodeHardwareReq.deviceRequired,
      bestPlacedAfter: 'Optional — read motion data when needed.',
    ),

    // ── Utilities ─────────────────────────────────────────────────────────
    NodeTypeIds.playMedia: NodeDisplayInfo(
      idName: NodeTypeIds.playMedia,
      displayName: 'View Media',
      description: 'View photos, play audio, or show text from previous steps on your phone',
      icon: Icons.preview_outlined,
      accentColor: Color(0xFF607D8B),
      category: NodeCategory.utilities,
      tags: ['play', 'media', 'image', 'audio', 'view'],
      outputKeys: [],
      primaryOutputKey: '',
      hardwareReq: NodeHardwareReq.none,
      bestPlacedAfter: 'Camera or Microphone — plays captures on the phone.',
    ),
    NodeTypeIds.tts: NodeDisplayInfo(
      idName: NodeTypeIds.tts,
      displayName: 'Speak Text',
      description:
          'Speak text aloud via on-device neural TTS on supported phones. '
          'Type the words to speak, or pick a Text Source from a previous step '
          '(Text Source is used first when both are set).',
      icon: Icons.volume_up_rounded,
      accentColor: Color(0xFF8B5CF6),
      category: NodeCategory.utilities,
      tags: ['tts', 'speak', 'voice', 'speech', 'audio', 'text', 'neural'],
      outputKeys: [],
      primaryOutputKey: '',
      hardwareReq: NodeHardwareReq.vasPlatformOnly,
      bestPlacedAfter: 'Optional first step — type text, or place after a step that produces text.',
    ),
    NodeTypeIds.stt: NodeDisplayInfo(
      idName: NodeTypeIds.stt,
      displayName: 'Transcribe Audio',
      description:
          'Transcribe audio bytes locally via on-device Whisper on supported phones. '
          'Pick an audioBytes context variable from any upstream node.',
      icon: Icons.subtitles_rounded,
      accentColor: Color(0xFF06B6D4),
      category: NodeCategory.utilities,
      tags: [
        'stt',
        'whisper',
        'speech',
        'audio',
        'text',
        'neural',
        'on-device',
      ],
      outputKeys: [NodeOutputKeys.transcript],
      primaryOutputKey: NodeOutputKeys.transcript,
      hardwareReq: NodeHardwareReq.vasPlatformOnly,
      bestPlacedAfter: 'Microphone — transcribes the recorded audioBytes.',
    ),
    NodeTypeIds.caption: NodeDisplayInfo(
      idName: NodeTypeIds.caption,
      displayName: 'Describe Image',
      description:
          'Describe a photo locally via the on-device vision model on supported '
          'phones. Pick an imageBytes context variable from any upstream node.',
      icon: Icons.image_search_rounded,
      accentColor: Color(0xFF8B5CF6),
      category: NodeCategory.utilities,
      tags: [
        'caption',
        'describe',
        'vision',
        'vlm',
        'image',
        'photo',
        'text',
        'on-device',
      ],
      outputKeys: [NodeOutputKeys.caption],
      primaryOutputKey: NodeOutputKeys.caption,
      hardwareReq: NodeHardwareReq.vlmPlatformOnly,
      bestPlacedAfter: 'Camera — describes the captured imageBytes.',
    ),
    NodeTypeIds.saveFile: NodeDisplayInfo(
      idName: NodeTypeIds.saveFile,
      displayName: 'Save to Device',
      description:
          'Share a file via the system sheet so you pick Files, Drive, etc.',
      icon: Icons.save_alt_rounded,
      accentColor: Color(0xFF009688),
      category: NodeCategory.utilities,
      tags: ['save', 'file', 'storage', 'write', 'output', 'share'],
      outputKeys: [NodeOutputKeys.savedPath],
      primaryOutputKey: NodeOutputKeys.savedPath,
      hardwareReq: NodeHardwareReq.none,
      bestPlacedAfter: 'Any node that produces data to persist.',
    ),
    NodeTypeIds.pickFile: NodeDisplayInfo(
      idName: NodeTypeIds.pickFile,
      displayName: 'Pick File',
      description:
          'Ask the user to pick an image or text file from their phone when '
          'the app runs.',
      icon: Icons.upload_file_rounded,
      accentColor: Color(0xFF009688),
      category: NodeCategory.utilities,
      tags: ['pick', 'file', 'photo', 'image', 'gallery', 'text', 'input'],
      outputKeys: [
        NodeOutputKeys.imageBytes,
        NodeOutputKeys.fileText,
        NodeOutputKeys.fileName,
      ],
      primaryOutputKey: NodeOutputKeys.imageBytes,
      hardwareReq: NodeHardwareReq.none,
      bestPlacedAfter:
          'Start of the app — feeds Display, Ask Noa or Generate Image.',
    ),
  };

  static NodeDisplayInfo? getNodeInfo(String idName) {
    final key = idName == NodeTypeIds.transcribe ? NodeTypeIds.stt : idName;
    return nodes[key];
  }

  /// [getNodeInfo] for one step: a device step reads as its category
  /// (Take Photo, Motion Sensor, Record Audio) when that has an entry, not
  /// the generic Show on Glasses.
  static NodeDisplayInfo? getNodeInfoForStep(
    String type,
    Map<String, dynamic> config,
  ) {
    if (type == NodeTypeIds.deviceControl) {
      final category = config['category'];
      final byCategory = category is String ? nodes[category] : null;
      if (byCategory != null) {
        return byCategory;
      }
    }
    return getNodeInfo(type);
  }

  static List<NodeDisplayInfo> getNodesByCategory(NodeCategory category) {
    return nodes.values.where((node) => node.category == category).toList();
  }

  /// Categories surfaced in the guided Add-Step panel.
  static const guidedPaletteCategories = {
    NodeCategory.device,
    NodeCategory.cloud,
    NodeCategory.utilities,
  };

  /// Whether [info] may appear in the guided Add-Step palette.
  static bool isGuidedPaletteOffered(NodeDisplayInfo info) {
    return guidedPaletteCategories.contains(info.category);
  }

  static List<NodeDisplayInfo> getGuidedPaletteNodesByCategory(
    NodeCategory category,
  ) {
    return getNodesByCategory(category).where(isGuidedPaletteOffered).toList();
  }

  static List<NodeDisplayInfo> searchNodes(String query) {
    final lowerQuery = query.toLowerCase();
    return nodes.values.where((node) {
      return node.displayName.toLowerCase().contains(lowerQuery) ||
          node.description.toLowerCase().contains(lowerQuery) ||
          node.tags.any((tag) => tag.toLowerCase().contains(lowerQuery));
    }).toList();
  }

  /// Search only node types offered in the guided Add-Step palette.
  static List<NodeDisplayInfo> searchGuidedPaletteNodes(String query) {
    return searchNodes(query).where(isGuidedPaletteOffered).toList();
  }

  /// Human-readable label for a slot option from [nodeInfo].
  /// e.g. "Noa AI → noa_result", "Camera → image"
  static String slotLabel(NodeDisplayInfo info, String outputKey) {
    final keyLabel = switch (outputKey) {
      _ => NodeOutputKeys.labelFor(outputKey),
    };
    return '${info.displayName} → $keyLabel';
  }

  /// Returns the flat `{{key}}` template used by the executor's context resolver.
  static String slotTemplate(String outputKey) => '{{$outputKey}}';
}

// ─── NodeDisplayInfo helpers ──────────────────────────────────────────────

extension NodeDisplayInfoX on NodeDisplayInfo {
  /// Returns a copy of this [NodeDisplayInfo] with [displayName] overridden.
  /// Used by the slot picker to show the node's user-facing label instead of
  /// the registry-level display name (e.g. a renamed "My Camera" node).
  NodeDisplayInfo copyWithDisplayName(String name) {
    return NodeDisplayInfo(
      idName: idName,
      displayName: name,
      description: description,
      icon: icon,
      accentColor: accentColor,
      category: category,
      tags: tags,
      isAdvanced: isAdvanced,
      isExperimental: isExperimental,
      outputKeys: outputKeys,
      primaryOutputKey: primaryOutputKey,
      hardwareReq: hardwareReq,
      bestPlacedAfter: bestPlacedAfter,
    );
  }
}
