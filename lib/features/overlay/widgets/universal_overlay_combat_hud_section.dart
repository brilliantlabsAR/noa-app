part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// Encounter combat HUD UI builders
extension on _UniversalInteractionOverlayState {
  Widget _buildCombatHud(
    BuildContext context,
    EncounterState state,
    double headerBottom,
  ) {
    final media = MediaQuery.of(context);
    final safeBottom = media.padding.bottom;
    final controller = ref.read(encounterControllerProvider.notifier);

    // ── PvP without a quiz: setting up, or broken — never a move input ───
    if (state.isPvp &&
        state.pvpQuiz == null &&
        !state.isPendingLoad &&
        (state.combatStep == EncounterCombatStep.pickingMove ||
            state.combatStep == EncounterCombatStep.waitingForOpponent ||
            state.combatStep == EncounterCombatStep.pvpToBeContinued)) {
      return _pvpQuizSetupHud(context, state, controller, headerBottom);
    }

    // ── PvP: initiator submitted — carryover + wait, then exit overlay ───
    if (state.combatStep == EncounterCombatStep.pvpToBeContinued) {
      final closingText = state.lastNarrative?.trim().isNotEmpty == true
          ? state.lastNarrative!.trim()
          : InteractionConstants.waitingHint;
      final opponentClock = _pvpOpponentClock(state);
      if (opponentClock != null) {
        // The other player is on the clock: one card — their countdown and
        // what it means. No closing line and no auto-close; the result (push
        // or the settle reads at zero) replaces this screen.
        final opponentName = state.data?.opponent.name ?? '';
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: headerBottom + 20,
              left: 16,
              right: 16,
              child: Align(
                alignment: Alignment.topLeft,
                child: _pvpClockBubble(
                  context,
                  clock: opponentClock,
                  label: InteractionConstants.pvpClockAnsweringText(
                    opponentName,
                  ),
                  hint: InteractionConstants.pvpClockOpponentHint(opponentName),
                ),
              ),
            ),
          ],
        );
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: headerBottom + 20,
            left: 16,
            right: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                PixelBubble(
                  noTail: true,
                  child: EncounterCinematicText(
                    key: const ValueKey('pvp_to_be_continued'),
                    text: closingText,
                    holdAfterTyping:
                        InteractionConstants.cinematicHoldAfterTypingBrief,
                    onTypingComplete: controller.advanceAfterPvpToBeContinued,
                    style: OverlayTheme.wizardPrompt(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // ── Challenger waiting for defender's first move ───────────────────────
    if (state.combatStep == EncounterCombatStep.waitingForOpponent) {
      final opponentName = state.data?.opponent.name.trim().isNotEmpty == true
          ? state.data!.opponent.name.trim()
          : InteractionConstants.unknownOpponentName;
      final waitText = InteractionConstants.pvpWaitingDisplayText(opponentName);
      final opponentClock = _pvpOpponentClock(state);
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: headerBottom + 20,
            left: 16,
            right: 16,
            child: Align(
              alignment: Alignment.topLeft,
              // On the clock: the countdown instead of "you'll be notified".
              child: opponentClock != null
                  ? _pvpClockBubble(
                      context,
                      clock: opponentClock,
                      label: InteractionConstants.pvpClockAnsweringText(
                        opponentName,
                      ),
                      hint: InteractionConstants.pvpClockOpponentHint(
                        opponentName,
                      ),
                    )
                  : PixelBubble(
                      noTail: true,
                      child: Text(
                        waitText,
                        style: OverlayTheme.wizardPrompt(context),
                      ),
                    ),
            ),
          ),
        ],
      );
    }

    // ── Normal combat phases ──────────────────────────────────────────────
    final roundNumber = state.currentRoundIndex >= 0
        ? state.currentRoundIndex + 1
        : 0;
    final isPickingMove = state.combatStep == EncounterCombatStep.pickingMove;
    final isNarrativeReveal =
        state.combatStep == EncounterCombatStep.narrativeReveal;
    final isWaiting =
        state.combatStep == EncounterCombatStep.playerWindup ||
        state.combatStep == EncounterCombatStep.opponentAttack;
    final isNarrativeTaunt =
        state.combatStep == EncounterCombatStep.narrativeTaunt;

    // Reset the NPC ready gate whenever a new round or new move-prompt epoch
    // starts so the Send button shows a loader until EncounterCinematicText
    // finishes typing (and TTS completes before the mic opens).
    if (isPickingMove) {
      final voiceEpoch = state.pickMoveVoiceEpoch;
      if (roundNumber != _lastTrackedRound ||
          voiceEpoch != _lastTrackedPickMoveVoiceEpoch) {
        _lastTrackedRound = roundNumber;
        _lastTrackedPickMoveVoiceEpoch = voiceEpoch;
        _combatNpcReadyRound = -1;
      }
    }

    final mainNarrative = state.lastNarrative?.trim() ?? '';
    final revealNarrative = state.pvcNarrativeForReveal?.trim();
    final hasRevealNarrative = revealNarrative?.isNotEmpty ?? false;
    final revealTaunt = state.pvcNarrativeTaunt?.trim();
    final hasRevealTaunt = revealTaunt?.isNotEmpty ?? false;
    final playerMove = state.lastPlayerMove;
    final opponentName = state.data?.opponent.name.trim() ?? '';

    // Options replace the text input for this question (tap to answer).
    final answerOptions = state.answerOptions;
    final answerFeedback = state.answerFeedback;
    // PvP quiz: the tap is highlighted and the server is judging it — the
    // same thinking dots the NPC flow shows, so the input reads as taken.
    final pvpAnswerInFlight =
        state.isPvp && answerFeedback != null && !answerFeedback.revealed;
    // Non-combat: a tapped pick keeps the question and options up; the
    // verdict colours them, then the reply step hides both as before.
    final holdNonCombatAnswers =
        state.isNonCombatPve &&
        answerFeedback != null &&
        isWaiting &&
        answerOptions.isNotEmpty;
    final showAnswerOptions =
        holdNonCombatAnswers ||
        isPickingMove &&
            !state.isPendingLoad &&
            !state.pvpClockExpired &&
            answerOptions.isNotEmpty &&
            _combatNpcReadyRound == roundNumber;
    // The viewer is on the 30 s clock: it covers all their remaining
    // questions, shown over the question until the result lands.
    final viewerClock = _pvpViewerClock(state);
    final showViewerClock = viewerClock != null && isPickingMove;

    // A player NPC's message: one Close button once the text finished typing.
    final showMessageClose =
        isPickingMove &&
        !state.isPendingLoad &&
        state.nonCombatIsMessage &&
        _combatNpcReadyRound == roundNumber;

    // NPC opener/carryover bubble is hidden during both taunt and narrative steps.
    final showNpcBubble = !isNarrativeReveal && !isNarrativeTaunt;
    // Player bubble only shows during the thinking-dots phase (API in flight).
    // Once response arrives and taunt/narrative begins it hides.
    // A tapped pick is already on screen as the highlighted option, so the
    // blue echo bubble is skipped for it.
    final showPlayerBubble =
        isWaiting && !holdNonCombatAnswers && (playerMove?.isNotEmpty ?? false);

    return Stack(
      fit: StackFit.expand,
      children: [
        Stack(
          children: [
            // Chat bubble column — anchored by top, NOT resized when keyboard opens.
            // Only the input bar (below) accounts for viewInsets; bubbles stay put.
            Positioned(
              top: headerBottom + 12,
              left: 16,
              right: 16,
              bottom: (isPickingMove && !state.answersByOptions)
                  ? safeBottom + 80
                  : safeBottom + 16,
              child: ClipRect(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showViewerClock)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _pvpClockBubble(
                          context,
                          clock: viewerClock,
                          label: InteractionConstants.pvpClockYourTurnLabel,
                          hint: state.pvpClockExpired
                              ? InteractionConstants.pvpClockTimesUpHint
                              : null,
                          onExpired: controller.onPvpClockExpired,
                        ),
                      ),
                    // NPC bubble (opener / carryover). Keyed: the clock card
                    // is inserted above it mid-question, and an unkeyed
                    // slot was rebuilt then, restarting the typewriter.
                    if (showNpcBubble)
                      AnimatedSwitcher(
                        key: const ValueKey('npc_bubble_slot'),
                        duration: const Duration(milliseconds: 350),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) =>
                            FadeTransition(opacity: animation, child: child),
                        child: Align(
                          key: ValueKey(
                            'npc_bubble_${roundNumber}_${state.pickMoveVoiceEpoch}',
                          ),
                          alignment: Alignment.topLeft,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // PvP quiz: the opponent is the big portrait
                              // behind the question — no name tag over it.
                              if (opponentName.isNotEmpty && !state.isPvp)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 4,
                                    bottom: 6,
                                  ),
                                  child: OverlayNameTag(opponentName),
                                ),
                              PixelBubble(
                                noTail: true,
                                child: isPickingMove
                                    ? EncounterCinematicText(
                                        key: ValueKey(
                                          'move_prompt_${roundNumber}_${state.pickMoveVoiceEpoch}',
                                        ),
                                        text: mainNarrative,
                                        onTypingComplete: () {
                                          final awaitingFcmTimeout = ref
                                              .read(
                                                encounterControllerProvider
                                                    .notifier,
                                              )
                                              .isAwaitingFcmTimeoutDismiss;
                                          if (awaitingFcmTimeout) {
                                            unawaited(
                                              _finishFcmTimeoutBubblePresentation(),
                                            );
                                            return;
                                          }
                                          _markCombatNpcReady(roundNumber);
                                          _armEncounterMovePrompt(roundNumber);
                                        },
                                        style: OverlayTheme.wizardPrompt(
                                          context,
                                        ),
                                      )
                                    : Text(
                                        mainNarrative,
                                        style: OverlayTheme.wizardPrompt(
                                          context,
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Non-combat answers: appear once the question finished
                    // typing; Flexible + scroll keeps small screens overflow-free.
                    if (showAnswerOptions)
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 10),
                          child: EncounterAnswerOptions(
                            options: answerOptions,
                            onSelected: controller.submitAnswerOption,
                            selectedIndex: answerFeedback?.selectedIndex,
                            correctIndex: answerFeedback?.correctIndex,
                          ),
                        ),
                      ),

                    if (showMessageClose)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: EncounterAnswerOptions(
                          options: const [
                            InteractionConstants.playerNpcMessageClose,
                          ],
                          onSelected: (_) => controller.exitEncounter(),
                          // One word, not an answer: a short pill, not the
                          // full question width.
                          maxWidthFactor: 0.4,
                        ),
                      ),

                    // Player bubble — AnimatedSize collapses height when hidden so
                    // the Column never overflows its Positioned bounds.
                    // TweenAnimationBuilder (keyed on playerMove) re-triggers the
                    // slide-in each time a new move is submitted.
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      child: showPlayerBubble
                          ? Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: TweenAnimationBuilder<Offset>(
                                key: ValueKey(playerMove),
                                tween: Tween(
                                  begin: const Offset(0.4, 0),
                                  end: Offset.zero,
                                ),
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                                builder: (context, offset, child) =>
                                    FractionalTranslation(
                                      translation: offset,
                                      child: child,
                                    ),
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: PixelBubble(
                                    isBlue: true,
                                    noTail: true,
                                    maxWidthFactor: 0.70,
                                    child: Text(
                                      playerMove ?? '',
                                      style: OverlayTheme.bubbleBodyLarge(
                                        context,
                                        isBlue: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),

                    // Thinking dots
                    if (isWaiting || pvpAnswerInFlight) ...[
                      const SizedBox(height: 16),
                      const ThinkingDots(),
                    ],

                    // narrativeTaunt step: BLUE bubble, center-aligned, types
                    // cinematically, holds 3s, fades out, then narrative reveals.
                    if (isNarrativeTaunt && hasRevealTaunt) ...[
                      const SizedBox(height: 10),
                      AnimatedOpacity(
                        opacity: _tauntVisible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOut,
                        child: Align(
                          alignment: Alignment.center,
                          child: PixelBubble(
                            isBlue: true,
                            minWidth: media.size.width * 0.82,
                            child: EncounterCinematicText(
                              key: ValueKey('taunt_$roundNumber'),
                              text: revealTaunt ?? '',
                              holdAfterTyping: InteractionConstants
                                  .cinematicHoldAfterTypingLong,
                              onTypingComplete: () => _dismissTaunt(controller),
                              style: OverlayTheme.genesisBubble(
                                context,
                                isBlue: true,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],

                    // narrativeReveal step: WHITE bubble, types then holds 3s → advance.
                    if (isNarrativeReveal && hasRevealNarrative) ...[
                      const SizedBox(height: 10),
                      // The coloured options carry the verdict for a tapped
                      // pick; the line stays for a typed or spoken answer.
                      if (state.isNonCombatPve &&
                          state.nonCombatIsCorrect != null &&
                          !(answerFeedback?.revealed ?? false))
                        Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 6),
                          child: Text(
                            state.nonCombatIsCorrect!
                                ? InteractionConstants.nonCombatAnswerCorrect
                                : InteractionConstants.nonCombatAnswerWrong(
                                    state.nonCombatCorrectOption,
                                  ),
                            style: OverlayTheme.answerVerdict(
                              context,
                              isCorrect: state.nonCombatIsCorrect!,
                            ),
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PixelBubble(
                          noTail: true,
                          child: EncounterCinematicText(
                            key: ValueKey('narrative_$roundNumber'),
                            text: revealNarrative ?? '',
                            holdAfterTyping: InteractionConstants
                                .cinematicHoldAfterTypingBrief,
                            onTypingComplete: controller.advanceAfterNarrative,
                            style: OverlayTheme.wizardPrompt(context),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            if (isPickingMove &&
                !state.isPendingLoad &&
                ref.watch(overlayPromptInputProvider.select((p) => p.kind)) ==
                    OverlayPromptInputKind.encounterMove &&
                ref.watch(
                  overlayPromptInputProvider.select((p) => p.inputVisible),
                ))
              Positioned(
                left: 16,
                right: 16,
                bottom: safeBottom + 16 + media.viewInsets.bottom,
                child: NoaChatInputBar(
                  controller: _moveInputController,
                  maxLines: 5,
                  isSending: false,
                  isListening: ref.watch(
                    overlayPromptInputProvider.select((p) => p.isListening),
                  ),
                  onStopListening: () => ref
                      .read(overlayPromptInputProvider.notifier)
                      .stopListening(),
                  // pickingMove: always allow Send/Enter (NPC typing is cosmetic).
                  isCinematicActive: false,
                  hintText: ref.watch(
                    overlayPromptInputProvider.select((p) => p.hint),
                  ),
                  onSend: (text) {
                    final trimmed = text.trim();
                    if (trimmed.isEmpty) {
                      return;
                    }
                    ref
                        .read(overlayPromptInputProvider.notifier)
                        .submitManual(trimmed);
                    if (ref.read(encounterControllerProvider).combatStep ==
                        EncounterCombatStep.playerWindup) {
                      _moveInputController.clear();
                    }
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// The opponent's running answer clock, or null when none / it is ours.
  PvpAnswerClock? _pvpOpponentClock(EncounterState state) {
    final clock = state.pvpQuiz?.clock;
    if (clock == null || clock.isFor(state.pvpCurrentUserId)) {
      return null;
    }
    return clock;
  }

  /// The viewer's own running answer clock, or null.
  PvpAnswerClock? _pvpViewerClock(EncounterState state) {
    final clock = state.pvpQuiz?.clock;
    if (clock == null || !clock.isFor(state.pvpCurrentUserId)) {
      return null;
    }
    return clock;
  }

  /// After accept with no questions yet: one bubble with thinking dots.
  /// After the bounded re-reads gave up: the failure line and a Close.
  Widget _pvpQuizSetupHud(
    BuildContext context,
    EncounterState state,
    EncounterController controller,
    double headerBottom,
  ) {
    final failed = state.pvpQuizSetupFailed;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: headerBottom + 20,
          left: 16,
          right: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelBubble(
                noTail: true,
                child: Text(
                  failed
                      ? InteractionConstants.pvpQuizSetupFailed
                      : InteractionConstants.pvpQuizSettingUp,
                  style: OverlayTheme.wizardPrompt(context),
                ),
              ),
              const SizedBox(height: 10),
              if (failed)
                EncounterAnswerOptions(
                  options: const [InteractionConstants.pvpQuizSetupClose],
                  onSelected: (_) => controller.exitEncounter(),
                  maxWidthFactor: 0.4,
                )
              else
                const ThinkingDots(),
            ],
          ),
        ),
      ],
    );
  }

  /// Countdown card in the bubble language: label, `m:ss`, draining bar.
  Widget _pvpClockBubble(
    BuildContext context, {
    required PvpAnswerClock clock,
    required String label,
    String? hint,
    VoidCallback? onExpired,
  }) {
    return PixelBubble(
      noTail: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          PvpAnswerClockView(
            clock: clock,
            label: label,
            labelStyle: OverlayTheme.wizardPrompt(context),
            timeStyle: OverlayTheme.combatTimer(context),
            onExpired: onExpired,
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(hint, style: OverlayTheme.hintMuted(context)),
          ],
        ],
      ),
    );
  }
}
