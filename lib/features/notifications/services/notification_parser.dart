import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/core/api/mappers/notification_api_mapper.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

final _log = Logger('NotificationParser');

bool isSyntheticNotificationId(String id) {
  return id.startsWith('fcm_') || id.startsWith('local_');
}

List<InboxNotification> parseNotificationRows(List<Map<String, dynamic>> rows) {
  return rows
      .map((row) => parseNotificationMap(normalizeNotificationApiJson(row)))
      .whereType<InboxNotification>()
      .toList();
}

InboxNotification? parseNotificationMap(Map<String, dynamic> json) {
  if (json['source'] == 'webhook' || json['type'] == 'webhook') {
    return null;
  }

  try {
    const validTypes = {'push', 'in_app', 'toast', 'action'};
    final rawType = json['type'] as String?;
    if (rawType != null) {
      if (!validTypes.contains(rawType) && rawType != 'inApp') {
        try {
          final existing = json['payload'] as String?;
          final Map<String, dynamic> payloadMap =
              existing != null && existing.isNotEmpty
              ? (jsonDecode(existing) as Map<String, dynamic>? ?? {})
              : {};
          payloadMap['notifType'] = rawType;
          json['payload'] = jsonEncode(payloadMap);
        } catch (_) {}
      }

      if (rawType == 'inApp') {
        json['type'] = 'in_app';
      } else if (!validTypes.contains(rawType)) {
        json['type'] = 'in_app';
      }
    }

    const categoryAliases = <String, String>{
      'pve_encounter': 'game',
      'pvp_challenge': 'challenge',
    };
    final rawCategory = json['category'] as String?;
    if (rawCategory != null && categoryAliases.containsKey(rawCategory)) {
      json['category'] = categoryAliases[rawCategory];
    }

    return InboxNotification.fromJson(json);
  } catch (e) {
    _log.warning('Failed to parse notification: $e');
    return null;
  }
}

/// Whether this FCM payload should be mirrored into [notificationsListProvider].
/// Backend invites (`pve_start` / `non_combat`) are mirrored like any other
/// row; only silent payloads without a numeric inbox row id are skipped.
///
/// In-session PvE progress (`pvc_round_result`, `pvc_battle_over`, …) is never
/// mirrored — those are consumed by the encounter overlay, not the inbox.
bool shouldUpsertInboxFromFcm(Map<String, dynamic> data) {
  if (data.isEmpty) {
    return false;
  }
  final flat = flattenNotificationFcmData(data);
  final type = flat['type'] as String? ?? data['type'] as String?;
  final category = flat['category'] as String? ?? data['category'] as String?;
  // Halo silent activity_signal — glasses only, never inbox.
  if (HaloActivityTypes.matches(type: type, category: category)) {
    return false;
  }
  // Friend activity alerts are push + toast only, never inbox rows.
  if (FriendActivityFcmTypes.matches(type: type, category: category)) {
    return false;
  }
  // A wave is a toast only.
  if (type == UserWaveFcmTypes.wave) {
    return false;
  }
  if (isPveSessionProgressInboxType(type)) {
    return false;
  }
  if (!isSilentFcmData(data)) {
    return true;
  }
  return isNumericInboxRowId(inboxNotificationIdFromPayload(flat));
}

bool isSilentFcmData(Map<String, dynamic> data) {
  final silent = data['silent'];
  if (silent == true || silent == 'true') {
    return true;
  }
  final type = data['type'] as String?;
  if (type == 'toast') {
    return data['dismissed'] == true;
  }
  return false;
}

InboxNotification notificationFromFcmData({
  required Map<String, dynamic> data,
  String? title,
  String? body,
  String? messageId,
}) {
  final now = DateTime.now().toIso8601String();
  final flat = flattenNotificationFcmData(data);

  final notifId =
      inboxIdFromFlattenedPayload(flat, messageId: messageId) ??
      'fcm_${messageId ?? now.hashCode}';

  final rawCategory =
      flat['category'] as String? ?? data['category'] as String?;
  final category = rawCategory != null
      ? _parseCategory(rawCategory, data)
      : _detectCategory(data);
  final fcmType = flat['type'] as String?;
  final payloadData = isGameCategoryFcm(data)
      ? gameInboxPayloadFromFcm(data)
      : (Map<String, dynamic>.from(flat)
          ..remove(inAppNotificationIdKey)
          ..remove('category'));
  if (!isGameCategoryFcm(data) && fcmType != null && fcmType.isNotEmpty) {
    payloadData['type'] = fcmType;
  }
  inferChallengeTurnType(payloadData, title: title ?? data['title'] as String?);

  return InboxNotification(
    id: notifId,
    userId: data['userId'] as String? ?? '',
    title: title ?? data['title'] as String? ?? '',
    body: body ?? data['body'] as String? ?? '',
    type: NotificationType.inApp,
    category: category,
    payload: payloadData.isEmpty ? null : jsonEncode(payloadData),
    read: false,
    dismissed: false,
    dismissable: true,
    createdAt: now,
    updatedAt: now,
  );
}

NotificationCategory _parseCategory(String raw, Map<String, dynamic> data) {
  final flat = flattenNotificationFcmData(data);
  final payloadType =
      pvpRoundResolvedEntryType(flat) ?? flat['type'] as String?;
  final fromType = inboxCategoryJsonForPayloadType(
    payloadType,
    apiCategory: raw,
  );
  if (fromType != null && fromType != raw) {
    return _parseCategory(fromType, data);
  }

  return switch (raw) {
    'action' when payloadType == 'challenge_result' =>
      NotificationCategory.challengeResult,
    'game' => NotificationCategory.game,
    'challenge' => NotificationCategory.challenge,
    'challenge_accepted' => NotificationCategory.challengeAccepted,
    'challenge_turn' => NotificationCategory.challengeTurn,
    'challenge_result' => NotificationCategory.challengeResult,
    'challenge_declined' => NotificationCategory.challengeDeclined,
    'social' => NotificationCategory.social,
    'device' => NotificationCategory.device,
    'assistant' => NotificationCategory.assistant,
    'growth_points_daily' => NotificationCategory.assistant,
    'genesis' => NotificationCategory.assistant,
    'miniapp' => NotificationCategory.programRun,
    'store' => NotificationCategory.store,
    'pve_encounter' => NotificationCategory.game,
    'pvp_challenge' => NotificationCategory.challenge,
    _ => _detectCategory(data),
  };
}

NotificationCategory _detectCategory(Map<String, dynamic> data) {
  final flat = flattenNotificationFcmData(data);
  if (isMiniappReviewFcm(data)) {
    return NotificationCategory.programRun;
  }
  if (isMiniappJobFcm(data)) {
    return NotificationCategory.programRun;
  }
  if (flat.containsKey('profile_slug')) {
    return NotificationCategory.game;
  }
  // No category: a resolved round is a turn or a wait, never a new challenge.
  switch (pvpRoundResolvedEntryType(flat)) {
    case 'challenge_turn':
      return NotificationCategory.challengeTurn;
    case 'challenge_accepted':
      return NotificationCategory.challengeAccepted;
  }
  if (flat.containsKey('challenge_id')) {
    return NotificationCategory.challenge;
  }
  final payloadType = flat['type'] as String?;
  if (payloadType == 'challenge_turn' ||
      (data['title'] == 'Your Turn' && flat.containsKey('challenge_id'))) {
    return NotificationCategory.challengeTurn;
  }
  if (data.containsKey('requestId') || data.containsKey('senderId')) {
    return NotificationCategory.social;
  }
  if (data['kind'] == 'program_update') {
    return NotificationCategory.store;
  }
  return NotificationCategory.assistant;
}
