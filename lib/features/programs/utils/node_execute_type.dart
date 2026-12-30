import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/utils/case_normalize.dart';

/// Canonical node type for backend execute API, logging, and wiring.
///
/// Folds legacy ids (`aiText`, `aiImage`, …) into the 3 primary cloud nodes.
abstract final class NodeExecuteType {
  NodeExecuteType._();

  /// Backend `POST .../execute/` `node.type` and MiniApp log type lines.
  static String catalog(String? rawType, [Map<String, dynamic>? config]) {
    return ProgramConstants.normalizeType(rawType, config ?? const {});
  }

  /// True when upstream output is primarily text for display / playMedia wiring.
  static bool producesTextOutput(
    String nodeType, [
    Map<String, dynamic>? config,
  ]) {
    final t = catalog(nodeType, config);
    if (t == NodeTypeIds.pickFile) {
      return _picksText(config);
    }
    return t == NodeTypeIds.noaAi ||
        t == NodeTypeIds.stt ||
        t == NodeTypeIds.caption ||
        t == NodeTypeIds.teleprompter ||
        t == NodeTypeIds.liveCaptions ||
        t == NodeTypeIds.liveTranslator;
  }

  static bool _picksText(Map<String, dynamic>? config) =>
      config?['fileKind']?.toString() == PickFileKind.text.value;

  /// True when upstream JSON (HTTP / webhook) can feed display text slots.
  static bool producesJsonTextOutput(String nodeType) {
    final t = catalog(nodeType);
    return t == NodeTypeIds.httpApi ||
        t == NodeTypeIds.n8n ||
        t == NodeTypeIds.openclaw ||
        t == NodeTypeIds.webhookTrigger;
  }

  /// True when upstream output may include image bytes.
  static bool producesImageOutput(
    String nodeType, [
    Map<String, dynamic>? config,
  ]) {
    final t = catalog(nodeType, config);
    if (t == NodeTypeIds.aiImageEdit) {
      return true;
    }
    if (t == NodeTypeIds.pickFile) {
      return !_picksText(config);
    }
    if (t == NodeTypeIds.deviceControl) {
      return config?['category']?.toString() == 'camera';
    }
    return false;
  }

  static bool isPrimaryCloudAi(
    String nodeType, [
    Map<String, dynamic>? config,
  ]) {
    return CaseNormalize.primaryCloudAiTypes.contains(
      catalog(nodeType, config),
    );
  }
}
