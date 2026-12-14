part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// Avatar evolution Q&A — same bubbles, placement and pacing as Genesis.
extension on _UniversalInteractionOverlayState {
  Widget _evolutionTopSlot(double headerBottom, Widget child) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(top: headerBottom + 16, left: 16, right: 16, child: child),
      ],
    );
  }

  Widget _evolutionWhiteBubble(BuildContext context, String text) {
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.85,
          minWidth: 100,
        ),
        child: PixelBubble(
          isBlue: false,
          noTail: true,
          child: Text(
            text,
            style: OverlayTheme.genesisBubble(context, isBlue: false),
          ),
        ),
      ),
    );
  }

  Widget _buildEvolutionConversation(
    BuildContext context,
    WidgetRef ref,
    EvolutionState evo,
    double headerBottom,
  ) {
    final notifier = ref.read(evolutionNotifierProvider.notifier);

    // ── Error (load or submit): blue bubble + Retry / Close ────────────────
    final err = evo.error?.trim();
    if (err != null && err.isNotEmpty) {
      return _evolutionTopSlot(
        headerBottom,
        Align(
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
                  noTail: true,
                  child: Text(
                    err,
                    style: OverlayTheme.genesisBubble(context, isBlue: true),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => unawaited(notifier.retry()),
                      child: Text(
                        InteractionConstants.evolutionRetry,
                        style: OverlayTheme.genesisBubble(
                          context,
                          isBlue: true,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: notifier.dismiss,
                      child: Text(
                        InteractionConstants.evolutionClose,
                        style: OverlayTheme.genesisBubble(
                          context,
                          isBlue: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ── Last evolution failed: reason, then the "try again?" card ──────────
    final failureNotice = evo.failureNotice?.trim();
    if (evo.showsFailure && failureNotice != null && failureNotice.isNotEmpty) {
      return _evolutionTopSlot(
        headerBottom,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _evolutionWhiteBubble(context, failureNotice),
            const SizedBox(height: 10),
            _buildWizardSuggestionCard(
              context,
              InteractionConstants.evolutionTryAgainQuestion,
              label: InteractionConstants.evolutionFailedCardLabel,
              primaryLabel: InteractionConstants.evolutionTryAgain,
              secondaryLabel: InteractionConstants.evolutionNotNow,
              onUse: () => unawaited(notifier.retryAfterFailure()),
              onEdit: notifier.dismiss,
            ),
          ],
        ),
      );
    }

    // ── Loading questions ──────────────────────────────────────────────────
    if (evo.phase == EvolutionPhase.loading ||
        evo.phase == EvolutionPhase.ready) {
      return _evolutionTopSlot(
        headerBottom,
        const Align(
          alignment: Alignment.topLeft,
          child: ThinkingDots(variant: ThinkingDotsVariant.light),
        ),
      );
    }

    // ── Answers queued: white status line + dots, no input ─────────────────
    if (evo.phase == EvolutionPhase.submitted) {
      return _evolutionTopSlot(
        headerBottom,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _evolutionWhiteBubble(
              context,
              InteractionConstants.evolutionSubmittedLine,
            ),
            const SizedBox(height: 16),
            const Center(
              child: ThinkingDots(variant: ThinkingDotsVariant.dark),
            ),
          ],
        ),
      );
    }

    // ── Evolution complete: reveal line (white) ────────────────────────────
    if (evo.phase == EvolutionPhase.complete) {
      final completion = evo.completion;
      final title = completion?.title?.trim().isNotEmpty == true
          ? completion!.title!.trim()
          : InteractionConstants.evolutionCompleteTitle(
              completion?.evolutionLevel ?? evo.evolutionLevel ?? 0,
            );
      final phrase = completion?.enhancementPhrase?.trim();
      final body = phrase != null && phrase.isNotEmpty
          ? phrase
          : (completion?.body?.trim().isNotEmpty == true
                ? completion!.body!.trim()
                : InteractionConstants.evolutionCompleteFallback);
      final line = '$title\n\n$body';
      return _evolutionTopSlot(
        headerBottom,
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.85,
              minWidth: 100,
            ),
            child: PixelBubble(
              key: ValueKey('evo_complete_${evo.questionTick}'),
              isBlue: false,
              noTail: true,
              child: EncounterCinematicText(
                key: ValueKey('evo_complete_text_${evo.questionTick}'),
                text: line,
                typingSyncDuration:
                    EncounterCinematicText.estimateTtsSyncWindow(body),
                style: OverlayTheme.genesisBubble(context, isBlue: false),
              ),
            ),
          ),
        ),
      );
    }

    // ── Answering / submitting ─────────────────────────────────────────────
    final question = evo.currentQuestion?.trim() ?? '';
    final playerAnswer = evo.lastPlayerAnswer?.trim();
    final showPlayerChat =
        playerAnswer != null && playerAnswer.isNotEmpty && evo.pendingCheck;

    // Question on the left, player answer below on the right, then dots
    // (identical column to the Genesis windup).
    if (showPlayerChat) {
      return _evolutionTopSlot(
        headerBottom,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (question.isNotEmpty) _evolutionWhiteBubble(context, question),
            _buildGenesisPlayerAnswerBubble(playerAnswer),
            const SizedBox(height: 16),
            const ThinkingDots(variant: ThinkingDotsVariant.light),
          ],
        ),
      );
    }

    if (question.isEmpty) {
      return _evolutionTopSlot(
        headerBottom,
        const Align(
          alignment: Alignment.topLeft,
          child: ThinkingDots(variant: ThinkingDotsVariant.light),
        ),
      );
    }

    // Live question: typewriter; arms the input when typed.
    final index = evo.currentIndex;
    final tick = evo.questionTick;
    return _evolutionTopSlot(
      headerBottom,
      Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.85,
            minWidth: 100,
          ),
          child: PixelBubble(
            key: ValueKey('evo_q_${index}_$tick'),
            isBlue: false,
            noTail: true,
            child: EncounterCinematicText(
              key: ValueKey('evo_q_text_${index}_$tick'),
              text: question,
              typingSyncDuration: EncounterCinematicText.estimateTtsSyncWindow(
                question,
              ),
              style: OverlayTheme.genesisBubble(context, isBlue: false),
              onTypingComplete: () {
                if (!mounted) {
                  return;
                }
                _armEvolutionPromptInput(index, tick);
              },
            ),
          ),
        ),
      ),
    );
  }
}
