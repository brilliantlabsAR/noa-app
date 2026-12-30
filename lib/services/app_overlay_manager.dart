import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_overlay_manager.g.dart';

/// Which interactive overlay owns the session. Priority matches what
/// UniversalInteractionOverlay draws: encounter → genesis → wizard →
/// evolution → NPC talk → program.
enum ActiveOverlayKind {
  none,
  genesis,
  encounter,
  wizard,
  evolution,
  npcTalk,
  program,
}

/// Single source of truth for the active overlay kind.
///
/// Shared by [appOverlayManagerProvider] and [voiceOverlaySessionOwnerProvider]
/// so overlay gating and voice ownership do not duplicate the same three watches.
final _overlayLog = Logger('AppOverlayManager');

@Riverpod(keepAlive: true)
ActiveOverlayKind activeOverlayKind(Ref ref) {
  // The overlay draws an open encounter over every other kind; voice and
  // gating must follow what is on screen.
  final encounterStatus = ref.watch(
    encounterControllerProvider.select((state) => state.status),
  );
  if (encounterStatus != EncounterStatus.idle) {
    return ActiveOverlayKind.encounter;
  }

  final genesisActive = ref.watch(
    chatOverlayNotifierProvider.select(
      (overlay) => overlay.showingQuestionnaire,
    ),
  );
  if (genesisActive) {
    return ActiveOverlayKind.genesis;
  }

  final wizardActive = ref.watch(
    challengeWizardProvider.select((state) => state.isActive),
  );
  if (wizardActive) {
    return ActiveOverlayKind.wizard;
  }

  final evolutionActive = ref.watch(
    evolutionNotifierProvider.select((state) => state.isConversationActive),
  );
  // The name prompt is the same avatar Q&A on screen, so it counts as
  // [ActiveOverlayKind.evolution] for voice and gating.
  final namePromptActive = ref.watch(
    namePromptNotifierProvider.select((state) => state.isConversationActive),
  );
  if (evolutionActive || namePromptActive) {
    return ActiveOverlayKind.evolution;
  }

  final npcTalkActive = ref.watch(
    npcTalkProvider.select((state) => state.isActive),
  );
  if (npcTalkActive) {
    return ActiveOverlayKind.npcTalk;
  }

  final programActive = ref.watch(
    simpleExecutionStateNotifierProvider.select((state) => state.isRunning),
  );
  if (programActive) {
    return ActiveOverlayKind.program;
  }

  return ActiveOverlayKind.none;
}

/// Single source of truth for whether ANY interactive overlay is active.
///
/// VAS and LiveKit should watch only this provider — adding a new overlay type
/// only requires updating [activeOverlayKindProvider], not every consumer.
///
/// `true`  → at least one overlay (encounter / genesis / mini-app) is active.
/// `false` → all overlays are idle; normal voice pipeline can resume.
@Riverpod(keepAlive: true)
bool appOverlayManager(Ref ref) {
  final kind = ref.watch(activeOverlayKindProvider);
  // The challenge wizard is a card, not a voice owner: a Noa conversation
  // and the chat keep working while it is up.
  final result =
      kind != ActiveOverlayKind.none && kind != ActiveOverlayKind.wizard;
  _overlayLog.info('[AOM] eval → $result (kind=$kind)');
  return result;
}

/// Whether the active overlay is mid-action and must not be closed under
/// the user. Watches only the active kind's fields. `false` when nothing is
/// open or the open overlay is just sitting there (a card).
@Riverpod(keepAlive: true)
bool activeOverlayBusy(Ref ref) {
  final kind = ref.watch(activeOverlayKindProvider);
  switch (kind) {
    case ActiveOverlayKind.none:
      return false;
    case ActiveOverlayKind.encounter:
      // A fight or intro is never pulled away by a signal.
      return true;
    case ActiveOverlayKind.genesis:
      final pendingCheck = ref.watch(
        chatOverlayNotifierProvider.select((o) => o.pendingGenesisCheck),
      );
      final formFill = ref.watch(
        chatOverlayNotifierProvider.select((o) => o.genesisVasFormFillActive),
      );
      final hatchReveal = ref.watch(
        chatOverlayNotifierProvider.select((o) => o.genesisHatchRevealPending),
      );
      final meetPrompt = ref.watch(
        chatOverlayNotifierProvider.select(
          (o) => o.genesisHatchMeetPrompt?.isNotEmpty ?? false,
        ),
      );
      final hatching = ref.watch(hatchingStateProvider);
      return pendingCheck ||
          formFill ||
          hatchReveal ||
          meetPrompt ||
          hatching.locksHeroLayout;
    case ActiveOverlayKind.wizard:
      return ref.watch(
        challengeWizardProvider.select(
          (s) => s.step == ChallengeWizardStep.sending,
        ),
      );
    case ActiveOverlayKind.evolution:
      final phase = ref.watch(evolutionNotifierProvider.select((s) => s.phase));
      final pendingCheck = ref.watch(
        evolutionNotifierProvider.select((s) => s.pendingCheck),
      );
      return pendingCheck ||
          phase == EvolutionPhase.loading ||
          phase == EvolutionPhase.answering ||
          phase == EvolutionPhase.submitting;
    case ActiveOverlayKind.npcTalk:
      // Something said, nothing pending: closing is always fine.
      return false;
    case ActiveOverlayKind.program:
      // Running mini-app owns Halo + voice until it finishes.
      return true;
  }
}
