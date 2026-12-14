import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/models/game/encounter_models.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';

final _log = Logger('ChallengeWizardHaloDisplay');

/// Halo while the PvP challenge card is open: the challenged player's
/// portrait under `Challenge <name> to a trivia battle`, from the moment the
/// wizard opens until it closes (sent, cancelled, or an encounter started).
///
/// Portrait: `happy_bust` pose when the poses API answers within
/// [_poseWait], else the base avatar the wizard shows, else text only.
/// State is `true` while the card is up.
class ChallengeWizardHaloDisplay extends Notifier<bool> {
  static const Duration _poseWait = Duration(milliseconds: 1500);

  int _generation = 0;

  @override
  bool build() {
    ref.listen<bool>(challengeWizardProvider.select((s) => s.isActive), (
      previous,
      active,
    ) {
      if (active) {
        unawaited(_show());
      } else if (previous == true) {
        _clear();
      }
    });
    return false;
  }

  bool get _encounterOwnsGlasses =>
      ref.read(encounterControllerProvider).status != EncounterStatus.idle;

  Future<void> _show() async {
    final opponent = ref.read(challengeWizardProvider).opponent;
    if (opponent == null || _encounterOwnsGlasses) {
      return;
    }
    final gen = ++_generation;
    final text = InteractionConstants.wizardQuizConfirm.replaceFirst(
      '%1',
      opponent.name,
    );
    final bytes = await _portraitBytes(opponent);
    if (gen != _generation ||
        !ref.read(challengeWizardProvider).isActive ||
        _encounterOwnsGlasses) {
      return;
    }
    final display = ref.read(displayControllerProvider.notifier);
    try {
      if (bytes != null && bytes.isNotEmpty) {
        await display.sendRasterizedEncounter(bytes, text);
      } else {
        await display.sendPersistentText(text);
      }
      state = true;
    } catch (e) {
      _log.fine('[ChallengeHalo] card failed: $e');
    }
  }

  Future<Uint8List?> _portraitBytes(ChallengeOpponentData opponent) async {
    final happy = await _happyBustUrl(opponent.userId);
    if (happy != null) {
      final bytes = await loadPvcNpcAvatarBytes(happy);
      if (bytes != null && bytes.isNotEmpty) {
        return bytes;
      }
      _log.fine('[ChallengeHalo] happy_bust unavailable — base avatar');
    }
    final base = opponent.avatarUrl?.trim() ?? '';
    if (base.isEmpty) {
      return null;
    }
    return loadPvcNpcAvatarBytes(base);
  }

  Future<String?> _happyBustUrl(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) {
      return null;
    }
    try {
      final poses = await ref
          .read(gameRepositoryProvider)
          .fetchEntityAvatarPoses(entityId: id)
          .timeout(_poseWait);
      return poses?.avatars[EncounterOpponent.poseHappyBust]?.resolvedMedium;
    } on TimeoutException {
      return null;
    } catch (e) {
      _log.fine('[ChallengeHalo] poses fetch failed: $e');
      return null;
    }
  }

  void _clear() {
    _generation++;
    if (!state) {
      return;
    }
    state = false;
    if (_encounterOwnsGlasses) {
      // The encounter that closed the wizard restores the glasses itself.
      return;
    }
    unawaited(
      ref
          .read(displayControllerProvider.notifier)
          .clearEncounterDisplay()
          .catchError((Object e) {
            _log.fine('[ChallengeHalo] clear failed: $e');
          }),
    );
  }
}

final challengeWizardHaloDisplayProvider =
    NotifierProvider<ChallengeWizardHaloDisplay, bool>(
      ChallengeWizardHaloDisplay.new,
    );
