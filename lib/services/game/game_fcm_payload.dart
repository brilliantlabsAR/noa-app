import 'dart:async';

import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/game/pve_session_fields.dart';

/// Max wait after an async game enqueue before [isGameFcmWaitTimeout] applies.
const Duration gameFcmWaitDuration = Duration(seconds: 60);

/// True when [GameAsyncCoordinator.waitFor] exceeded its deadline.
bool isGameFcmWaitTimeout(Object error) {
  if (error is TimeoutException) {
    return true;
  }
  final message = error.toString();
  return message.contains('Timed out waiting for FCM');
}

/// Merges top-level FCM fields with nested `data` for routing (ids + type only).
///
/// Game narrative, scores, and session bodies must come from GET after the signal.
/// See [GameFcmRouting] and [GameAuthoritativeFetch].
Map<String, dynamic> flattenGameFcmData(Map<String, dynamic> raw) {
  final merged = Map<String, dynamic>.from(raw);
  final nested = raw['data'];
  if (nested is Map) {
    merged.addAll(nested.cast<String, dynamic>());
  }
  return merged;
}

String? gameFcmType(Map<String, dynamic> raw) {
  final flat = flattenGameFcmData(raw);
  return flat['type'] as String?;
}

bool isClientGameFcmType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return GameFcmTypes.clientHandled.contains(type);
}

bool isGameCategoryFcm(Map<String, dynamic> raw) {
  final category = raw['category'] as String?;
  return category == 'game';
}

/// Async job id from game FCM / inbox (snake_case or legacy camelCase from backend).
int? gameJobRequestId(Map<String, dynamic> map) {
  final raw = map['job_request_id'] ?? map['jobRequestId'];
  if (raw is int) {
    return raw;
  }
  if (raw is String) {
    return int.tryParse(raw.trim());
  }
  return null;
}

/// Long invite / bubble copy — never the short [challenge_name] title.
String? gameChallengeDescription(Map<String, dynamic> map) {
  return pveString(map, 'challenge_description') ?? pveString(map, 'body');
}

/// Short game title for "game of Y" — never NPC name, never long description.
String? gameChallengeTitle(Map<String, dynamic> map) {
  return pveString(map, 'challenge_name') ?? pveString(map, 'encounter_name');
}

/// PvE / non-combat **accept Y/N bubble only** — prefer FCM/inbox narrative [body]
/// over short [challenge_name] (e.g. "Good vs Evil").
///
/// Does not change [gameChallengeDescription] (PvP / other flows).
String? pveAcceptYnBubbleText(
  Map<String, dynamic> map, {
  String? notificationBody,
}) {
  final outer = notificationBody?.trim();
  if (outer != null && outer.isNotEmpty) {
    return outer;
  }
  final nestedBody = pveString(map, 'body');
  if (nestedBody != null && nestedBody.isNotEmpty) {
    return nestedBody;
  }
  final desc = pveString(map, 'challenge_description');
  if (desc != null && desc.isNotEmpty) {
    return desc;
  }
  return pveString(map, 'challenge_name');
}
