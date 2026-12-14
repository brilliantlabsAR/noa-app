import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/services/pvp_flow_router.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Handles silent PvP FCM copies stored in the game inbox (`pvp_*`, `error`).
class PvpSilentNotificationHandler implements NotificationHandler {
  PvpSilentNotificationHandler(this._ref);

  final Ref _ref;
  final _log = Logger('PvpSilentNotificationHandler');

  @override
  bool canHandle(NotificationVariant variant) =>
      variant is PvpSilentInboxVariant;

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    final v = variant as PvpSilentInboxVariant;
    final payload = _payloadMap(notification.payload);
    if (payload == null) {
      return false;
    }

    // A leftover row from the removed typed-challenge flow: nothing to open.
    if (v.fcmType == GameFcmTypes.pvpGenerationComplete) {
      return true;
    }

    try {
      final encounter = _ref.read(encounterControllerProvider);
      // Kill-state / idle resume only — preserve live combat for mid-match taps.
      if (encounter.status == EncounterStatus.idle &&
          !encounter.isPendingLoad) {
        _ref.read(encounterControllerProvider.notifier).beginPendingEncounter();
      }
      _stageInboxFromNotification(notification);

      final started = await _ref
          .read(pvpFlowRouterProvider)
          .bootstrapFromPayload(payload);

      if (!started) {
        final notifier = _ref.read(encounterControllerProvider.notifier);
        if (notifier.isAwaitingFcmTimeoutDismiss) {
          return true;
        }
        final status = _ref.read(encounterControllerProvider).status;
        if (status == EncounterStatus.idle ||
            _ref.read(encounterControllerProvider).isPendingLoad) {
          notifier.cancelPendingEncounter();
        }
        LocalNotification.showError(
          InteractionConstants.pvpResumeFromNotificationError,
        );
        return false;
      }

      return true;
    } catch (e) {
      _log.warning('PvP silent inbox handle failed: $e');
      _ref.read(encounterControllerProvider.notifier).cancelPendingEncounter();
      LocalNotification.showError(
        InteractionConstants.pvpResumeFromNotificationError,
      );
      return false;
    }
  }

  void _stageInboxFromNotification(InboxNotification notification) {
    if (isSyntheticNotificationId(notification.id)) {
      return;
    }
    final payload = _payloadMap(notification.payload);
    final inboxRowId = effectiveInboxRowIdForGamePost(
      fcmFlat: payload,
      fallbackRowId: notification.id,
    );
    if (inboxRowId == null) {
      return;
    }
    _ref
        .read(encounterControllerProvider.notifier)
        .stageInboxNotification(inboxRowId);
  }

  Map<String, dynamic>? _payloadMap(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }
}
