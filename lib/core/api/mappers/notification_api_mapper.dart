import 'dart:convert';

import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';

/// Normalizes REST notification JSON into the shape expected by [InboxNotification].
Map<String, dynamic> normalizeNotificationApiJson(Map<String, dynamic> json) {
  final id = json['id'] ?? json[r'$id'];
  final userId = json['userId'] ?? json['user_id'];
  final createdAt =
      json['createdAt'] ?? json[r'$createdAt'] ?? json['created_at'];
  final updatedAt =
      json['updatedAt'] ?? json[r'$updatedAt'] ?? json['updated_at'];
  final read = json['read'] ?? json['is_read'];
  final dismissed = json['dismissed'] ?? json['is_dismissed'];

  final normalized = <String, dynamic>{
    ...json,
    r'$id': id?.toString() ?? '',
    'userId': userId?.toString() ?? '',
    r'$createdAt': createdAt?.toString() ?? DateTime.now().toIso8601String(),
    r'$updatedAt':
        updatedAt?.toString() ??
        createdAt?.toString() ??
        DateTime.now().toIso8601String(),
  };

  if (read != null) {
    normalized['read'] = read == true || read == 'true';
  }
  if (dismissed != null) {
    normalized['dismissed'] = dismissed == true || dismissed == 'true';
  }

  Map<String, dynamic>? flatPayload;
  if (json['data'] is Map ||
      json['metadata'] is Map ||
      (json['type'] is String && (json['type'] as String).isNotEmpty)) {
    flatPayload = flattenInAppNotificationEnvelope(json);
    normalized['payload'] = jsonEncode(flatPayload);
  }

  final payloadType =
      (flatPayload != null ? pvpRoundResolvedEntryType(flatPayload) : null) ??
      flatPayload?['type'] as String? ??
      json['type'] as String?;
  final mappedCategory = inboxCategoryJsonForPayloadType(
    payloadType,
    apiCategory: json['category'] as String?,
  );
  if (mappedCategory != null) {
    normalized['category'] = mappedCategory;
  } else if (isPvcFcmType(payloadType) ||
      isNonCombatInviteType(payloadType) ||
      isPveStartInviteType(payloadType)) {
    normalized['category'] = 'game';
  }

  return normalized;
}
