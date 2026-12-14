import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/standby_coordinator.dart';

final _log = Logger('GameInviteHaloCard');

/// What an invite puts on the glass: the inviter's portrait under [name],
/// the line above it (a wave for an NPC, "X challenges you ⚔️" for PvP).
typedef GameInviteCard = ({String avatarUrl, String name});

/// Incoming game invite → the inviter's portrait on the Halo glass.
///
/// NPC invite: the NPC's avatar under its name. PvP challenge: the
/// challenger's avatar under their name. Only on an idle glass
/// ([DisplayController.showGameInviteCard]); the phone notification is
/// unchanged either way. Shows in standby too: Halo is woken briefly for
/// the card and put back, like the idle ❤️ greeting. Never during the
/// charging sleep.
abstract final class GameInviteHaloCard {
  /// Card hold on the glass plus margin before a standby wake is undone.
  static const _glanceHold = Duration(seconds: 11);

  static bool _inFlight = false;

  /// The card for [variant], or null when it is not an invite to [myUserId].
  /// `challenge_created` reaches the challenger too (category `challenge`):
  /// their own challenge is the wizard's card, not an invite.
  static GameInviteCard? cardFor(
    NotificationVariant variant, {
    required String myUserId,
  }) {
    final String? avatarUrl;
    final String name;
    if (variant is EncounterVariant && variant.isNpcInvite) {
      avatarUrl = variant.npcAvatarUrl;
      name = InteractionConstants.npcInviteHalo;
    } else if (variant is ChallengeVariant) {
      final challenger = variant.challengerId.trim();
      if (challenger.isNotEmpty && challenger == myUserId.trim()) {
        return null;
      }
      avatarUrl = variant.challengerAvatar;
      final who = variant.challengerName?.trim() ?? '';
      name = InteractionConstants.pvpChallengeHalo(who);
    } else {
      return null;
    }
    if (avatarUrl == null || avatarUrl.trim().isEmpty) {
      return null;
    }
    return (avatarUrl: avatarUrl.trim(), name: name);
  }

  static void maybeShow(Ref ref, InboxNotification inbox) {
    final card = cardFor(
      NotificationVariant.parse(inbox),
      myUserId: ref.read(userIdProvider) ?? '',
    );
    if (card == null) {
      return;
    }
    unawaited(
      show(
        ref,
        text: card.name,
        portrait: () => loadPvcNpcAvatarBytes(card.avatarUrl),
      ),
    );
  }

  /// Puts [portrait] with [text] above it on an idle glass for a few
  /// seconds, waking standby for it. Shared by game invites and the story's
  /// "chapter ready". Skipped while an encounter is open, or once [wanted]
  /// says no.
  static Future<void> show(
    Ref ref, {
    required String text,
    required Future<Uint8List?> Function() portrait,
    bool Function()? wanted,
  }) async {
    if (_inFlight) {
      _log.info('card "$text" skipped — another card in flight');
      return;
    }
    // An encounter already open owns the glass; opening this one later
    // sends its own portrait.
    bool stillWanted() {
      try {
        return ref.mounted &&
            ref.read(encounterControllerProvider).status ==
                EncounterStatus.idle &&
            (wanted?.call() ?? true);
      } catch (e) {
        // A side effect of a message: never let it break the handling.
        _log.fine('card "$text" skipped — state unreadable: $e');
        return false;
      }
    }

    if (!stillWanted()) {
      return;
    }
    if (ref.read(haloChargingSleepProvider).isAsleep) {
      _log.info('invite card skipped — charging sleep');
      return;
    }
    final standbyPhase = ref.read(standbyCoordinatorProvider).phase;
    if (standbyPhase == StandbyCoordinatorPhase.entering ||
        standbyPhase == StandbyCoordinatorPhase.waking) {
      _log.info('invite card skipped — standby changing');
      return;
    }
    _inFlight = true;
    final standby = ref.read(standbyCoordinatorProvider.notifier);
    var wokeFromStandby = false;
    try {
      final bytes = await portrait();
      if (bytes == null || bytes.isEmpty || !stillWanted()) {
        return;
      }
      if (standby.isInStandby) {
        if (!await standby.wakeForGlance()) {
          _log.info('invite card skipped — standby wake refused');
          return;
        }
        wokeFromStandby = true;
      }
      final shown = await ref
          .read(displayControllerProvider.notifier)
          .showGameInviteCard(bytes, text, stillWanted: stillWanted);
      _log.info(
        'invite card ${shown ? 'shown' : 'not shown'} text="$text"'
        '${wokeFromStandby ? ' (woke from standby)' : ''}',
      );
      if (shown && wokeFromStandby) {
        await Future<void>.delayed(_glanceHold);
      }
    } catch (e) {
      _log.warning('invite card failed: $e');
    } finally {
      if (wokeFromStandby) {
        if (stillWanted()) {
          await standby.reenterStandbyAfterGlance();
        } else {
          // The player opened the invite while Halo was up for the glance:
          // the encounter owns the glass now, it must not go dark under it.
          await standby.exitStandbyForUserInteraction();
        }
      }
      _inFlight = false;
    }
  }
}
