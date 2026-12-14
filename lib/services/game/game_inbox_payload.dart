import 'dart:convert';

import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/services/game/game_fcm_payload.dart'
    show flattenGameFcmData, gameJobRequestId;
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';

/// Shallow copy for inbox/FCM payloads (API + FCM use snake_case keys).
Map<String, dynamic> normalizeGamePayloadKeys(Map<String, dynamic> flat) {
  return Map<String, dynamic>.from(flat);
}

/// REST row [type] values that describe delivery channel, not payload semantics.
const inboxDeliveryChannelTypes = {
  'in_app',
  'inApp',
  'push',
  'toast',
  'action',
};

bool isInboxDeliveryChannelType(String? type) {
  return type != null && inboxDeliveryChannelTypes.contains(type);
}

/// Merges REST list row top-level fields with nested [data].
Map<String, dynamic> flattenInAppNotificationEnvelope(
  Map<String, dynamic> row,
) {
  final merged = Map<String, dynamic>.from(row);
  merged.remove('data');
  // REST rows use top-level type for delivery channel (in_app); semantic type
  // lives in metadata — drop channel type so metadata.type can merge in.
  final topType = row['type'] as String?;
  if (isInboxDeliveryChannelType(topType)) {
    merged.remove('type');
  }
  final nested = row['data'];
  if (nested is Map) {
    merged.addAll(nested.cast<String, dynamic>());
  }
  final metadata = row['metadata'];
  if (metadata is Map) {
    for (final entry in metadata.cast<String, dynamic>().entries) {
      merged.putIfAbsent(entry.key, () => entry.value);
    }
  }
  final relatedUser = row['related_user'];
  if (relatedUser is Map) {
    final ru = relatedUser.cast<String, dynamic>();
    merged.putIfAbsent('friendId', () => ru['userId']);
    merged.putIfAbsent('senderId', () => ru['userId']);
    merged.putIfAbsent('senderName', () => ru['name'] ?? ru['username']);
    merged.putIfAbsent('senderAvatar', () => ru['avatar']);
    merged.putIfAbsent('senderAvatarId', () => ru['avatarId']);
    merged.putIfAbsent('senderAvatarVersion', () => ru['avatarVersion']);
  }
  _mergeFriendSubjectUser(merged, row['user'] ?? merged['user']);
  // Prefer semantic payload type from metadata/data; do not let REST delivery
  // channel type (in_app, push, …) overwrite genesis_hatch_completed, etc.
  if (topType != null &&
      topType.isNotEmpty &&
      !isInboxDeliveryChannelType(topType)) {
    merged['type'] = topType;
  }
  inferChallengeTurnType(merged, title: row['title'] as String?);
  return normalizePvpInboxPayload(normalizeGamePayloadKeys(merged));
}

/// Merges top-level FCM keys, nested `data`, and Django `payload` / `metadata` envelopes.
Map<String, dynamic> flattenNotificationFcmData(Map<String, dynamic> raw) {
  final merged = flattenGameFcmData(raw);

  final envelope = raw['payload'];
  if (envelope is Map) {
    merged.addAll(
      flattenInAppNotificationEnvelope(envelope.cast<String, dynamic>()),
    );
  } else if (envelope is String && envelope.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(envelope);
      if (decoded is Map) {
        merged.addAll(
          flattenInAppNotificationEnvelope(decoded.cast<String, dynamic>()),
        );
      }
    } catch (_) {}
  }

  final metadata = raw['metadata'];
  if (metadata is Map) {
    for (final entry in metadata.entries) {
      merged.putIfAbsent(entry.key, () => entry.value);
    }
  } else if (metadata is String && metadata.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(metadata);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          merged.putIfAbsent(entry.key, () => entry.value);
        }
      }
    } catch (_) {}
  }

  // A phone push has no envelope: its `user` row sits at the top level.
  _mergeFriendSubjectUser(merged, merged['user']);

  return normalizePvpInboxPayload(merged);
}

/// Friend FCM/WS (`_friend_event_data`) embeds the subject under camelCase
/// `user`. Over FCM every nested value is JSON text, so a Map-only read lost
/// the sender's avatar and the request sheet fell back to the embryo. The
/// decoded row is written back so later readers get a Map too.
void _mergeFriendSubjectUser(Map<String, dynamic> merged, Object? subject) {
  final Map<String, dynamic> u;
  if (subject is Map) {
    u = subject.cast<String, dynamic>();
  } else if (subject is String && subject.trim().isNotEmpty) {
    final decoded = pvpJsonObject({'user': subject}, 'user');
    if (decoded == null) {
      return;
    }
    u = decoded;
    merged['user'] = u;
  } else {
    return;
  }
  merged.putIfAbsent('friendId', () => u['userId']);
  merged.putIfAbsent('senderId', () => u['userId']);
  merged.putIfAbsent('senderName', () => u['name'] ?? u['username']);
  merged.putIfAbsent('senderAvatar', () => u['avatar']);
  merged.putIfAbsent('senderAvatarId', () => u['avatarId']);
  merged.putIfAbsent('senderAvatarVersion', () => u['avatarVersion']);
}

String? notificationFcmType(Map<String, dynamic> raw) {
  final flat = flattenNotificationFcmData(raw);
  return flat['type'] as String?;
}

bool isMiniappJobFcm(Map<String, dynamic> raw) {
  if (isMiniappReviewFcm(raw)) {
    return false;
  }
  final rawType = normalizeAppMessageType(raw['type']?.toString());
  if (rawType == RealtimeAppMessageTypes.miniappWebhookReceived) {
    return false;
  }
  final flat = flattenNotificationFcmData(raw);
  final type = normalizeAppMessageType(flat['type'] as String?);
  if (type == RealtimeAppMessageTypes.miniappWebhookReceived) {
    return false;
  }
  final requestType =
      flat['requestType'] as String? ?? raw['requestType'] as String?;
  final category = flat['category'] as String? ?? raw['category'] as String?;
  if (type == InboxFcmTypes.miniappJob || category == 'miniapp') {
    return true;
  }
  // Foreground/background pushes from miniapp_service use `requestType: miniapp`
  // (see NOA FCM logs) without `type: miniapp_job`.
  if (requestType == 'miniapp' || requestType == InboxFcmTypes.miniappJob) {
    return true;
  }
  // Terminal status push with job + program ids but no typed envelope.
  final jobId = (flat['jobRequestId'] ?? flat['job_request_id'] ?? '')
      .toString()
      .trim();
  final programId = (flat['programId'] ?? flat['program_id'] ?? '')
      .toString()
      .trim();
  final status = (flat['status'] ?? '').toString().trim();
  if (jobId.isNotEmpty && programId.isNotEmpty && status.isNotEmpty) {
    final looksGame =
        category == 'game' ||
        (type.isNotEmpty && type != InboxFcmTypes.miniappJob);
    if (!looksGame) {
      return true;
    }
  }
  return false;
}

bool isFriendFcm(Map<String, dynamic> raw) {
  final flat = flattenNotificationFcmData(raw);
  final type = notificationFcmType(raw);
  if (type == InboxFcmTypes.friendRequest ||
      type == InboxFcmTypes.friendRequestAccepted ||
      type == InboxFcmTypes.friendRequestRejected ||
      InboxFcmTypes.relationshipRowEvents.contains(type)) {
    return true;
  }
  return flat.containsKey('requestId') &&
      (flat.containsKey('senderId') || flat.containsKey('friendId'));
}

/// Same flatten/normalize as REST for silent game FCM upserts.
Map<String, dynamic> gameInboxPayloadFromFcm(Map<String, dynamic> raw) {
  final flat = normalizeGamePayloadKeys(flattenNotificationFcmData(raw));
  final payload = Map<String, dynamic>.from(flat)
    ..remove(inAppNotificationIdKey);
  return payload;
}

/// Stable inbox id when backend sends job request id.
String? inboxIdFromFlattenedPayload(
  Map<String, dynamic> payload, {
  String? messageId,
}) {
  final notificationId = inboxNotificationIdFromPayload(payload);
  if (notificationId != null) {
    return notificationId;
  }
  final jobId = gameJobRequestId(payload);
  if (jobId != null) {
    return 'fcm_job_$jobId';
  }
  if (messageId != null && messageId.isNotEmpty) {
    return 'fcm_$messageId';
  }
  return null;
}

String? gameInboxIdFromFcm(Map<String, dynamic> raw, {String? messageId}) {
  return inboxIdFromFlattenedPayload(
    gameInboxPayloadFromFcm(raw),
    messageId: messageId,
  );
}

/// Entry type for a `challenge_round_resolved` opened from a push tap, inbox
/// row or map avatar (no live overlay): `your_turn` → `challenge_turn`
/// (continue match), otherwise `challenge_accepted` (waiting view). Null for
/// any other payload.
String? pvpRoundResolvedEntryType(Map<String, dynamic> flat) {
  if (flat['type'] != GameFcmTypes.challengeRoundResolved) {
    return null;
  }
  return pveBool(flat, 'your_turn') ? 'challenge_turn' : 'challenge_accepted';
}

void inferChallengeTurnType(Map<String, dynamic> payload, {String? title}) {
  final roundResolvedEntry = pvpRoundResolvedEntryType(payload);
  if (roundResolvedEntry != null) {
    payload['type'] = roundResolvedEntry;
    if (roundResolvedEntry == 'challenge_accepted') {
      // Waiting view reads defender_*; the player we wait on is awaiting_*.
      final awaitingId = pveString(payload, 'awaiting_user_id');
      final awaitingName = pveString(payload, 'awaiting_name');
      if (awaitingId != null) {
        payload.putIfAbsent('defender_id', () => awaitingId);
      }
      if (awaitingName != null) {
        payload.putIfAbsent('defender_name', () => awaitingName);
      }
    }
    return;
  }
  final existing = payload['type'] as String?;
  if (existing != null && existing.isNotEmpty) {
    return;
  }
  final phase = pveString(payload, 'phase');
  final existingType = payload['type'] as String?;
  if (existingType != null && existingType.startsWith('pvp_')) {
    return;
  }
  if (title == 'Your Turn' || phase == 'responder_turn') {
    payload['type'] = 'challenge_turn';
  }
}

bool isPvpFcmType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return const {
    GameFcmTypes.pvpGenerationComplete,
    GameFcmTypes.pvpChallengeAccepted,
    GameFcmTypes.pvpChallengeDecline,
    GameFcmTypes.pvpActionComplete,
    GameFcmTypes.pvpBattleOver,
    GameFcmTypes.challengeCancelled,
    GameFcmTypes.challengeExpired,
    GameFcmTypes.error,
  }.contains(type);
}

bool isPvcFcmType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return const {
    GameFcmTypes.pvcChallengeReceived,
    GameFcmTypes.pvcChallengeDeclined,
    GameFcmTypes.pvcEncounterStarted,
    GameFcmTypes.pvcRoundResult,
    GameFcmTypes.pvcBattleOver,
    GameFcmTypes.pveStart,
  }.contains(type);
}

bool isNonCombatPveFcmType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return const {
    GameFcmTypes.nonCombatPveEncounterStarted,
    GameFcmTypes.nonCombatPveRoundResult,
    GameFcmTypes.nonCombatInvite,
  }.contains(type);
}

/// In-session PvE/non-combat signals — not user-facing inbox invites.
///
/// These often arrive with persist + titles like "Your Turn" / "You Win" and
/// must not linger in the home stack after the match (handled in-overlay).
bool isPveSessionProgressInboxType(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  return const {
    GameFcmTypes.pvcEncounterStarted,
    GameFcmTypes.pvcRoundResult,
    GameFcmTypes.pvcBattleOver,
    GameFcmTypes.nonCombatPveEncounterStarted,
    GameFcmTypes.nonCombatPveRoundResult,
  }.contains(type);
}

/// Maps API payload [type] to inbox [NotificationCategory] json value.
String? inboxCategoryJsonForPayloadType(String? type, {String? apiCategory}) {
  switch (type) {
    case 'genesis_hatch_completed':
      return 'assistant';
    case GrowthFcmTypes.growthPoints:
    case GrowthFcmTypes.growthPointsDaily:
      return 'assistant';
    case InboxFcmTypes.miniappJob:
      return 'program_run';
    case InboxFcmTypes.friendRequest:
    case InboxFcmTypes.friendRequestAccepted:
    case InboxFcmTypes.friendRequestRejected:
      return 'social';
    case 'challenge_created':
      return 'challenge';
    case 'challenge_accepted':
      return 'challenge_accepted';
    case 'challenge_turn':
      return 'challenge_turn';
    case 'challenge_result':
      return 'challenge_result';
    case 'challenge_declined':
      return 'challenge_declined';
    case GameFcmTypes.pveStart:
    case GameFcmTypes.nonCombatInvite:
      return 'game';
    default:
      if (isPvpFcmType(type) ||
          isPvcFcmType(type) ||
          isNonCombatPveFcmType(type)) {
        return 'game';
      }
      return apiCategory;
  }
}

bool isGameFcmType(String? type) {
  return isPvpFcmType(type) ||
      isPvcFcmType(type) ||
      isNonCombatPveFcmType(type);
}
