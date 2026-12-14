import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/non_combat_pve_session_service.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/npc_challenge_payload.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Handles [EncounterVariant] (NPC, non-combat only) notifications.
///
/// Inbox payloads mirror FCM (full snake_case); the non-combat session service
/// loads authoritative state via GET after signals.
class EncounterNotificationHandler implements NotificationHandler {
  final Ref _ref;
  final _log = Logger('EncounterNotificationHandler');

  EncounterNotificationHandler(this._ref);

  @override
  bool canHandle(NotificationVariant variant) => variant is EncounterVariant;

  /// An NPC challenge opened after `expires_at`: the server would answer
  /// 409 `too_far` from here, so show that refusal without the start call.
  bool _refuseExpiredChallenge(
    InboxNotification notification,
    EncounterVariant v,
  ) {
    _log.info('[NPC_CHALLENGE] expired challenge tapped slug=${v.profileSlug}');
    // Not 'too_far': that code replaces the body with "Walk closer to talk"
    // when the NPC is on the map, hiding the expired message.
    _ref.read(nonCombatPveSessionServiceProvider).showStartRefused({
      'code': 'challenge_expired',
      'profile_slug': v.profileSlug,
      'body': InteractionConstants.npcChallengeExpiredMessage,
    });
    return false;
  }

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    final v = variant as EncounterVariant;
    // Only an NPC invite or a non-combat session row opens anything. Saved
    // refusals (`encounter_conflict` "too far"), errors and leftover classic
    // PvC rows share the profile_slug but must never start an encounter —
    // classic PvC is removed.
    final isSessionRow =
        v.fcmType == GameFcmTypes.nonCombatPveRoundResult ||
        v.fcmType == GameFcmTypes.nonCombatPveEncounterStarted;
    if (!v.isNpcInvite && !isSessionRow) {
      _log.info(
        'Encounter row not openable type=${v.fcmType ?? '-'} '
        'slug=${v.profileSlug}',
      );
      return false;
    }
    if (v.isNpcInvite && withNpcChallengeExpiry(notification).isExpired) {
      return _refuseExpiredChallenge(notification, v);
    }
    try {
      final encounterNotifier = _ref.read(encounterControllerProvider.notifier);
      // Session-progress taps must not wipe a live combat overlay.
      if (_shouldBeginPendingForTap(v)) {
        encounterNotifier.beginPendingEncounter();
        // Hide the NPC on map/Home as soon as the invite is opened.
        if (v.profileSlug.trim().isNotEmpty) {
          encounterNotifier.notePveProfileSlug(v.profileSlug);
        }
      } else if (v.profileSlug.trim().isNotEmpty) {
        encounterNotifier.notePveProfileSlug(v.profileSlug);
      }
      _stageInboxFromNotification(notification);

      final payload = _payloadMap(notification.payload);
      final bool started;
      if (v.fcmType == GameFcmTypes.nonCombatPveRoundResult) {
        started = await _resumeNonCombatRoundResult(
          notification: notification,
          variant: v,
          payload: payload,
        );
      } else if (v.fcmType == GameFcmTypes.nonCombatPveEncounterStarted &&
          v.sessionId != null &&
          v.sessionId!.isNotEmpty) {
        started = await _ref
            .read(nonCombatPveSessionServiceProvider)
            .beginFromSession(
              sessionId: v.sessionId!,
              pendingNotificationId: effectiveInboxRowIdForGamePost(
                fcmFlat: payload,
                fallbackRowId: notification.id,
              ),
            );
      } else {
        // NPC invite (session progress types handled above).
        started = await _ref
            .read(nonCombatPveSessionServiceProvider)
            .startAndBegin(
              profileSlug: v.profileSlug,
              notificationId: notification.id,
            );
      }

      if (!started) {
        final encounterNotifier = _ref.read(
          encounterControllerProvider.notifier,
        );
        if (encounterNotifier.isAwaitingFcmTimeoutDismiss) {
          return true;
        }
        encounterNotifier.cancelPendingEncounter();
        LocalNotification.showError(
          InteractionConstants.encounterOpenFromNotificationError,
        );
        return false;
      }

      return true;
    } catch (e) {
      _log.warning('Failed to start PvE encounter from notification: $e');
      _ref.read(encounterControllerProvider.notifier).cancelPendingEncounter();
      LocalNotification.showError(
        InteractionConstants.encounterOpenFromNotificationError,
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

  /// Invites / cold open need the pending gate; mid-session FCM must not reset combat.
  bool _shouldBeginPendingForTap(EncounterVariant v) {
    final type = v.fcmType;
    if (type == GameFcmTypes.nonCombatPveRoundResult ||
        type == GameFcmTypes.nonCombatPveEncounterStarted) {
      final status = _ref.read(encounterControllerProvider).status;
      return status == EncounterStatus.idle;
    }
    return true;
  }

  /// Resume non-combat after FCM tap (incl. kill-state) — same rules as
  /// [GameFcmDispatcher._handleNonCombatRoundResult].
  Future<bool> _resumeNonCombatRoundResult({
    required InboxNotification notification,
    required EncounterVariant variant,
    required Map<String, dynamic>? payload,
  }) async {
    final sessionId = variant.sessionId?.trim();
    if (sessionId == null || sessionId.isEmpty) {
      return false;
    }

    final encounter = _ref.read(encounterControllerProvider);
    final controller = _ref.read(encounterControllerProvider.notifier);
    if (payload != null) {
      controller.stageInboxFromFcmFlat(payload);
    }

    final activeId = encounter.encounterId?.trim();
    final liveNonCombat =
        encounter.isNonCombatPve &&
        encounter.status == EncounterStatus.combat &&
        activeId != null &&
        activeId == sessionId;

    if (liveNonCombat && payload != null) {
      await controller.applyNonCombatRoundResultFromFlat(payload);
      return true;
    }

    if (encounter.status == EncounterStatus.idle || encounter.isPendingLoad) {
      return _ref
          .read(nonCombatPveSessionServiceProvider)
          .beginFromSession(
            sessionId: sessionId,
            pendingNotificationId: effectiveInboxRowIdForGamePost(
              fcmFlat: payload,
              fallbackRowId: notification.id,
            ),
          );
    }

    _log.warning(
      'non_combat round tap ignored — status=${encounter.status} '
      'event=$sessionId active=${activeId ?? '-'}',
    );
    return false;
  }

  Map<String, dynamic>? _payloadMap(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return flattenInAppNotificationEnvelope(decoded);
      }
      if (decoded is Map) {
        return flattenInAppNotificationEnvelope(
          decoded.cast<String, dynamic>(),
        );
      }
    } catch (_) {}
    return null;
  }
}
