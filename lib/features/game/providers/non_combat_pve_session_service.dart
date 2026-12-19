import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/services/game/game_mode_gate.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/utils/location.dart';
import 'package:noa/core/utils/quota_api_error.dart';
import 'package:noa/core/utils/signed_url_expiry.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/models/game/encounter_models.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Line under the NPC's name for a refused start (`encounter_conflict` or a
/// refused enqueue). `too_far` gets the short "walk closer" line (the name is
/// already the first line); anything else the server's own copy, with a
/// local fallback when the server sent none. `cooldown` (the player finished
/// an encounter with this NPC moments ago) is final like `too_far`: never
/// retried, never reopened.
String nonCombatStartRefusedHint(Map<String, dynamic> flat) {
  final code = pveString(flat, 'code');
  if (code == 'too_far') {
    return InteractionConstants.npcWalkCloserHint(0);
  }
  final message = pveString(flat, 'body') ?? pveString(flat, 'message');
  if (message != null && message.isNotEmpty) {
    return message;
  }
  if (code == 'cooldown') {
    return InteractionConstants.npcCooldownRefused;
  }
  return InteractionConstants.npcStartRefused;
}

/// Async non-combat PvE: FCM = job done, `GET /api/game/non_combat_pve/session/{id}/` = truth.

final nonCombatPveSessionServiceProvider = Provider<NonCombatPveSessionService>(
  (ref) {
    return NonCombatPveSessionService(ref);
  },
);

class NonCombatPveSessionService {
  NonCombatPveSessionService(this._ref);

  final Ref _ref;

  final _log = Logger('NonCombatPveSessionService');

  GameRepository get _repo => _ref.read(gameRepositoryProvider);

  /// NPC portrait URLs, best first: [payloadUrl] (invite / session), the map
  /// pin for [profileSlug], then any saved invite for it. A bundled asset (the
  /// embryo placeholder) never counts — an NPC is never drawn as an embryo.
  ///
  /// Image URLs are signed for 60 minutes. A saved invite or cached map pin
  /// can carry one that has expired (loads as 403), so those are skipped and
  /// the next source is used.
  List<String> npcImageUrls({String? profileSlug, String? payloadUrl}) {
    final urls = <String>[];
    var expired = 0;
    final now = DateTime.now();
    void add(String? url) {
      final trimmed = url?.trim() ?? '';
      if (trimmed.isEmpty ||
          isLocalAvatarAssetPath(trimmed) ||
          urls.contains(trimmed)) {
        return;
      }
      if (isSignedUrlExpired(trimmed, now: now)) {
        expired++;
        return;
      }
      urls.add(trimmed);
    }

    // Only a primary and one fallback are drawn — stop once both are known.
    const wanted = 2;
    add(payloadUrl);
    final slug = profileSlug?.trim().toLowerCase() ?? '';
    if (slug.isNotEmpty && urls.length < wanted) {
      add(_ref.read(mapPresenceProvider.notifier).npcAvatarForSlug(slug));
      for (final n in _ref.read(notificationsListProvider).items) {
        if (urls.length >= wanted) {
          break;
        }
        final v = NotificationVariant.parse(n);
        if (v is EncounterVariant &&
            v.profileSlug.trim().toLowerCase() == slug) {
          add(v.npcAvatarUrl);
        }
      }
    }
    if (urls.isEmpty) {
      _log.warning(
        '[NPC_IMAGE] no image for slug=${slug.isEmpty ? '-' : slug} '
        'expired=$expired',
      );
    } else if (expired > 0) {
      _log.info(
        '[NPC_IMAGE] slug=$slug skipped $expired expired signed URL(s)',
      );
    }
    return urls;
  }

  /// Shows the server's copy for a refused start (`encounter_conflict`, e.g.
  /// `too_far`). Also used when the refusal lands after the start wait gave up.
  void showStartRefused(Map<String, dynamic> flat) {
    final message = pveString(flat, 'body') ?? pveString(flat, 'message');
    final code = pveString(flat, 'code');
    _log.info(
      'Non-combat start refused code=$code '
      'slug=${pveString(flat, 'profile_slug') ?? '-'}',
    );
    // Under the NPC's name on the map, not a toast.
    final hint = nonCombatStartRefusedHint(flat);
    if (code == 'cooldown') {
      // The server hides this NPC's `!` while the cooldown runs; a pin still
      // showing it is stale, so re-read the Local pins (debounced).
      unawaited(_ref.read(mapPresenceProvider.notifier).refreshAfterPvpEvent());
    }
    final slug = (pveString(flat, 'profile_slug') ?? '').trim().toLowerCase();
    final npc = slug.isEmpty
        ? null
        : _ref
              .read(mapPresenceProvider)
              .users
              .where(
                (u) =>
                    u.isNpc &&
                    (u.username.trim().toLowerCase() == slug ||
                        u.userId.trim().toLowerCase() == slug),
              )
              .firstOrNull;
    if (npc != null) {
      final pin = code == 'too_far'
          ? _ref
                .read(mapViewportUsersProvider)
                .value
                ?.where((u) => u.userId == npc.userId)
                .firstOrNull
          : null;
      if (pin != null) {
        _ref.read(mapMarkerUiProvider.notifier).npcRefusedTooFar(pin, flat);
        return;
      }
      _ref
          .read(mapMarkerUiProvider.notifier)
          .showSelectedHint(npc.userId, hint);
      return;
    }
    // NPC not on the map (rare): nowhere to anchor the line.
    LocalNotification.showInfo(
      message != null && message.isNotEmpty ? message : hint,
    );
  }

  Future<bool> startAndBegin({
    required String profileSlug,
    required String notificationId,
  }) async {
    final trimmedSlug = profileSlug.trim();
    if (trimmedSlug.isEmpty) {
      _log.warning('startAndBegin: missing profile_slug');
      return false;
    }
    if (!ensureGameModeForFeature(_ref.read)) {
      return false;
    }

    final controller = _ref.read(encounterControllerProvider.notifier);

    controller.beginPendingEncounter();
    controller.notePveProfileSlug(trimmedSlug);

    final coordinator = _ref.read(gameAsyncCoordinatorProvider.notifier);
    Future<GameFcmEvent>? pendingWait;
    try {
      final fcmFuture = pendingWait = coordinator.waitFor(
        expectedTypes: const {
          GameFcmTypes.nonCombatPveEncounterStarted,
          GameFcmTypes.encounterConflict,
          GameFcmTypes.error,
        },
        timeout: gameFcmWaitDuration,
      );

      final fix = await Location.freshLastKnownPosition(
        maxAge: LocationConstants.npcReachFixMaxAge,
        maxAccuracyMeters: LocationConstants.npcReachFixMaxAccuracyMeters,
      );
      final enqueue = await _repo.nonCombatPveStart(
        profileSlug: trimmedSlug,
        inAppNotificationId: GameRepository.parseInAppNotificationId(
          effectiveInboxRowIdForGamePost(fallbackRowId: notificationId),
        ),
        lat: fix?.latitude,
        long: fix?.longitude,
      );

      if (!enqueue.success) {
        _log.warning(
          'Non-combat start enqueue failed: ${enqueue.message} '
          'code=${enqueue.code ?? '-'}',
        );
        coordinator.cancelPendingWait(fcmFuture);
        controller.cancelPendingEncounter();
        // Refused with copy (`question_unavailable`: "<NPC> is lost in
        // thought. Try again in a moment."): under the NPC on the map, and
        // a second tap retries. No session was created.
        if (enqueue.code != null || enqueue.message.trim().isNotEmpty) {
          showStartRefused({
            'code': enqueue.code,
            'body': enqueue.message,
            'profile_slug': trimmedSlug,
          });
        }
        return false;
      }

      final event = await fcmFuture;

      // The player closed the loading overlay (header X) while the start was
      // on its way: the session is live on the server (the pin says so and a
      // tap reopens it), but nothing opens behind their back now.
      if (!_ref.read(encounterControllerProvider).isPendingLoad) {
        _log.info('[NPC_START] closed before the reply — not opening');
        return true;
      }

      if (event.type == GameFcmTypes.encounterConflict) {
        // `encounter_active` names the session already open with this player:
        // reopen it instead of refusing (the app lost it — killed, closed).
        if (await reopenActiveFromRefusal(event.flat)) {
          return true;
        }
        // Not an error and not retryable (`too_far`: the player has to move;
        // `cooldown`: this NPC was just finished, come back later).
        // Handled here, so callers do not add their own error toast.
        controller.cancelPendingEncounter();
        showStartRefused(event.flat);
        return true;
      }

      if (event.type == GameFcmTypes.error) {
        _ref
            .read(encounterControllerProvider.notifier)
            .handleGameFcmError(event);
        return false;
      }

      _ref
          .read(encounterControllerProvider.notifier)
          .stageInboxFromFcmFlat(event.flat);

      final sessionId = event.sessionId;

      // Started event that is a refusal (`success: false`, e.g.
      // `question_unavailable`): show the server copy, allow a retry.
      if (event.flat['success'] == false &&
          (sessionId == null || sessionId.isEmpty)) {
        controller.cancelPendingEncounter();
        showStartRefused(event.flat);
        return false;
      }

      if (sessionId == null || sessionId.isEmpty) {
        _log.warning('non_combat_pve_encounter_started missing session_id');
        controller.cancelPendingEncounter();
        return false;
      }

      final inboxRowId = effectiveInboxRowIdForGamePost(
        fcmFlat: event.flat,
        fallbackRowId: notificationId,
        stagedRowId: _ref
            .read(encounterControllerProvider)
            .pendingEncounterNotificationId,
      );

      // The started event carries the same scene the session GET returns;
      // opening from it saves a round trip (~1 s). GET stays the fallback
      // when the event cannot rebuild the scene exactly.
      final fromEvent = nonCombatSessionFromStartedEvent(event.flat);
      _log.info(
        '[NPC_START] session=$sessionId open from '
        '${fromEvent != null ? 'started event' : 'session GET'}',
      );
      final opened = fromEvent != null
          ? await _openSession(
              fromEvent,
              sessionId: sessionId,
              pendingNotificationId: inboxRowId,
              openerFallback: pveString(event.flat, 'carryover_text'),
            )
          : await beginFromSession(
              sessionId: sessionId,
              pendingNotificationId: inboxRowId,
              openerFallback: pveString(event.flat, 'carryover_text'),
            );
      if (!opened) {
        // _openSession already told the player why; drop the loading overlay.
        controller.cancelPendingEncounter();
        return false;
      }
      // The invite is used: mark its row read so it cannot come back as a
      // Y/N prompt after a restart. The map (!) follows the server's pin.
      if (isNumericInboxRowId(notificationId)) {
        unawaited(acknowledgeInboxById(_ref, notificationId));
      }
      return true;
    } catch (e) {
      _log.warning('Failed to start non-combat session: $e');

      if (isGameFcmWaitTimeout(e)) {
        controller.dismissEncounterAfterFcmTimeout();

        return true;
      }

      // The POST threw before the job existed: stop the wait, or it times
      // out unobserved a minute later.
      final wait = pendingWait;
      if (wait != null) {
        coordinator.cancelPendingWait(wait);
      }

      // Quota (402): the upgrade prompt is the whole answer — handled, so
      // callers do not add their own error toast.
      if (showGameQuotaErrorIfNeeded(e, _ref)) {
        controller.cancelPendingEncounter();
        return true;
      }

      controller.cancelPendingEncounter();
      return false;
    }
  }

  /// An `encounter_active` refusal carries the live session (`session_id`,
  /// `encounter_type`, `session_profile_slug`): reopen it by id. Only a
  /// non-combat session can be reopened — combat is retired. False when the
  /// refusal names no reopenable session, or the GET fails.
  Future<bool> reopenActiveFromRefusal(Map<String, dynamic> flat) async {
    if (pveString(flat, 'code') != 'encounter_active') {
      return false;
    }
    final sessionId = pveString(flat, 'session_id');
    final type = pveString(flat, 'encounter_type');
    if (sessionId == null || sessionId.isEmpty || type != 'non_combat_pve') {
      return false;
    }
    final slug =
        pveString(flat, 'session_profile_slug') ??
        pveString(flat, 'profile_slug');
    _log.info('[NPC_START] encounter_active → reopen session=$sessionId');
    final controller = _ref.read(encounterControllerProvider.notifier);
    if (_ref.read(encounterControllerProvider).status == EncounterStatus.idle) {
      controller.beginPendingEncounter();
    }
    if (slug != null && slug.isNotEmpty) {
      controller.notePveProfileSlug(slug);
    }
    final opened = await beginFromSession(sessionId: sessionId);
    if (!opened) {
      controller.cancelPendingEncounter();
    }
    return opened;
  }

  Future<bool> beginFromSession({
    required String sessionId,
    String? pendingNotificationId,
    String? openerFallback,
  }) async {
    try {
      final session = await _repo.getNonCombatPveSession(sessionId);
      return await _openSession(
        session,
        sessionId: sessionId,
        pendingNotificationId: pendingNotificationId,
        openerFallback: openerFallback,
      );
    } catch (e) {
      _log.warning('beginFromSession failed: $e');

      return false;
    }
  }

  /// Opens the encounter from a session map — the GET body, or the same
  /// shape rebuilt from the started event ([nonCombatSessionFromStartedEvent]).
  Future<bool> _openSession(
    Map<String, dynamic> session, {
    required String sessionId,
    String? pendingNotificationId,
    String? openerFallback,
  }) async {
    final payload = EncounterPayload.fromJson(
      _buildEncounterJson(session, openerFallback: openerFallback),
    );
    final opener = payload.opponent.openerDialogue?.trim() ?? '';
    final movePrompt = _movePromptFor(session);
    final encounter =
        (session['encounter'] as Map?)?.cast<String, dynamic>() ?? const {};
    final options = pveStringList(encounter, 'options');
    // A player-made NPC delivers its creator's message as is: no question.
    final isMessage =
        pveString(encounter, 'interaction_type') ==
        InteractionConstants.playerNpcMessageType;

    if (opener.isEmpty) {
      _log.warning('Non-combat session missing opener: keys=${session.keys}');
      LocalNotification.showError(InteractionConstants.nonCombatSceneLoadError);
      _ref.read(encounterControllerProvider.notifier).cancelPendingEncounter();
      return false;
    }

    final controller = _ref.read(encounterControllerProvider.notifier);
    final inboxRowId = effectiveInboxRowIdForGamePost(
      fallbackRowId: pendingNotificationId,
      stagedRowId: _ref
          .read(encounterControllerProvider)
          .pendingEncounterNotificationId,
    );

    return controller.beginNonCombatPveSession(
      payload,
      sessionId: sessionId,
      opener: opener,
      movePrompt: movePrompt,
      // One option is not a choice — fall back to voice / text input.
      options: options != null && options.length >= 2 ? options : null,
      isMessage: isMessage,
      pendingNotificationId: inboxRowId,
    );
  }

  /// Input placeholder for the opening turn: the server cue, plus the unit an
  /// estimate is graded in (`grading_mode: estimate`) — that hint used to ride
  /// in the bubble and must not be lost now the bubble drops the cue.
  String? _movePromptFor(Map<String, dynamic> data) {
    final encounterBlock =
        (data['encounter'] as Map?)?.cast<String, dynamic>() ?? const {};
    final gradingMode =
        pveString(encounterBlock, 'grading_mode') ??
        pveString(data, 'grading_mode');
    final estimateUnit =
        pveString(encounterBlock, 'estimate_unit') ??
        pveString(data, 'estimate_unit');
    final serverPrompt = pveString(data, 'prompt');
    if (gradingMode != 'estimate' || estimateUnit == null) {
      return serverPrompt;
    }
    return [
      ?serverPrompt,
      InteractionConstants.nonCombatEstimateUnitHint.replaceFirst(
        '%1',
        estimateUnit,
      ),
    ].join(' ');
  }

  Map<String, dynamic> _buildEncounterJson(
    Map<String, dynamic> data, {
    String? openerFallback,
  }) {
    final profile = (data['profile'] as Map?)?.cast<String, dynamic>() ?? {};

    // Session GET nests encounter fields under `encounter`; start/push
    // payloads are flat.
    final encounterBlock =
        (data['encounter'] as Map?)?.cast<String, dynamic>() ?? const {};
    final scene = nonCombatSceneWithStageDirection(
      scene:
          pveString(data, 'opener') ??
          pveString(data, 'carryover_text') ??
          pveString(data, 'npc_move') ??
          openerFallback?.trim() ??
          '',
      sceneSetup:
          pveString(encounterBlock, 'scene_setup') ??
          pveString(data, 'scene_setup'),
    );
    // `prompt` is the input placeholder only; the bubble is the scene.
    final openerDialogue = pveBubbleText(carryover: scene);

    final encounterName =
        pveString(encounterBlock, 'encounter_name') ??
        pveString(data, 'encounter_name');

    final npcName = pveString(profile, 'name') ?? 'Unknown';
    final interactionType =
        pveString(encounterBlock, 'interaction_type') ??
        pveString(data, 'interaction_type');
    final isAdvice = interactionType == InteractionConstants.adviceType;

    final images = npcImageUrls(
      profileSlug:
          pveString(profile, 'slug') ??
          _ref.read(encounterControllerProvider).pveProfileSlug,
      payloadUrl: _cleanImageUrl(pveString(profile, 'image_url')),
    );

    return {
      'userId': pveString(data, 'user_id'),

      'opponent': {
        'name': npcName,

        'introDialogue': scene.isNotEmpty ? scene : null,

        'openerDialogue': openerDialogue,

        'challengeName': ?encounterName,

        // A favour, not a game: "Milton needs your advice for another player".
        if (isAdvice)
          'challengeDescription': InteractionConstants.adviceIntro(npcName),

        'imageUrl': images.firstOrNull,

        'fallbackImageUrl': ?images.elementAtOrNull(1),
      },
    };
  }

  static String? _cleanImageUrl(String? url) {
    if (url == null || url.isEmpty) {
      return null;
    }

    return url
        .replaceAll('&mode=admin', '')
        .replaceAll('?mode=admin&', '?')
        .replaceAll('?mode=admin', '');
  }
}
