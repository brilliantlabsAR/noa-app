/// Predefined tags for Store categorization.
class StoreTags {
  StoreTags._();

  static const String app = 'app';
  static const String template = 'template';
  static const String node = 'node';

  static const List<String> primaryTags = [app, template, node];

  static const String automation = 'automation';
  static const String productivity = 'productivity';
  static const String social = 'social';
  static const String utility = 'utility';
  static const String fun = 'fun';
  static const String ai = 'ai';
  static const String camera = 'camera';
  static const String audio = 'audio';
  static const String location = 'location';
  static const String weather = 'weather';

  static const List<String> suggestedTags = [
    app,
    template,
    node,
    automation,
    productivity,
    social,
    utility,
    fun,
    ai,
    camera,
    audio,
    location,
    weather,
  ];

  static String displayName(String tag) {
    return switch (tag) {
      app => 'Apps',
      template => 'Templates',
      node => 'Nodes',
      _ => tag[0].toUpperCase() + tag.substring(1),
    };
  }
}

/// Canonical backend type strings for supported mini-app node types.
///
/// Flow-control nodes (trigger, loop, conditional, waitFor, transform, filter,
/// merge) were removed — use n8n / HTTP for branching and timing.
class NodeTypeIds {
  NodeTypeIds._();

  // Device
  static const String deviceControl = 'deviceControl';

  // Cloud / integration
  static const String webhookTrigger = 'webhookTrigger';
  static const String httpApi = 'httpApi';
  static const String n8n = 'n8n';
  static const String openclaw = 'openclaw';
  static const String noaAi = 'noaAi';
  static const String aiImageEdit = 'aiImageEdit';

  // AI (legacy — fold into primary cloud nodes on ingest)
  static const String aiText = 'aiText';
  static const String aiImage = 'aiImage';
  static const String aiTool = 'aiTool';
  static const String aiTranslate = 'aiTranslate';

  // Utilities
  static const String tts = 'tts';
  static const String stt = 'stt';
  static const String caption = 'caption';
  static const String playMedia = 'playMedia';
  static const String saveFile = 'saveFile';
  static const String transcribe = 'transcribe';

  /// Phone file picker (image or .txt / .md), picked on every run.
  static const String pickFile = 'pickFile';

  /// Text on Halo that follows the user's voice, a steady pace or the Halo
  /// button. Owns its own mic and on-device speech-to-text.
  static const String teleprompter = 'teleprompter';

  /// What people nearby say, as text on Halo, live. Owns its own mic and
  /// on-device speech-to-text.
  static const String liveCaptions = 'liveCaptions';

  /// Live Captions plus a translation of each finished sentence.
  static const String liveTranslator = 'liveTranslator';

  /// Primary cloud AI nodes — user-facing; legacy types fold into these.
  static const List<String> primaryCloudAi = [noaAi, aiImageEdit];

  /// On-device speech / audio processing (guided editor).
  static const List<String> onDeviceSpeech = [tts, stt];

  /// On-device vision (image → caption via the local VLM).
  static const List<String> onDeviceVision = [caption];

  /// Authoritative list — must match backend `PROGRAM_NODE_TYPES` exactly.
  static const List<String> all = [
    webhookTrigger,
    deviceControl,
    httpApi,
    n8n,
    openclaw,
    noaAi,
    aiImageEdit,
    aiText,
    aiImage,
    aiTool,
    aiTranslate,
    tts,
    stt,
    caption,
    playMedia,
    saveFile,
    transcribe,
    pickFile,
    teleprompter,
    liveCaptions,
    liveTranslator,
  ];
}
