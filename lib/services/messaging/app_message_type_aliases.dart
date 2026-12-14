import 'package:noa/core/constants/realtime_types.dart';

/// Maps backend camelCase WS `type` strings to Flutter snake_case constants.
const Map<String, String> appMessageTypeAliases = {
  RealtimeAppMessageTypes.miniappJobCamel: RealtimeAppMessageTypes.miniappJob,
  RealtimeAppMessageTypes.programNodeExecutionCamel:
      RealtimeAppMessageTypes.programNodeExecution,
  RealtimeAppMessageTypes.globalMapUsersCamel:
      RealtimeAppMessageTypes.globalMapUsers,
};

/// Normalizes an app-message `type` to snake_case when a known alias exists.
String normalizeAppMessageType(String? type) {
  if (type == null || type.isEmpty) {
    return '';
  }
  final trimmed = type.trim();
  return appMessageTypeAliases[trimmed] ?? trimmed;
}

/// Whether [type] is a WebSocket control or ack message (not routed to features).
bool isRealtimeControlMessageType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return realtimeNonRouterTypes.contains(type);
}

/// Async job failures reuse wire `type: error` but carry `category: game|genesis`.
///
/// Protocol control errors (`invalid_json`, bare `error` without a feature
/// category) stay on the control plane. Game/genesis errors must reach
/// [AppMessageRouter] so [GameAsyncCoordinator] can complete pending waits.
bool isRoutableAsyncJobErrorEnvelope(Map<String, dynamic> json) {
  final type = json[RealtimePayloadKeys.type]?.toString();
  if (type != RealtimeControlTypes.error) {
    return false;
  }
  final topCategory = json[RealtimePayloadKeys.category]?.toString();
  if (topCategory == 'game' || topCategory == 'genesis') {
    return true;
  }
  final nested = json[RealtimePayloadKeys.data];
  if (nested is Map) {
    final nestedCategory = nested[RealtimePayloadKeys.category]?.toString();
    if (nestedCategory == 'game' || nestedCategory == 'genesis') {
      return true;
    }
  }
  return false;
}
