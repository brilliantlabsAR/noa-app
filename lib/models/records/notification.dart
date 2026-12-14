// ignore_for_file: invalid_annotation_target
import 'package:freezed_annotation/freezed_annotation.dart';

part 'notification.freezed.dart';
part 'notification.g.dart';

/// Notification type determines how the notification is delivered
enum NotificationType {
  @JsonValue('push')
  push,
  @JsonValue('in_app')
  inApp,
  @JsonValue('toast')
  toast,
  @JsonValue('action')
  action,
}

/// Notification category determines the source/context of the notification
enum NotificationCategory {
  @JsonValue('device')
  device,
  @JsonValue('game')
  game,
  @JsonValue('assistant')
  assistant,
  @JsonValue('social')
  social,
  @JsonValue('challenge')
  challenge,
  @JsonValue('challenge_accepted')
  challengeAccepted,
  @JsonValue('challenge_turn')
  challengeTurn,
  @JsonValue('challenge_result')
  challengeResult,
  @JsonValue('challenge_declined')
  challengeDeclined,

  /// MiniApp Store: sent to installers when the creator publishes a new version.
  @JsonValue('store')
  store,
  @JsonValue('app')
  app,

  /// Program editor / VibeCode run status (FCM-driven).
  @JsonValue('program_run')
  programRun,
}

@freezed
sealed class InboxNotification with _$InboxNotification {
  const InboxNotification._();

  const factory InboxNotification({
    @JsonKey(name: '\$id') required String id,
    required String userId,
    required String title,
    String? body,
    @Default(NotificationType.inApp) NotificationType type,
    @Default(NotificationCategory.assistant) NotificationCategory category,

    /// Optional extra payload (typically JSON-encoded string).
    ///
    /// NOTE: This is intentionally NOT named `data` because some legacy rows
    /// use the top-level `data` key internally.
    String? payload,
    @Default(false) bool read,
    @Default(false) bool dismissed,
    @Default(true) bool dismissable,
    String? actionUrl,
    String? expiresAt,
    String? messageId,
    @JsonKey(name: '\$createdAt') required String createdAt,
    @JsonKey(name: '\$updatedAt') required String updatedAt,
  }) = _InboxNotification;

  factory InboxNotification.fromJson(Map<String, dynamic> json) =>
      _$InboxNotificationFromJson(json);

  /// Whether this notification has expired
  bool get isExpired {
    if (expiresAt == null) {
      return false;
    }
    final expiry = DateTime.tryParse(expiresAt!);
    if (expiry == null) {
      return false;
    }
    return DateTime.now().isAfter(expiry);
  }

  /// Whether this notification is still active (not read, dismissed, or expired)
  bool get isActive => !read && !dismissed && !isExpired;

  /// True when title or body has text worth showing in a home bubble.
  ///
  /// Blank WS/FCM synth rows (empty title + body) must not render as empty
  /// white bubbles; title-only rows are still allowed.
  bool get hasDisplayableBubbleContent {
    if (title.trim().isNotEmpty) {
      return true;
    }
    return body?.trim().isNotEmpty ?? false;
  }
}
