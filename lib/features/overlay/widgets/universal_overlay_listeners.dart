import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/avatar/providers/conversing_avatar_halo_cache.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_halo_display.dart';
import 'package:noa/features/overlay/providers/npc_talk_halo_display.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/features/overlay/widgets/universal_overlay_listener_host.dart';
import 'package:noa/providers/voice_overlay_session_owner.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';
import 'package:noa/services/voice/voice_session_owner.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Registers Riverpod listeners for the universal overlay (voice, STT, errors).
class UniversalOverlayListeners extends ConsumerWidget {
  const UniversalOverlayListeners({
    super.key,
    required this.host,
    required this.child,
  });

  final UniversalOverlayListenerHost host;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<EncounterState>(encounterControllerProvider, (prev, next) {
      if (prev?.status != EncounterStatus.idle &&
          next.status == EncounterStatus.idle) {
        ref.read(overlayPromptInputProvider.notifier).reset();
        // An unsent accept / move draft must not greet the next encounter.
        host.moveInputController.clear();
      }

      if (next.isPendingLoad && prev?.isPendingLoad != true) {
        ref.read(overlayPromptInputProvider.notifier).reset();
      }

      final error = next.moveSubmitError;
      if (error == null || error == prev?.moveSubmitError) {
        return;
      }

      final textToRestore = next.moveInputToRestore;
      if (textToRestore != null && textToRestore.isNotEmpty) {
        host.moveInputController.text = textToRestore;
        host.moveInputController.selection = TextSelection.fromPosition(
          TextPosition(offset: host.moveInputController.text.length),
        );
      }

      LocalNotification.showError(error);

      ref.read(encounterControllerProvider.notifier).clearMoveSubmitError();
    });

    ref.listen<VoiceSessionOwner>(voiceOverlaySessionOwnerProvider, (_, next) {
      ref
          .read(voiceInteractionCoordinatorProvider.notifier)
          .syncToDesiredOwner(next);
    });

    ref.listen<bool>(challengeWizardHaloDisplayProvider, (_, _) {});
    ref.listen<bool>(npcTalkHaloDisplayProvider, (_, _) {});
    // Keeps Lua's avatar slot filled for the wake-word card.
    ref.listen<String?>(conversingAvatarHaloCacheProvider, (_, _) {});

    ref.listen<bool>(
      chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
      (wasShowing, isShowing) {
        if (wasShowing == true && isShowing == false) {
          ref.read(overlayPromptInputProvider.notifier).reset();
        }
      },
    );

    ref.listen<bool>(
      chatOverlayNotifierProvider.select((s) => s.pendingGenesisCheck),
      (wasPending, isPending) {
        if (isPending && wasPending != true) {
          ref.read(overlayPromptInputProvider.notifier).cancel();
        }
      },
    );

    // Evolution Q&A: same lifecycle edges as the Genesis questionnaire.
    ref.listen<bool>(
      evolutionNotifierProvider.select((s) => s.isConversationActive),
      (wasActive, isActive) {
        if (wasActive == true && !isActive) {
          ref.read(overlayPromptInputProvider.notifier).reset();
        }
      },
    );
    ref.listen<bool>(evolutionNotifierProvider.select((s) => s.pendingCheck), (
      wasPending,
      isPending,
    ) {
      if (isPending && wasPending != true) {
        ref.read(overlayPromptInputProvider.notifier).cancel();
      }
    });

    // Name prompt: the same edges as the evolution Q&A.
    ref.listen<bool>(
      namePromptNotifierProvider.select((s) => s.isConversationActive),
      (wasActive, isActive) {
        if (wasActive == true && !isActive) {
          ref.read(overlayPromptInputProvider.notifier).reset();
        }
      },
    );
    ref.listen<bool>(namePromptNotifierProvider.select((s) => s.pendingCheck), (
      wasPending,
      isPending,
    ) {
      if (isPending && wasPending != true) {
        ref.read(overlayPromptInputProvider.notifier).cancel();
      }
    });

    ref.listen<EncounterState>(encounterControllerProvider, (prev, next) {
      final wasPickingMove =
          prev?.combatStep == EncounterCombatStep.pickingMove;
      final nowPickingMove = next.combatStep == EncounterCombatStep.pickingMove;
      if (!wasPickingMove && nowPickingMove) {
        final rn = next.currentRoundIndex >= 0 ? next.currentRoundIndex + 1 : 0;
        if (host.combatNpcReadyRound == rn) {
          host.armEncounterMovePrompt(rn);
        }
      }
      if (wasPickingMove && !nowPickingMove) {
        ref.read(overlayPromptInputProvider.notifier).reset();
        host.resetCombatNpcReadyRound();
      }
    });

    return child;
  }
}
