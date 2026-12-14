import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';

final _log = Logger('NpcTalkHaloDisplay');

/// What the glasses show for a talk: its id, the speaker's picture (link or
/// bundled sprite) and name. A change in any of them sends the card again
/// (a shadow's reveal swaps the sprite for its picture).
typedef _HaloCard = ({String? talkId, String portrait, String name});

/// Halo while an NPC talks (shadow, advice, connection, chapter): the
/// speaker's portrait under its name, from the moment the talk opens until
/// it closes — the same card an encounter shows for its NPC.
///
/// Portrait: the speaker's picture, else text only. Never while an
/// encounter owns the glasses. State is `true` while the card is up.
class NpcTalkHaloDisplay extends Notifier<bool> {
  int _generation = 0;

  @override
  bool build() {
    ref.listen<_HaloCard?>(npcTalkProvider.select(_cardFor), (previous, card) {
      if (card != null) {
        if (card != previous) {
          unawaited(_show(card));
        }
      } else if (previous != null) {
        _clear();
      }
    });
    return false;
  }

  static _HaloCard? _cardFor(NpcTalkState s) {
    final talk = s.talk;
    if (talk == null || !talk.mirrorOnHalo) {
      return null;
    }
    final speaker = talk.speaker;
    final url = speaker.imageUrl?.trim() ?? '';
    final asset = speaker.assetPath?.trim() ?? '';
    return (
      talkId: talk.id,
      portrait: url.isNotEmpty ? url : asset,
      name: speaker.name.trim(),
    );
  }

  bool get _encounterOwnsGlasses =>
      ref.read(encounterControllerProvider).status != EncounterStatus.idle;

  Future<void> _show(_HaloCard card) async {
    if (_encounterOwnsGlasses) {
      return;
    }
    final gen = ++_generation;
    final bytes = card.portrait.isEmpty
        ? null
        : await loadPvcNpcAvatarBytes(card.portrait);
    if (!ref.mounted ||
        gen != _generation ||
        _cardFor(ref.read(npcTalkProvider)) != card ||
        _encounterOwnsGlasses) {
      return;
    }
    final display = ref.read(displayControllerProvider.notifier);
    try {
      if (bytes != null && bytes.isNotEmpty) {
        await display.sendRasterizedEncounter(bytes, card.name);
      } else {
        await display.sendPersistentText(card.name);
      }
      state = true;
    } catch (e) {
      _log.fine('[NpcTalkHalo] card failed: $e');
    }
  }

  void _clear() {
    _generation++;
    if (!state) {
      return;
    }
    state = false;
    if (_encounterOwnsGlasses) {
      // An encounter that took over restores the glasses itself.
      return;
    }
    unawaited(
      ref
          .read(displayControllerProvider.notifier)
          .clearEncounterDisplay()
          .catchError((Object e) {
            _log.fine('[NpcTalkHalo] clear failed: $e');
          }),
    );
  }
}

final npcTalkHaloDisplayProvider = NotifierProvider<NpcTalkHaloDisplay, bool>(
  NpcTalkHaloDisplay.new,
);
