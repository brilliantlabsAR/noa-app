import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/avatar/genesis/notifications/genesis_hatch_notification_handler.dart';
import 'package:noa/features/avatar/notifications/growth_points_daily_notification_handler.dart';
import 'package:noa/features/game/notifications/encounter_notification_handler.dart';
import 'package:noa/features/game/notifications/pvp_notification_handler.dart';
import 'package:noa/features/game/notifications/pvp_silent_notification_handler.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/program_run_notification_handler.dart';
import 'package:noa/features/programs/notifications/program_review_notification_handler.dart';
import 'package:noa/features/programs/notifications/program_update_notification_handler.dart';
import 'package:noa/features/world/notifications/friend_notification_handler.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Dispatches a notification to the first [NotificationHandler] that can
/// handle its parsed [NotificationVariant].
///
/// Handler priority (first match wins):
///   1. [EncounterNotificationHandler] — PvE game encounters
///   2. [PvpNotificationHandler]       — all PvP challenge variants
///   3. [FriendNotificationHandler]    — social / friend flow
///   4. [ProgramUpdateNotificationHandler] — store app version push → API refresh
///   5. [ProgramRunNotificationHandler] — VibeCode build status (FCM)
class NotificationHandlerRegistry {
  final List<NotificationHandler> _handlers;
  final _log = Logger('NotificationHandlerRegistry');

  NotificationHandlerRegistry(this._handlers);

  /// Parses [notification] into a variant and delegates to the matching
  /// handler, or returns `false` if no handler claims the variant.
  Future<bool> dispatch(
    InboxNotification notification, {
    BuildContext? context,
  }) async {
    final variant = NotificationVariant.parse(notification);
    final handler = _handlers.firstWhereOrNull((h) => h.canHandle(variant));

    if (handler == null) {
      _log.info(
        'No handler registered for variant: ${variant.runtimeType} $notification',
      );
      return false;
    }

    return handler.handle(notification, variant, context: context);
  }
}

/// Riverpod provider for [NotificationHandlerRegistry].
///
/// Kept alive so the handler instances are not re-created on every dispatch.
/// To add a new handler, add it to the list below — no other file needs to
/// change.
final notificationHandlerRegistryProvider =
    Provider<NotificationHandlerRegistry>((ref) {
      return NotificationHandlerRegistry([
        GenesisHatchNotificationHandler(ref),
        GrowthPointsDailyNotificationHandler(ref),
        PvpSilentNotificationHandler(ref),
        EncounterNotificationHandler(ref),
        PvpNotificationHandler(ref),
        FriendNotificationHandler(ref),
        ProgramUpdateNotificationHandler(ref),
        ProgramReviewNotificationHandler(ref),
        ProgramRunNotificationHandler(ref),
      ]);
    });
