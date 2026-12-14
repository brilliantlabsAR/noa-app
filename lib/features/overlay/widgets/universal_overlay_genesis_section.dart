part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// Genesis questionnaire UI builders
extension on _UniversalInteractionOverlayState {
  Widget _buildGenesisPlayerAnswerBubble(String playerAnswer) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TweenAnimationBuilder<Offset>(
          key: ValueKey(playerAnswer),
          tween: Tween(begin: const Offset(0.4, 0), end: Offset.zero),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          builder: (context, offset, child) =>
              FractionalTranslation(translation: offset, child: child),
          child: Align(
            alignment: Alignment.centerRight,
            child: PixelBubble(
              isBlue: true,
              noTail: true,
              maxWidthFactor: 0.70,
              child: Text(
                playerAnswer,
                style: OverlayTheme.bubbleBodyLarge(context, isBlue: true),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Genesis questionnaire bubble (white or blue, typewriter effect).
  Widget _buildGenesisBubble(
    BuildContext context,
    WidgetRef ref,
    ChatOverlayData genesis,
    double headerBottom,
  ) {
    final cinematic = genesis.cinematicText?.trim();
    if (cinematic != null && cinematic.isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: headerBottom + 16,
            left: 16,
            right: 16,
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.85,
                  minWidth: 100,
                ),
                child: PixelBubble(
                  isBlue: false,
                  child: Text(
                    cinematic,
                    style: OverlayTheme.genesisBubble(context, isBlue: false),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final err = genesis.genesisSubmitError?.trim();
    if (err != null && err.isNotEmpty) {
      final isNameLoadError =
          err == InteractionConstants.genesisNamePromptLoadError;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: headerBottom + 16,
            left: 16,
            right: 16,
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.85,
                  minWidth: 100,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PixelBubble(
                      isBlue: true,
                      noTail: false,
                      child: Text(
                        err,
                        style: OverlayTheme.genesisBubble(
                          context,
                          isBlue: true,
                        ),
                      ),
                    ),
                    if (isNameLoadError) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () {
                              unawaited(
                                ref
                                    .read(chatOverlayNotifierProvider.notifier)
                                    .retryGenesisHatchNamePrompt(),
                              );
                            },
                            child: Text(
                              InteractionConstants.genesisNamePromptRetry,
                              style: OverlayTheme.genesisBubble(
                                context,
                                isBlue: true,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              unawaited(
                                ref
                                    .read(chatOverlayNotifierProvider.notifier)
                                    .dismissGenesisNameLoadError(),
                              );
                            },
                            child: Text(
                              InteractionConstants.genesisNamePromptClose,
                              style: OverlayTheme.genesisBubble(
                                context,
                                isBlue: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () {
                          unawaited(
                            ref
                                .read(chatOverlayNotifierProvider.notifier)
                                .startOrResumeGenesis(),
                          );
                        },
                        child: Text(
                          InteractionConstants.genesisErrorRetry,
                          style: OverlayTheme.genesisBubble(
                            context,
                            isBlue: true,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    final playerAnswer = genesis.lastPlayerAnswer?.trim();
    // Keep the chat column stable through API + pendingSequence (avoids disposing
    // TweenAnimationBuilder mid-slide when the next step loads).
    final showPlayerChat =
        playerAnswer != null &&
        playerAnswer.isNotEmpty &&
        (genesis.pendingGenesisCheck || _genesis.pendingSequence);

    // Freeze the prompt the user just answered (same idea as combat lastNarrative).
    final frozenQuestion =
        (!_genesis.isSystemResponse && _genesis.cinematicLine.trim().isNotEmpty)
        ? _genesis.cinematicLine
        : genesis.v3Scenario?.trim();
    final hasFrozenQuestion =
        frozenQuestion != null && frozenQuestion.isNotEmpty;

    // PvE-style chat: question on the left, player answer below on the right, then dots.
    if (showPlayerChat) {
      final isWelcomeQuestion = genesis.v3CurrentStep <= 1;
      final showWindupDots =
          genesis.pendingGenesisCheck || _genesis.pendingSequence;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: headerBottom + 16,
            left: 16,
            right: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasFrozenQuestion)
                  Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.85,
                        minWidth: 100,
                      ),
                      child: PixelBubble(
                        isBlue: false,
                        noTail: isWelcomeQuestion,
                        child: Text(
                          frozenQuestion,
                          style: OverlayTheme.genesisBubble(
                            context,
                            isBlue: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                _buildGenesisPlayerAnswerBubble(playerAnswer),
                if (showWindupDots) ...[
                  const SizedBox(height: 16),
                  const ThinkingDots(variant: ThinkingDotsVariant.light),
                ],
              ],
            ),
          ),
        ],
      );
    }

    // Show thinking dots when:
    //   (a) API is in-flight (pendingGenesisCheck) — main user-visible delay.
    //   (b) New data arrived this frame but the animation hasn't started yet
    //       (_genesis.pendingSequence) — bridges the 1-frame gap before
    //       isNarrativeTyping becomes true, preventing a white flash.
    //   (c) Narrative typing started but bubble text hasn't rendered yet.
    if ((genesis.pendingGenesisCheck ||
            _genesis.pendingSequence ||
            (genesis.isNarrativeTyping && _genesis.cinematicLine.isEmpty)) &&
        !showPlayerChat) {
      // Still loading — show pixel loading dots
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: headerBottom + 16,
            left: 16,
            child: const ThinkingDots(variant: ThinkingDotsVariant.light),
          ),
        ],
      );
    }

    if (_genesis.cinematicLine.isEmpty) {
      final fallbackText =
          genesis.v3Scenario?.trim() ?? genesis.v3SystemResponse?.trim();
      if (fallbackText != null && fallbackText.isNotEmpty) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: headerBottom + 16,
              left: 16,
              right: 16,
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.85,
                    minWidth: 100,
                  ),
                  child: PixelBubble(
                    isBlue: genesis.v3SystemResponse?.trim() == fallbackText,
                    noTail: genesis.v3CurrentStep <= 1,
                    child: Text(
                      fallbackText,
                      style: OverlayTheme.genesisBubble(
                        context,
                        isBlue:
                            genesis.v3SystemResponse?.trim() == fallbackText,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: headerBottom + 16,
          left: 16,
          right: 16,
          child: Align(
            alignment: Alignment.topLeft,
            child: AnimatedOpacity(
              opacity: _genesis.bubbleOpacity,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.85,
                  minWidth: 100.0,
                ),
                child: Builder(
                  builder: (context) {
                    // System response for step 0/1 is the welcome message (white, no tail).
                    // System response for step > 1 is the narrator reaction (blue, with tail).
                    final isWelcomeMessage =
                        _genesis.isSystemResponse && genesis.v3CurrentStep <= 1;
                    final isReaction =
                        _genesis.isSystemResponse && genesis.v3CurrentStep > 1;

                    final isBlue = isReaction;
                    final noTail = isWelcomeMessage;

                    final cinematicTick = _genesis.cinematicTick;
                    final line = _genesis.cinematicLine;
                    final textStyle = OverlayTheme.genesisBubble(
                      context,
                      isBlue: isBlue,
                    );
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PixelBubble(
                          isBlue: isBlue,
                          noTail: noTail,
                          child: EncounterCinematicText(
                            key: ValueKey(cinematicTick),
                            text: line,
                            typingSyncDuration:
                                EncounterCinematicText.estimateTtsSyncWindow(
                                  line,
                                ),
                            style: textStyle,
                            onTypingComplete: () {
                              _genesis.signalCinematicTyped(cinematicTick);
                              if (!_genesis.lineArmsAnswerOnComplete ||
                                  !mounted) {
                                return;
                              }
                              final step = ref
                                  .read(chatOverlayNotifierProvider)
                                  .v3CurrentStep;
                              _armGenesisPromptInput(
                                step,
                                _genesis.sequenceGeneration,
                              );
                            },
                          ),
                        ),

                        // Thinking dots below the completion bubble: shown after
                        // "Your story is taking shape…" finishes typing while the
                        // hatch API completes in the background.  Centered
                        // horizontally so it reads as a system-level status, not
                        // a speech bubble.
                        if (_genesis.showCompletionThinking) ...[
                          const SizedBox(height: 16),
                          const Center(
                            child: ThinkingDots(
                              variant: ThinkingDotsVariant.dark,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
