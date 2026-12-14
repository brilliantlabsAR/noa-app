import 'package:material_ui/material_ui.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Base contract for all notification action handlers.
///
/// Implementations live next to the feature they serve:
/// - `features/game/notifications/encounter_notification_handler.dart`
/// - `features/game/notifications/pvp_notification_handler.dart`
/// - `features/world/notifications/friend_notification_handler.dart`
abstract class NotificationHandler {
  /// Returns `true` if this handler can process [variant].
  bool canHandle(NotificationVariant variant);

  /// Executes the action for [notification] whose parsed content is [variant].
  ///
  /// [context] is required only for handlers that present modal UI (e.g. the
  /// friend-request bottom sheet). Pass `null` when no `BuildContext` is
  /// available.
  ///
  /// Returns `true` if the action was started successfully.
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  });
}
