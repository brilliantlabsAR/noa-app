import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/game/game_fcm_payload.dart'
    show flattenGameFcmData;

bool isGenesisCategoryFcm(Map<String, dynamic> raw) {
  final category = raw['category'];
  if (category == 'genesis') {
    return true;
  }
  final flat = flattenGameFcmData(raw);
  return flat['category'] == 'genesis';
}

String? genesisFcmType(Map<String, dynamic> raw) {
  final flat = flattenGameFcmData(raw);
  return flat['type'] as String?;
}

bool isGenesisClientFcmType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return GenesisFcmTypes.clientHandled.contains(type);
}

/// Distinguishes successive genesis interact FCMs that reuse the same inbox id.
///
/// Without this, [AppMessageDeduper] / [GameAsyncCoordinator] treat step 2+ as
/// duplicates of step 1 when `in_app_notification_id` is stable → wait hangs
/// and Genesis thinking dots never clear.
String genesisInteractProgressKey(Map<String, dynamic> flat) {
  final type = flat['type']?.toString() ?? '';
  if (!GenesisFcmTypes.clientHandled.contains(type)) {
    return '';
  }
  final step = flat['onboarding_step']?.toString() ?? '';
  final next = flat['next_onboarding_step']?.toString() ?? '';
  final state = flat['state']?.toString() ?? '';
  final scenario = flat['scenario']?.toString() ?? '';
  final system = flat['system_response']?.toString() ?? '';
  return '$step|$next|$state|${scenario.hashCode}|${system.hashCode}';
}
