/// Node config-map keys and runtime sentinel strings for the Guided Editor.
///
/// All string literals that are used as keys into node.config maps, slot-type
/// values, device-category values, or internal editor sentinels must live here.
/// Never scatter raw literals across business-logic files — reference these
/// constants instead so that a key rename is a one-file change.
abstract final class GuidedEditorKeys {
  GuidedEditorKeys._();

  // ── Node config field keys ─────────────────────────────────────────────────

  /// The key under which a node stores its output variable name.
  static const String saveAs = 'saveAs';

  /// The key under which a deviceControl node stores its hardware category.
  static const String category = 'category';

  // ── Auto-fill sentinel keys ────────────────────────────────────────────────

  /// Stored in node.config to track which slot fields the editor auto-filled
  /// (not set by the user). Re-evaluated whenever the graph structure changes.
  static const String autoSlotsKey = '__autoSlots__';

  /// Slot fields the user emptied on purpose — auto-wire must leave them
  /// empty (e.g. no photo on a Display step that should show text).
  static const String userClearedKey = '__userCleared__';

  /// Synthetic node-id sentinel written into [_dirtyNodeIds] when the user
  /// reorders steps. Cleared once the structural API write completes.
  static const String reorderSentinel = '__reorder__';

  // ── Slot field names ───────────────────────────────────────────────────────

  static const String textInputPath = 'textInputPath';
  static const String imageInputPath = 'imageInputPath';
  static const String audioInputPath = 'audioInputPath';
  static const String audioKey = 'audioKey';
  static const String inputPath = 'inputPath';

  // ── Slot data-type values ──────────────────────────────────────────────────
  // These are the string values stored in [_slotFieldTypes], each matching a
  // ContextVarDataType that the context-variable picker understands.

  static const String slotTypeText = 'text';
  static const String slotTypeImage = 'image';
  static const String slotTypeAudio = 'audio';
  static const String slotTypeAny = 'any';

  /// Canonical mapping: slot field name → required data type.
  /// Used by both [_autoFillInputSlots] and [_reAutoFillAllNodes].
  static const Map<String, String> slotFieldTypes = {
    textInputPath: slotTypeText,
    imageInputPath: slotTypeImage,
    audioInputPath: slotTypeAudio,
    audioKey: slotTypeAudio,
    inputPath: slotTypeAny,
  };

  // ── Device category values ─────────────────────────────────────────────────
  // Must stay in sync with [DeviceCategory] enum values in program_constants.dart.

  static const String categoryCamera = 'camera';
  static const String categoryMicrophone = 'microphone';
  static const String categoryImu = 'imu';
  static const String categoryDisplay = 'display';
  static const String categoryBattery = 'battery';
  static const String categoryConnectivity = 'connectivity';
  static const String categoryLocation = 'location';

  /// Fallback category when config['category'] is absent.
  static const String defaultCategory = categoryDisplay;
}
