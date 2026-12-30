import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/core/utils/emoji_text_span.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/widgets/noa_chat_input_bar.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/features/overlay/support/genesis_overlay_sequence.dart';
import 'package:noa/features/overlay/support/overlay_session_teardown.dart';
import 'package:noa/features/overlay/theme/overlay_theme.dart';
import 'package:noa/features/overlay/widgets/shared/encounter_answer_options.dart';
import 'package:noa/features/overlay/widgets/shared/encounter_opponent_avatar.dart';
import 'package:noa/features/overlay/widgets/shared/encounter_outcome_widget.dart';
import 'package:noa/features/overlay/widgets/shared/line_fade_in_text.dart';
import 'package:noa/features/overlay/widgets/shared/overlay_name_tag.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_bubble.dart';
import 'package:noa/features/overlay/widgets/universal_overlay_listener_host.dart';
import 'package:noa/features/overlay/widgets/universal_overlay_listeners.dart';
import 'package:noa/models/game/pvp_answer_clock.dart';
import 'package:noa/providers/voice_overlay_session_owner.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';
import 'package:noa/widgets/candy/candy.dart';
import 'package:noa/widgets/encounter_cinematic_text.dart';
import 'package:noa/widgets/global/header_system.dart';
import 'package:noa/widgets/noa_avatar.dart';
import 'package:noa/widgets/pvp_answer_clock_view.dart';
import 'package:noa/widgets/thinking_dots.dart';

part 'universal_overlay_challenge_wizard_section.dart';
part 'universal_overlay_combat_hud_section.dart';
part 'universal_overlay_encounter_intro_section.dart';
part 'universal_overlay_evolution_section.dart';
part 'universal_overlay_genesis_section.dart';
part 'universal_overlay_name_prompt_section.dart';
part 'universal_overlay_npc_talk_contact.dart';
part 'universal_overlay_npc_talk_parts.dart';
part 'universal_overlay_npc_talk_replies.dart';
part 'universal_overlay_npc_talk_section.dart';
part 'universal_overlay_npc_talk_thread.dart';

/// Master overlay that drives all three flows — Genesis, PvE, and PvP — from
/// one widget tree.
///
/// **What this replaces:**
///   - `EncounterChatOverlay`       (intro phases: challenge → VS → reveal)
///   - `EncounterCombatHudOverlay`  (combat: NPC bubble, player bubble, input)
///   - `EncounterOutcomeOverlay`    (victory / defeat story)
///   - Genesis phases inside `global_chat_overlay.dart` / `genesis_chat_view.dart`
///
/// **Controllers stay separate** — this overlay just reads from both:
///   - `ChatOverlayNotifier` → Genesis state
///   - `EncounterController` → PvE / PvP state
///
/// **Layout rule:** Mounted at root level (above all route content) inside
/// `NavigationShell._buildRootOverlays()`. It is a no-op when neither
/// Genesis nor Encounter is active.
class UniversalInteractionOverlay extends ConsumerStatefulWidget {
  const UniversalInteractionOverlay({super.key});

  @override
  ConsumerState<UniversalInteractionOverlay> createState() =>
      _UniversalInteractionOverlayState();
}

class _UniversalInteractionOverlayState
    extends ConsumerState<UniversalInteractionOverlay>
    with TickerProviderStateMixin
    implements UniversalOverlayListenerHost {
  // ── Genesis bubble animation ──────────────────────────────────────────────
  int _lastProcessedQuestionIndex = -1;

  /// [NpcTalkState.tick] whose message finished typing (points + footer show).
  int _npcTalkTypedTick = -1;
  // Line fade vs typewriter, decided once per talk ([NpcTalkState.tick]):
  // muting later must not replay a line the voice already typed out.
  int _npcTalkFadeTick = -1;
  bool _npcTalkFade = false;
  String? _lastProcessedNameFarewell;
  bool _namePromptPlayed = false;
  bool _hatchRevealSequenceStarted = false;
  bool _hatchMeetSequencePlayed = false;
  bool _hatchMeetSequenceStarted = false;
  String? _lastHatchMeetPrompt;
  late final GenesisOverlaySequence _genesis;

  // ── Encounter intro animation controllers ─────────────────────────────────
  late AnimationController _bubbleCtrl; // challengePrompt slide-in
  late AnimationController _nameCtrl; // playerNameReveal
  late AnimationController _vsCtrl; // vsAnimation logo punch
  late AnimationController _oppCtrl; // opponentReveal slide-down

  late Animation<double> _bubbleFade;
  late Animation<Offset> _bubbleSlide;
  late Animation<double> _nameFade;
  late Animation<double> _nameScale;
  late Animation<double> _vsFade;
  late Animation<double> _vsScale;
  late Animation<double> _oppFade;
  late Animation<Offset> _oppSlide;

  EncounterChatPhase? _lastChatPhase;
  bool _showAcceptPrompt = false;

  // ── Round taunt fade-out ──────────────────────────────────────────────────
  // Tracks whether the blue taunt bubble should be visible. Set to false just
  // before calling advanceAfterTaunt() so it fades out first.
  bool _tauntVisible = true;

  // ── NPC opener typing gate ────────────────────────────────────────────────
  // Tracks which round the NPC opener finished typing. The send button is
  // disabled (shows loader) until typing is complete for the current round.
  int _combatNpcReadyRound = -1;
  int _lastTrackedRound = -99; // sentinel — never matches a real round
  int _lastTrackedPickMoveVoiceEpoch = -1;

  // ── Move text input ──────────────────────────────────────────────────────────
  // Shared input controller for the encounter move field (uses NoaChatInputBar
  // — the exact same widget as Genesis so the UX stays consistent).
  final TextEditingController _moveInputController = TextEditingController();

  /// The reply typed to an NPC talk (a connection's one message).
  final TextEditingController _npcTalkReplyController = TextEditingController();

  // ── Challenge wizard scroll ──────────────────────────────────────────────
  // Scrolls to the bottom when the step changes (card → dots → sent).
  final ScrollController _wizardScrollController = ScrollController();
  ChallengeWizardStep? _lastWizardStepForScroll;

  @override
  void initState() {
    super.initState();

    _bubbleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _bubbleFade = CurvedAnimation(parent: _bubbleCtrl, curve: Curves.easeOut);
    _bubbleSlide = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _bubbleCtrl, curve: Curves.easeOut));

    _nameCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _nameFade = CurvedAnimation(parent: _nameCtrl, curve: Curves.easeOut);
    _nameScale = Tween<double>(
      begin: 0.6,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _nameCtrl, curve: Curves.elasticOut));

    _vsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _vsFade = CurvedAnimation(
      parent: _vsCtrl,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    );
    _vsScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.3,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.3,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_vsCtrl);

    _oppCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _oppFade = CurvedAnimation(parent: _oppCtrl, curve: Curves.easeOut);
    _oppSlide = Tween<Offset>(
      begin: const Offset(0, -0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _oppCtrl, curve: Curves.easeOut));

    // `ref.listen` only runs on changes; align coordinator once if already active.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(voiceInteractionCoordinatorProvider.notifier)
          .syncToDesiredOwner(ref.read(voiceOverlaySessionOwnerProvider));
    });

    // Feel the verdict when an answer (NPC or PvP quiz) turns green / red.
    ref.listenManual(
      encounterControllerProvider.select((e) => e.answerFeedback),
      (previous, next) {
        if (next == null || !next.revealed || previous?.revealed == true) {
          return;
        }
        if (next.selectedIndex == next.correctIndex) {
          AppHaptics.success();
        } else {
          AppHaptics.miss();
        }
      },
    );

    _genesis = GenesisOverlaySequence(
      ref: () => ref,
      isMounted: () => mounted,
      rebuild: setState,
    );

    ref.listenManual<ChatOverlayData>(chatOverlayNotifierProvider, (
      previous,
      next,
    ) {
      if (previous?.showingQuestionnaire == true &&
          !next.showingQuestionnaire) {
        _resetGenesisState();
        return;
      }
      if (previous?.showingQuestionnaire != true && next.showingQuestionnaire) {
        _resetGenesisSequenceTracking();
      }
    });
  }

  @override
  void deactivate() {
    if (mounted) {
      teardownUniversalOverlaySession(ref.container);
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _genesis.dispose();
    _moveInputController.dispose();
    _npcTalkReplyController.dispose();
    _wizardScrollController.dispose();
    _bubbleCtrl.dispose();
    _nameCtrl.dispose();
    _vsCtrl.dispose();
    _oppCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Genesis sequence helpers
  // ─────────────────────────────────────────────────────────────────────────

  void _resetGenesisSequenceTracking() {
    _lastProcessedQuestionIndex = -1;
    _lastProcessedNameFarewell = null;
    _namePromptPlayed = false;
    _hatchRevealSequenceStarted = false;
    _hatchMeetSequencePlayed = false;
    _hatchMeetSequenceStarted = false;
    _lastHatchMeetPrompt = null;
  }

  void _resetGenesisState() {
    _resetGenesisSequenceTracking();
    _genesis.reset();
  }

  void _scheduleGenesisBubbleSequence(ChatOverlayData genesis) {
    final currentIndex = genesis.v3CurrentStep;
    final scenario = genesis.v3Scenario;
    final systemResponse = genesis.v3SystemResponse;
    // Asking step N → stage_(N-1); reveal/hatch/name → stage_4.
    final embryoStage = GenesisV3Steps.embryoStageWhileAsking(currentIndex);

    final notifier = ref.read(chatOverlayNotifierProvider.notifier);
    final isLastStoryForgeWindDown =
        notifier.isGenesisLastStoryForgeWindDownActive &&
        genesis.v3State == GenesisV3State.readyToHatch &&
        genesis.v3CurrentStep == GenesisV3Steps.lastStoryStep &&
        genesis.v3Scenario == null &&
        genesis.genesisHatchMeetPrompt == null;

    final isHatchMeetPhase =
        genesis.genesisHatchMeetPrompt != null &&
        !genesis.genesisHatchRevealPending &&
        genesis.v3State == GenesisV3State.hatched &&
        genesis.v3CurrentStep == GenesisV3Steps.lastStoryStep;

    final hatchMeetPrompt = genesis.genesisHatchMeetPrompt;
    if (isHatchMeetPhase &&
        hatchMeetPrompt != null &&
        hatchMeetPrompt != _lastHatchMeetPrompt) {
      _lastHatchMeetPrompt = hatchMeetPrompt;
      _hatchMeetSequencePlayed = false;
      _hatchMeetSequenceStarted = false;
      _genesis.reset();
    }

    // Meet already played this session but provider reopened last story — advance.
    if (isHatchMeetPhase && _hatchMeetSequencePlayed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref
            .read(chatOverlayNotifierProvider.notifier)
            .onGenesisHatchMeetBubbleComplete();
      });
      return;
    }

    final hatchSystemResponse = systemResponse?.trim();
    final hasHatchMeetNarrative =
        hatchSystemResponse != null && hatchSystemResponse.isNotEmpty;
    final shouldRunLastStoryForgeWindDown =
        isLastStoryForgeWindDown &&
        hasHatchMeetNarrative &&
        !_hatchMeetSequencePlayed &&
        !_hatchMeetSequenceStarted;
    final shouldRunHatchMeet =
        isHatchMeetPhase &&
        hasHatchMeetNarrative &&
        !_hatchMeetSequencePlayed &&
        !_hatchMeetSequenceStarted;
    final shouldRunStep =
        !isHatchMeetPhase &&
        !isLastStoryForgeWindDown &&
        scenario != null &&
        currentIndex != _lastProcessedQuestionIndex &&
        currentIndex >= 0 &&
        !(currentIndex >= GenesisV3Steps.nameStep &&
            _namePromptPlayed &&
            genesis.pendingGenesisCheck);

    final farewellText = systemResponse?.trim();
    final isNameFarewell =
        currentIndex >= GenesisV3Steps.nameStep &&
        !isHatchMeetPhase &&
        !isLastStoryForgeWindDown &&
        (scenario == null || scenario.trim().isEmpty) &&
        farewellText != null &&
        farewellText.isNotEmpty;
    final shouldRunNameFarewell =
        isNameFarewell && farewellText != _lastProcessedNameFarewell;

    if ((shouldRunLastStoryForgeWindDown ||
            shouldRunHatchMeet ||
            shouldRunStep ||
            shouldRunNameFarewell) &&
        currentIndex >= 0) {
      if (shouldRunNameFarewell) {
        _lastProcessedNameFarewell = farewellText;
      } else if (shouldRunHatchMeet || shouldRunLastStoryForgeWindDown) {
        _hatchMeetSequenceStarted = true;
      } else {
        _lastProcessedQuestionIndex = currentIndex;
        if (currentIndex >= GenesisV3Steps.nameStep && shouldRunStep) {
          _namePromptPlayed = true;
        }
      }
      _genesis.pendingSequence = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _genesis.runSequence(
            scenario: scenario ?? '',
            systemResponse: systemResponse,
            embryoStage:
                shouldRunNameFarewell ||
                    isHatchMeetPhase ||
                    isLastStoryForgeWindDown
                ? GenesisV3Steps.embryoStageForPostStory()
                : embryoStage,
            isHatchMeetOnly: isHatchMeetPhase || isLastStoryForgeWindDown,
            isNameFarewellOnly: shouldRunNameFarewell,
            onHatchMeetComplete: isHatchMeetPhase
                ? () {
                    if (!mounted) {
                      return;
                    }
                    _hatchMeetSequencePlayed = true;
                    _hatchMeetSequenceStarted = false;
                    ref
                        .read(chatOverlayNotifierProvider.notifier)
                        .onGenesisHatchMeetBubbleComplete();
                  }
                : isLastStoryForgeWindDown
                ? () {
                    if (!mounted) {
                      return;
                    }
                    _hatchMeetSequencePlayed = true;
                    _hatchMeetSequenceStarted = false;
                    ref
                        .read(chatOverlayNotifierProvider.notifier)
                        .onGenesisLastStoryForgeWindDownComplete();
                  }
                : null,
            onNameFarewellComplete: shouldRunNameFarewell
                ? () {
                    if (!mounted) {
                      return;
                    }
                    ref
                        .read(chatOverlayNotifierProvider.notifier)
                        .onGenesisNameFarewellComplete();
                  }
                : null,
          );
        }
      });
      return;
    }

    if (genesis.genesisHatchRevealPending &&
        genesis.v3Scenario == null &&
        !_hatchRevealSequenceStarted) {
      _hatchRevealSequenceStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _genesis.runHatchRevealSequence(
          glassesOnly: false,
          onRevealComplete: () async {
            if (!mounted) {
              return;
            }
            await ref
                .read(chatOverlayNotifierProvider.notifier)
                .applyGenesisHatchNamePrompt();
            if (!mounted) {
              return;
            }
            _hatchRevealSequenceStarted = false;
            _lastProcessedQuestionIndex = GenesisV3Steps.nameStep - 1;
          },
        );
      });
    }
  }

  /// Fades out the blue taunt bubble, then calls [advanceAfterTaunt] on the
  /// controller so the narrative step begins cleanly.
  void _dismissTaunt(EncounterController controller) {
    setState(() => _tauntVisible = false);
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) {
        setState(() => _tauntVisible = true); // reset for next round
        controller.advanceAfterTaunt();
      }
    });
  }

  void _armEvolutionPromptInput(int questionIndex, int tick) {
    ref
        .read(overlayPromptInputProvider.notifier)
        .onCinematicTypingComplete(
          kind: OverlayPromptInputKind.evolution,
          promptToken: 'evo_${questionIndex}_$tick',
          isStillValid: () {
            if (!mounted) {
              return false;
            }
            final evo = ref.read(evolutionNotifierProvider);
            return evo.isConversationActive &&
                evo.phase == EvolutionPhase.answering &&
                !evo.pendingCheck &&
                evo.currentIndex == questionIndex &&
                evo.questionTick == tick;
          },
        );
  }

  void _armGenesisPromptInput(int step, int generation) {
    ref
        .read(overlayPromptInputProvider.notifier)
        .onCinematicTypingComplete(
          kind: OverlayPromptInputKind.genesis,
          promptToken: '$step',
          isStillValid: () =>
              mounted &&
              _genesis.isGenerationActive(generation) &&
              ref.read(chatOverlayNotifierProvider).showingQuestionnaire,
        );
  }

  String _encounterMoveManualHint() {
    final cue = ref.read(encounterControllerProvider).currentMovePrompt?.trim();
    return cue == null || cue.isEmpty
        ? InteractionConstants.encounterMoveDefaultHint
        : cue;
  }

  /// The NPC's move prompt finished typing for [roundNumber].
  void _markCombatNpcReady(int roundNumber) {
    setState(() => _combatNpcReadyRound = roundNumber);
  }

  void _armEncounterMovePrompt(int roundNumber) {
    if (ref.read(encounterControllerProvider).answersByOptions) {
      return;
    }
    final manualHint = _encounterMoveManualHint();
    ref
        .read(overlayPromptInputProvider.notifier)
        .onCinematicTypingComplete(
          kind: OverlayPromptInputKind.encounterMove,
          promptToken: '$roundNumber',
          manualHint: manualHint,
          isStillValid: () {
            if (!mounted) {
              return false;
            }
            final enc = ref.read(encounterControllerProvider);
            if (enc.status == EncounterStatus.idle) {
              return false;
            }
            if (enc.combatStep != EncounterCombatStep.pickingMove) {
              return false;
            }
            if (enc.chatPhase == EncounterChatPhase.challengePrompt) {
              return false;
            }
            final rn = enc.currentRoundIndex >= 0
                ? enc.currentRoundIndex + 1
                : 0;
            return rn == roundNumber;
          },
        );
  }

  void _armEncounterAcceptPromptInput() {
    ref
        .read(overlayPromptInputProvider.notifier)
        .onCinematicTypingComplete(
          kind: OverlayPromptInputKind.encounterAccept,
          promptToken: 'accept',
          manualHint: InteractionConstants.challengeAcceptManualInputHint,
          isStillValid: () {
            if (!mounted) {
              return false;
            }
            final enc = ref.read(encounterControllerProvider);
            return enc.status == EncounterStatus.introPrompt &&
                enc.chatPhase == EncounterChatPhase.challengePrompt &&
                !enc.isPendingLoad;
          },
        );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Challenge wizard helpers
  // ─────────────────────────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────
  // Encounter intro animation helpers
  // ─────────────────────────────────────────────────────────────────────────

  void _onEncounterChatPhaseChanged(EncounterChatPhase? phase) {
    if (phase == _lastChatPhase) {
      return;
    }
    _lastChatPhase = phase;
    _showAcceptPrompt = false;

    switch (phase) {
      case EncounterChatPhase.challengePrompt:
        _bubbleCtrl.forward(from: 0);
        break;
      case EncounterChatPhase.playerNameReveal:
        _nameCtrl.forward(from: 0);
        break;
      case EncounterChatPhase.vsAnimation:
        _vsCtrl.forward(from: 0);
        break;
      case EncounterChatPhase.opponentReveal:
        _oppCtrl.forward(from: 0);
        break;
      case EncounterChatPhase.declined:
        if (ref
            .read(encounterControllerProvider.notifier)
            .isAwaitingFcmTimeoutDismiss) {
          _bubbleCtrl.value = 1.0;
        } else {
          _bubbleCtrl.forward(from: 0);
        }
        break;
      case null:
        break;
    }
  }

  /// After FCM-timeout copy finishes: 1s hold, then exit.
  Future<void> _finishFcmTimeoutBubblePresentation() async {
    if (!mounted) {
      return;
    }
    final encounterNotifier = ref.read(encounterControllerProvider.notifier);
    if (!encounterNotifier.isAwaitingFcmTimeoutDismiss) {
      return;
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    if (!mounted) {
      return;
    }

    encounterNotifier.completeFcmTimeoutDismiss();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Outcome helpers
  // ─────────────────────────────────────────────────────────────────────────

  void _onOutcomeTypingComplete() {
    if (!mounted) {
      return;
    }
    // The EncounterOutcomeWidget already holds 2s after NPC line completion
    // before calling this. Exit immediately — no additional delay needed.
    ref.read(encounterControllerProvider.notifier).exitEncounter();
  }

  // ── [UniversalOverlayListenerHost] ───────────────────────────────────────

  @override
  BuildContext get listenerContext => context;

  @override
  TextEditingController get moveInputController => _moveInputController;

  @override
  int get combatNpcReadyRound => _combatNpcReadyRound;

  @override
  void resetCombatNpcReadyRound() {
    _combatNpcReadyRound = -1;
  }

  @override
  bool get showAcceptPrompt => _showAcceptPrompt;

  @override
  void setShowAcceptPrompt(bool value) {
    if (!mounted) {
      return;
    }
    if (value == _showAcceptPrompt) {
      return;
    }
    setState(() => _showAcceptPrompt = value);
  }

  /// The NPC's message finished typing: show its points and footer.
  void _onNpcTalkTyped(int tick) {
    if (!mounted || _npcTalkTypedTick == tick) {
      return;
    }
    // A new talk: no draft from the last one; its own text if it has one.
    _npcTalkReplyController.text =
        ref.read(npcTalkProvider).talk?.reply?.initialText ?? '';
    setState(() => _npcTalkTypedTick = tick);
  }

  @override
  void requestRebuild() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  @override
  void armEncounterMovePrompt(int roundNumber) =>
      _armEncounterMovePrompt(roundNumber);

  // ─────────────────────────────────────────────────────────────────────────
  // Layout helpers
  // ─────────────────────────────────────────────────────────────────────────

  Map<String, double> _computeAvatarSlotBounds(
    BuildContext context,
    double headerBottom,
  ) {
    final media = MediaQuery.of(context);
    final bounds = ref.read(pageBoundsProvider);
    final screenHeight = media.size.height;
    final safeBottom = media.padding.bottom;
    final navTop = bounds.navVisibleTop;
    final double reservedBottom;
    if (navTop != null && navTop.isFinite) {
      reservedBottom =
          (screenHeight - navTop).clamp(0.0, double.infinity) + safeBottom;
    } else {
      reservedBottom = 80.0 + safeBottom;
    }
    const bubbleHeight = 56.0;
    const headerToBubbleGap = 8.0;
    const chatBubbleToAvatarGap = 12.0;
    final top =
        headerBottom + headerToBubbleGap + bubbleHeight + chatBubbleToAvatarGap;
    return {'top': top, 'bottom': reservedBottom};
  }

  /// Player portrait for VS intro (cached avatar bytes, else embryo stage_0).

  // ─────────────────────────────────────────────────────────────────────────
  // build()
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final encounterActive = ref.watch(
      encounterControllerProvider.select(
        (encounter) => encounter.status != EncounterStatus.idle,
      ),
    );
    final genesisActive = ref.watch(
      chatOverlayNotifierProvider.select(
        (genesis) => genesis.showingQuestionnaire,
      ),
    );
    final wizardActive = ref.watch(
      challengeWizardProvider.select((wizard) => wizard.isActive),
    );
    final evolutionActive = ref.watch(
      evolutionNotifierProvider.select((evo) => evo.isConversationActive),
    );
    final namePromptActive = ref.watch(
      namePromptNotifierProvider.select((p) => p.isConversationActive),
    );
    final npcTalkActive = ref.watch(
      npcTalkProvider.select((talk) => talk.isActive),
    );
    final bounds = ref.watch(pageBoundsProvider);

    final headerBottom =
        bounds.headerRect?.bottom ??
        HeaderSystem.calculateTotalHeaderHeight(context);

    if (!encounterActive &&
        !genesisActive &&
        !wizardActive &&
        !evolutionActive &&
        !namePromptActive &&
        !npcTalkActive) {
      return UniversalOverlayListeners(
        host: this,
        child: Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            child: const SizedBox.shrink(key: ValueKey('inactive')),
          ),
        ),
      );
    }

    // Subscribe to fields the active UI actually paints; then read full state.
    // Same visuals — skips rebuilds from unrelated provider churn.
    if (encounterActive) {
      ref.watch(
        encounterControllerProvider.select(
          (e) => (
            e.status,
            e.chatPhase,
            e.isPendingLoad,
            e.showOutcomeOverlay,
            e.npcEndingLine,
            e.data,
            e.lastNarrative,
            e.playerDisplayName,
            e.combatStep,
            e.currentRoundIndex,
            e.lastPlayerMove,
            e.pickMoveVoiceEpoch,
            e.pvcNarrativeForReveal,
            e.pvcNarrativeTaunt,
            // Quiz verdict, clock and non-combat answer state are painted by
            // the combat HUD too; without them the green / red never showed
            // and the stale buttons took a second tap (10-11).
            e.answerFeedback,
            e.pvpQuiz,
            e.pvpClockExpired,
            e.pvpQuizSetupFailed,
            e.pvpDraw,
            e.nonCombatIsCorrect,
            e.nonCombatIsMessage,
            e.nonCombatCorrectOption,
            e.nonCombatOptions,
          ),
        ),
      );
    }
    if (genesisActive) {
      ref.watch(
        chatOverlayNotifierProvider.select(
          (g) => (
            g.showingQuestionnaire,
            g.v3State,
            g.v3CurrentStep,
            g.v3Scenario,
            g.v3SystemResponse,
            g.isNarrativeTyping,
            g.cinematicText,
            g.pendingGenesisCheck,
            g.lastPlayerAnswer,
            g.genesisSubmitError,
            g.genesisHatchRevealPending,
            g.genesisHatchMeetPrompt,
          ),
        ),
      );
    }
    if (wizardActive) {
      ref.watch(
        challengeWizardProvider.select(
          (w) => (w.isActive, w.step, w.opponent, w.errorMessage),
        ),
      );
    }
    if (evolutionActive) {
      ref.watch(
        evolutionNotifierProvider.select(
          (e) => (
            e.phase,
            e.currentIndex,
            e.questionTick,
            e.lastPlayerAnswer,
            e.pendingCheck,
            e.error,
            e.completion,
          ),
        ),
      );
    }
    if (namePromptActive) {
      ref.watch(
        namePromptNotifierProvider.select(
          (p) => (p.questionTick, p.lastPlayerAnswer, p.pendingCheck, p.saved),
        ),
      );
    }
    if (npcTalkActive) {
      ref.watch(npcTalkProvider.select((t) => (t.talk, t.tick)));
    }
    final encounter = ref.read(encounterControllerProvider);
    final genesis = ref.read(chatOverlayNotifierProvider);
    final wizard = ref.read(challengeWizardProvider);
    final evolution = ref.read(evolutionNotifierProvider);

    // ── Nothing active / build active content ──────────────────────────────────

    // Build the active content with a stable key so AnimatedSwitcher can
    // detect transitions and fade smoothly between active and inactive states.
    final Widget activeContent;

    if (!encounterActive &&
        !genesisActive &&
        !wizardActive &&
        !evolutionActive &&
        !namePromptActive &&
        !npcTalkActive) {
      activeContent = const SizedBox.shrink(key: ValueKey('inactive'));
    }
    // ── Genesis flow ──────────────────────────────────────────────────────
    else if (!encounterActive && genesisActive) {
      final genesisSnapshot = genesis;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _scheduleGenesisBubbleSequence(genesisSnapshot);
      });

      activeContent = KeyedSubtree(
        key: const ValueKey('genesis'),
        child: _buildGenesisBubble(context, ref, genesis, headerBottom),
      );
    }
    // ── Challenge wizard flow (PvP challenge creation) ─────────────────────
    else if (!encounterActive && !genesisActive && wizardActive) {
      final wizardStep = wizard.step;
      if (wizardStep != _lastWizardStepForScroll) {
        _lastWizardStepForScroll = wizardStep;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _wizardScrollController.hasClients) {
            _wizardScrollController.animateTo(
              _wizardScrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOut,
            );
          }
        });
      }

      activeContent = KeyedSubtree(
        key: const ValueKey('challenge_wizard'),
        child: _buildChallengeWizard(context, wizard, headerBottom),
      );
    }
    // ── Avatar evolution Q&A (Genesis look; avatar stays centred) ────────
    else if (!encounterActive &&
        !genesisActive &&
        !wizardActive &&
        evolutionActive) {
      activeContent = KeyedSubtree(
        key: const ValueKey('evolution'),
        child: _buildEvolutionConversation(
          context,
          ref,
          evolution,
          headerBottom,
        ),
      );
    }
    // ── The avatar asking a player with no name for one ───────────────────
    else if (!encounterActive &&
        !genesisActive &&
        !wizardActive &&
        namePromptActive) {
      activeContent = KeyedSubtree(
        key: const ValueKey('name_prompt'),
        child: _buildNamePrompt(
          context,
          ref.read(namePromptNotifierProvider),
          headerBottom,
        ),
      );
    }
    // ── An NPC talking (advice summary; next shadow, connections) ─────────
    else if (!encounterActive &&
        !genesisActive &&
        !wizardActive &&
        !evolutionActive &&
        !namePromptActive &&
        npcTalkActive) {
      activeContent = KeyedSubtree(
        key: const ValueKey('npc_talk'),
        child: _buildNpcTalk(context, ref.read(npcTalkProvider), headerBottom),
      );
    }
    // ── Encounter: introPrompt (challengePrompt, nameReveal, VS, opponentReveal) ──
    else if (encounter.status == EncounterStatus.introPrompt &&
        encounter.chatPhase != null) {
      if (encounter.isPendingLoad) {
        activeContent = KeyedSubtree(
          key: const ValueKey('encounter_loading'),
          child: _buildEncounterLoading(headerBottom),
        );
      } else {
        final phase = encounter.chatPhase;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          _onEncounterChatPhaseChanged(phase);
        });
        activeContent = KeyedSubtree(
          key: const ValueKey('encounter_intro'),
          child: _buildEncounterIntro(context, encounter, headerBottom),
        );
      }
    }
    // ── Encounter: combat (pickingMove, waiting, narrativeReveal) ─────────────
    else if (encounter.status == EncounterStatus.combat) {
      activeContent = KeyedSubtree(
        key: const ValueKey('encounter_combat'),
        child: _buildCombatHud(context, encounter, headerBottom),
      );
    }
    // ── Encounter: victory / defeat ───────────────────────────────────────────────────
    else if ((encounter.status == EncounterStatus.victory ||
            encounter.status == EncounterStatus.defeat) &&
        encounter.showOutcomeOverlay) {
      final isVictory = encounter.status == EncounterStatus.victory;
      final controller = ref.read(encounterControllerProvider.notifier);
      final story = controller.getOutcomeStory();
      activeContent = KeyedSubtree(
        key: const ValueKey('encounter_outcome'),
        child: EncounterOutcomeWidget(
          isVictory: isVictory,
          isDraw: encounter.pvpDraw,
          npcEndingLine: encounter.npcEndingLine,
          storyText: story,
          headerBottom: headerBottom,
          onComplete: _onOutcomeTypingComplete,
        ),
      );
    } else {
      activeContent = const SizedBox.shrink(key: ValueKey('inactive'));
    }

    return UniversalOverlayListeners(
      host: this,
      child: Positioned.fill(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: activeContent,
        ),
      ),
    );
  }
}
