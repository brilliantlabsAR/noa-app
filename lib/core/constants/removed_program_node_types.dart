import 'package:noa/core/utils/case_normalize.dart';

/// Node types dropped from the mini-app product.
///
/// Flow control belongs in n8n; Narrative AI was retired in favour of NoaAI.
///
/// Graph ingest strips these from loaded programs. They are not in
/// [NodeTypeIds.all] or backend `PROGRAM_NODE_TYPES`.
abstract final class RemovedProgramNodeTypes {
  RemovedProgramNodeTypes._();

  static const Set<String> ids = {
    'trigger',
    'narrativeAi',
    'waitFor',
    'loop',
    'conditional',
    'transform',
    'filter',
    'merge',
    // Legacy aliases / snake_case stored in old graphs
    'deviceEvent',
    'device_event',
    'wait',
    'wait_for',
    'narrative_ai',
  };

  static bool matches(String? rawType) {
    if (rawType == null) {
      return false;
    }
    final trimmed = rawType.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (ids.contains(trimmed)) {
      return true;
    }
    final camel = CaseNormalize.snakeToCamel(trimmed);
    if (ids.contains(camel)) {
      return true;
    }
    final legacy = CaseNormalize.legacyTypeAliases[camel];
    if (legacy != null && ids.contains(legacy)) {
      return true;
    }
    return false;
  }
}
