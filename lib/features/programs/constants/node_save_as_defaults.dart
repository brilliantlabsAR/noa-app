/// Default `saveAs` variable names written into a node's config when it is
/// first created.  These become the context-variable keys that downstream
/// nodes reference (e.g. `{{apiResponse}}`).
///
/// Centralised here so every place that initialises or resets a node config
/// referencing a default output key uses the same string — a refactor only
/// requires editing one file.
abstract final class NodeSaveAsDefaults {
  NodeSaveAsDefaults._();

  static const String apiResponse = 'apiResponse';
  static const String aiText = 'aiText';
  static const String aiImage = 'aiImage';
  static const String translation = 'translation';
  static const String aiToolResult = 'aiToolResult';
  static const String imageBytes = 'imageBytes';
  static const String noaResult = 'noaResult';
  static const String triggerData = 'triggerData';
  static const String eventData = 'eventData';
  static const String fileInfo = 'fileInfo';
  static const String filteredData = 'filteredData';
  static const String transformedData = 'transformedData';
  static const String openclawResult = 'openclawResult';
  static const String webhookPayload = 'webhookPayload';
}
