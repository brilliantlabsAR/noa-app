import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// [GrowthPointsDailyVariant] — reload profile and open Attributes (Growth HUD).
class GrowthPointsDailyNotificationHandler implements NotificationHandler {
  final Ref _ref;
  final _log = Logger('GrowthPointsDailyNotificationHandler');

  GrowthPointsDailyNotificationHandler(this._ref);

  @override
  bool canHandle(NotificationVariant variant) {
    return variant is GrowthPointsDailyVariant;
  }

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    if (variant is! GrowthPointsDailyVariant) {
      return false;
    }

    _log.info('Opening Attributes for growth_points id=${notification.id}');
    unawaited(acknowledgeInboxNotification(_ref, notification));

    try {
      await _ref.read(profileProvider.notifier).reload();
    } catch (e) {
      _log.warning('Profile reload after growth tap failed: $e');
    }

    _ref.read(growthHudOpenProvider.notifier).open();
    return true;
  }
}
