import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/services/game/game_mode_gate.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/utils/location.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/non_combat_pve_session_service.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/npc_challenge_payload.dart';
import 'package:noa/features/world/services/map_presence_store.dart';

final _log = Logger('NpcMapInviteLauncher');

/// Starts a non-combat encounter from a Local map NPC tap — the same as
/// tapping a matching inbox invite (no Y/N prompt; only PvP asks).
abstract final class NpcMapInviteLauncher {
  NpcMapInviteLauncher._();

  /// [onHint] shows "Walk N m closer" under the NPC — passed in by the marker
  /// notifier, whose own `ref` must not read its own provider (Riverpod
  /// asserts on a provider reading itself).
  static Future<bool> tryStart(
    Ref ref,
    FriendLocation npc, {
    void Function(String userId, String hint)? onHint,
  }) async {
    // Every NPC tap comes here (see WorldMarkerTapPolicy): the invite / no
    // invite split below decides what happens.
    if (!npc.isNpc) {
      return false;
    }
    if (!ensureGameModeForFeature(ref.read)) {
      return false;
    }

    final allowed = await ensureGenesisCompletedForFeature(ref);
    if (!allowed) {
      return false;
    }

    // Invites live in memory for this session only; after an app restart the
    // badge can outlive them — reload the saved ones before giving up.
    final inboxMatch =
        _findMatchingInvite(ref, npc) ?? await _restoreSavedInvite(ref, npc);
    EncounterVariant? variant;
    if (inboxMatch != null) {
      final parsed = NotificationVariant.parse(inboxMatch);
      if (parsed is EncounterVariant) {
        variant = parsed;
      }
    }
    // Only an NPC challenge (not expired) waives distance. No invite, or a
    // saved walk-past invite (no `challenge`, never expires): start straight
    // away when the player is in reach (the server checks the same fix
    // against the pin), otherwise tell them to walk closer. The walk-past row
    // still rides along so the start acks it — its push cannot replay later.
    if (variant == null || !isNpcChallengeRow(inboxMatch!)) {
      return _startWithoutInvite(
        ref,
        npc,
        savedInvite: inboxMatch,
        onHint: onHint,
      );
    }

    // Invites send profile_slug (e.g. "milton"). Map placements send that
    // value as username/avatar_name — user_id is a UUID, not the PvE slug.
    final fromMap = npc.profileSlug?.trim() ?? '';
    final slug = variant.profileSlug.trim().isNotEmpty
        ? variant.profileSlug.trim()
        : (fromMap.isNotEmpty ? fromMap : npc.userId.trim());
    if (slug.isEmpty) {
      _log.warning('NPC nudge tap missing profile slug');
      return false;
    }

    // Non-combat is a quiz, not a challenge to accept: start it straight
    // away, the same as tapping the invite notification. Only PvP asks Y/N.
    _log.info(
      '[NPC_CHALLENGE] Starting from invite slug=$slug '
      'type=${variant.fcmType ?? '-'} '
      'inbox=${inboxMatch.id}',
    );
    return _start(ref, slug, savedInvite: inboxMatch);
  }

  /// Stages [savedInvite] (hidden from the home stack now, acked on the
  /// server once the quiz opens) and sends the start.
  static Future<bool> _start(
    Ref ref,
    String slug, {
    required InboxNotification? savedInvite,
  }) {
    final encounter = ref.read(encounterControllerProvider.notifier);
    if (savedInvite != null) {
      encounter.stageInboxNotification(
        effectiveInboxRowIdForGamePost(fallbackRowId: savedInvite.id),
      );
    }
    encounter.notePveProfileSlug(slug);
    return ref
        .read(nonCombatPveSessionServiceProvider)
        .startAndBegin(
          profileSlug: slug,
          notificationId: savedInvite?.id ?? '',
        );
  }

  static Future<bool> _startWithoutInvite(
    Ref ref,
    FriendLocation npc, {
    required InboxNotification? savedInvite,
    void Function(String userId, String hint)? onHint,
  }) async {
    final slug = (npc.profileSlug?.trim().isNotEmpty ?? false)
        ? npc.profileSlug!.trim()
        : npc.userId.trim();
    if (slug.isEmpty) {
      _log.warning('NPC tap without invite missing profile slug');
      return false;
    }
    final metersToGo = await _metersToGo(ref, npc, slug);
    if (metersToGo != null) {
      // Under the NPC's own name on the map, not a toast.
      onHint?.call(
        npc.userId,
        InteractionConstants.npcWalkCloserHint(metersToGo),
      );
      return false;
    }
    return _start(ref, slug, savedInvite: savedInvite);
  }

  /// Meters left to walk before a tap on [npc] can start it, or null when
  /// it would start now: an NPC challenge invite, an open challenge / live
  /// encounter on its pin, in reach, or no position to measure (the server
  /// decides). For a label before the tap; the tap runs [tryStart].
  /// [reloadSavedInvites]: also reload saved invites (first check only —
  /// live ones arrive over the socket).
  static Future<int?> walkCloserMeters(
    Ref ref,
    FriendLocation npc, {
    bool reloadSavedInvites = true,
  }) async {
    if (!npc.isNpc) {
      return null;
    }
    // Same lookup as [tryStart]: saved invites reload after a restart
    // (skipped while the list is fresh).
    final invite =
        _findMatchingInvite(ref, npc) ??
        (reloadSavedInvites ? await _restoreSavedInvite(ref, npc) : null);
    if (invite != null &&
        NotificationVariant.parse(invite) is EncounterVariant &&
        isNpcChallengeRow(invite)) {
      return null;
    }
    final slug = (npc.profileSlug?.trim().isNotEmpty ?? false)
        ? npc.profileSlug!.trim()
        : npc.userId.trim();
    return _metersToGo(ref, npc, slug);
  }

  /// Distance rule shared by [walkCloserMeters] and the no-invite start.
  static Future<int?> _metersToGo(
    Ref ref,
    FriendLocation npc,
    String slug,
  ) async {
    // The pin says the NPC's challenge is still open, or an encounter with
    // it is live: the server starts (or names the live session to reopen)
    // from any distance, so let it decide.
    final pin = _readPin(npc, slug);
    final nudge = pin != null && pin.npcHasNudgeAt(DateTime.now());
    // The server already refused this very nudge as too_far (a stale `!`):
    // measure like any NPC rather than open the encounter to be refused again.
    final refusedNudge =
        pin != null &&
        nudge &&
        _tooFarNudges[npc.userId] == _nudgeSignature(pin);
    if (nudge && !refusedNudge) {
      _log.info(
        '[NPC_CHALLENGE] ${npc.name}: open challenge / live encounter — '
        'starting without distance check',
      );
      return null;
    }
    // Same limits the start request uses; without a fresh fix, measure from
    // the map's own position rather than opening the encounter blind (that
    // flashed the loading overlay and ended in the server's too_far).
    final mapLocation = ref.read(mapUserLocationNotifierProvider.notifier);
    final fix =
        await Location.freshLastKnownPosition(
          maxAge: LocationConstants.npcReachFixMaxAge,
          maxAccuracyMeters: LocationConstants.npcReachFixMaxAccuracyMeters,
        ) ??
        ref.read(mapUserLocationNotifierProvider).value ??
        mapLocation.lastWalkFix;
    final distance = fix == null
        ? null
        : Geolocator.distanceBetween(
            fix.latitude,
            fix.longitude,
            npc.latitude,
            npc.longitude,
          );
    final tooFar =
        distance != null &&
        distance > LocationConstants.npcEncounterReachMeters;
    _log.info(
      '[INVITE_RESTORE] ${npc.name}: '
      '${refusedNudge ? 'stale nudge (server said too_far)' : 'no invite'} — '
      'distance=${distance?.toStringAsFixed(0) ?? '?'} m '
      'accuracy=${fix?.accuracy.toStringAsFixed(0) ?? '?'} m '
      '${tooFar ? 'walk closer' : 'in reach'}',
    );
    if (!tooFar) {
      return null;
    }
    return (distance -
            (LocationConstants.npcEncounterReachMeters -
                LocationConstants.npcEncounterReachMarginMeters))
        .ceil();
  }

  /// Pin nudge signatures the server refused as `too_far`, by NPC userId.
  /// A new challenge or session changes the signature, so a fresh `!` is
  /// trusted again.
  static final Map<String, String> _tooFarNudges = {};

  static FriendSearchUser? _readPin(FriendLocation npc, String slug) =>
      MapPresenceStore.readOne(MapPresenceBucket.local, npc.userId) ??
      MapPresenceStore.readLocalNpc(slug);

  static String _nudgeSignature(FriendSearchUser pin) =>
      '${pin.npcChallengeExpiresAt?.toIso8601String() ?? '-'}|'
      '${pin.npcEncounterActive}|${pin.npcActiveSessionId ?? '-'}';

  /// The server refused a start with [npc] as `too_far`. If its pin still
  /// shows the `!`, that nudge waived nothing: later reach checks measure
  /// distance instead of trusting it. [serverFlat] is logged so the server's
  /// own distance (if sent) can be compared with ours.
  static void noteServerTooFar(
    FriendLocation npc, {
    Map<String, dynamic>? serverFlat,
  }) {
    final slug = (npc.profileSlug?.trim().isNotEmpty ?? false)
        ? npc.profileSlug!.trim()
        : npc.userId.trim();
    final pin = _readPin(npc, slug);
    final nudge = pin != null && pin.npcHasNudgeAt(DateTime.now());
    _log.info(
      '[NPC_CHALLENGE] ${npc.name}: server too_far '
      '(pin nudge=$nudge'
      '${pin == null ? '' : ' sig=${_nudgeSignature(pin)}'}) '
      'server=${serverFlat ?? '-'}',
    );
    if (pin != null && nudge) {
      _tooFarNudges[npc.userId] = _nudgeSignature(pin);
    }
  }

  static Future<InboxNotification?> _restoreSavedInvite(
    Ref ref,
    FriendLocation npc,
  ) async {
    final notifications = ref.read(notificationsListProvider.notifier);
    // Reloaded recently: the in-memory list already has every saved invite
    // (live ones arrive over the socket), so skip the ~1 s REST call.
    if (notifications.gameInvitesFresh) {
      _log.info('[INVITE_RESTORE] ${npc.name}: recent reload — no invite');
      return null;
    }
    try {
      await notifications.restoreGameInvites().timeout(
        const Duration(seconds: 4),
      );
    } catch (e) {
      _log.warning('Saved invite reload failed (using map pin): $e');
      return null;
    }
    final match = _findMatchingInvite(ref, npc);
    _log.info(
      '[INVITE_RESTORE] ${npc.name}: '
      '${match != null ? 'invite found' : 'no saved invite — map pin fallback'}',
    );
    return match;
  }

  static InboxNotification? _findMatchingInvite(Ref ref, FriendLocation npc) {
    final items = ref.read(notificationsListProvider).items;
    for (final n in items) {
      final variant = NotificationVariant.parse(n);
      // Only a real invite (challenge or walk-past). Saved refusals ("too far"),
      // round results ("The story has progressed.") and errors carry the same
      // profile_slug but are not invites.
      if (variant is! EncounterVariant || !variant.isNpcInvite) {
        continue;
      }
      // An expired NPC challenge no longer waives distance — fall through
      // to the walk-up path instead of a start the server refuses.
      if (withNpcChallengeExpiry(n).isExpired) {
        continue;
      }
      if (_encounterMatchesNpc(variant, npc)) {
        return n;
      }
    }
    return null;
  }

  static bool _encounterMatchesNpc(EncounterVariant v, FriendLocation npc) {
    final slug = v.profileSlug.trim().toLowerCase();
    final id = npc.userId.trim().toLowerCase();
    final mapSlug = npc.profileSlug?.trim().toLowerCase() ?? '';
    final name = npc.name.trim().toLowerCase();
    if (slug.isNotEmpty) {
      if (slug == id ||
          (mapSlug.isNotEmpty && slug == mapSlug) ||
          (name.isNotEmpty && slug == name)) {
        return true;
      }
    }
    final profileName = v.profileName?.trim().toLowerCase();
    if (profileName != null && profileName.isNotEmpty) {
      if (profileName == id ||
          (mapSlug.isNotEmpty && profileName == mapSlug) ||
          profileName == name) {
        return true;
      }
    }
    return false;
  }
}
