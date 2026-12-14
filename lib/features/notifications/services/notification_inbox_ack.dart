import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Optimistic UI removal only — no server PATCH.
void localDismissInboxById(dynamic ref, String? notificationId) {
  if (notificationId == null || notificationId.isEmpty) {
    return;
  }
  ref
      .read(locallyDismissedNotificationsProvider.notifier)
      .localDismiss(notificationId);
}

/// Hides every inbox row for the same friend [requestId] (FCM/API twins).
void localDismissInboxFriendRequestId(dynamic ref, String requestId) {
  final target = requestId.trim();
  if (target.isEmpty) {
    return;
  }
  for (final notification in ref.read(notificationsListProvider).items) {
    final variant = NotificationVariant.parse(notification);
    if (variant is FriendRequestVariant && variant.requestId.trim() == target) {
      localDismissInboxById(ref, notification.id);
    }
  }
}

/// Hides every inbox row for the same PvP [challengeId] (FCM synth + API twins).
void localDismissInboxChallengeId(dynamic ref, String challengeId) {
  final target = challengeId.trim();
  if (target.isEmpty) {
    return;
  }
  for (final notification in ref.read(notificationsListProvider).items) {
    final variant = NotificationVariant.parse(notification);
    final id = switch (variant) {
      final ChallengeVariant v => v.challengeId.trim(),
      final ChallengeAcceptedVariant v => v.challengeId?.trim() ?? '',
      final ChallengeTurnVariant v => v.challengeId.trim(),
      final ChallengeResultVariant v => v.challengeId.trim(),
      _ => '',
    };
    if (id == target) {
      localDismissInboxById(ref, notification.id);
    }
  }
}

/// Marks the notification read on the server (`notificationMarkRead`) and
/// removes it from the home stack immediately.
Future<void> acknowledgeInboxNotification(
  dynamic ref,
  InboxNotification notification,
) async {
  await acknowledgeInboxById(ref, notification.id);
}

/// Finds a pending friend-request row id sent by [senderUserId] from the inbox.
String? resolveFriendRequestIdFromInbox(dynamic ref, String senderUserId) {
  final target = senderUserId.trim();
  if (target.isEmpty) {
    return null;
  }
  for (final notification in ref.read(notificationsListProvider).items) {
    final variant = NotificationVariant.parse(notification);
    if (variant is FriendRequestVariant &&
        variant.senderId.trim() == target &&
        variant.requestId.trim().isNotEmpty) {
      return variant.requestId.trim();
    }
  }
  return null;
}

/// Removes the first inbox row whose program/job id matches [jobRequestId].
Future<void> acknowledgeInboxProgramJob(
  dynamic ref,
  String jobRequestId,
) async {
  if (jobRequestId.isEmpty) {
    return;
  }
  for (final notification in ref.read(notificationsListProvider).items) {
    final variant = NotificationVariant.parse(notification);
    if (variant is! ProgramRunVariant) {
      continue;
    }
    if (variant.jobRequestId == jobRequestId) {
      await acknowledgeInboxNotification(ref, notification);
      return;
    }
  }
}

/// Parses [payload] and acks when it contains [in_app_notification_id].
///
/// Used when FCM carries a persisted inbox row id (not only `fcm_job_*`).
Future<void> acknowledgeInboxFromFcmPayload(
  dynamic ref,
  Map<String, dynamic> payload,
) async {
  final id = inboxNotificationIdFromPayload(payload);
  await acknowledgeInboxById(ref, id);
}

/// Best-effort ack by notification id string (FCM / encounter pending id).
///
/// Always removes from the local list when present; never throws if absent.
Future<void> acknowledgeInboxById(dynamic ref, String? notificationId) async {
  if (notificationId == null || notificationId.isEmpty) {
    return;
  }

  InboxNotification? matched;
  for (final notification in ref.read(notificationsListProvider).items) {
    if (notification.id == notificationId) {
      matched = notification;
      break;
    }
  }

  ref
      .read(locallyDismissedNotificationsProvider.notifier)
      .localDismiss(notificationId);

  if (isSyntheticNotificationId(notificationId)) {
    return;
  }

  // Always PATCH — local `read` can lag the server, and invite rows are often
  // already removed via [localDismiss] before this ack runs (matched == null).
  if (matched == null || !matched.read) {
    await ref.read(notificationServiceProvider).markAsRead(notificationId);
  }
}
