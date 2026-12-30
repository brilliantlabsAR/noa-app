part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// The avatar asking a player with no name for a new one. Same bubbles and
// placement as the evolution Q&A.
extension on _UniversalInteractionOverlayState {
  Widget _buildNamePrompt(
    BuildContext context,
    NamePromptState prompt,
    double headerBottom,
  ) {
    final playerAnswer = prompt.lastPlayerAnswer?.trim();

    // Saving: the line, the player's name below it, then dots.
    if (prompt.pendingCheck &&
        playerAnswer != null &&
        playerAnswer.isNotEmpty) {
      return _evolutionTopSlot(
        headerBottom,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (prompt.question.isNotEmpty)
              _evolutionWhiteBubble(context, prompt.question),
            _buildGenesisPlayerAnswerBubble(playerAnswer),
            const SizedBox(height: 16),
            const ThinkingDots(variant: ThinkingDotsVariant.light),
          ],
        ),
      );
    }

    // Live line: typewriter; a question arms the input when typed, the
    // thanks line does not (the overlay closes on its own).
    final tick = prompt.questionTick;
    final saved = prompt.saved;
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
            key: ValueKey('name_q_$tick'),
            isBlue: false,
            noTail: true,
            child: EncounterCinematicText(
              key: ValueKey('name_q_text_$tick'),
              text: prompt.question,
              typingSyncDuration: EncounterCinematicText.estimateTtsSyncWindow(
                prompt.question,
              ),
              style: OverlayTheme.genesisBubble(context, isBlue: false),
              onTypingComplete: saved
                  ? null
                  : () {
                      if (!mounted) {
                        return;
                      }
                      _armNamePromptInput(tick);
                    },
            ),
          ),
        ),
      ),
    );
  }

  void _armNamePromptInput(int tick) {
    ref
        .read(overlayPromptInputProvider.notifier)
        .onCinematicTypingComplete(
          kind: OverlayPromptInputKind.namePrompt,
          promptToken: 'name_$tick',
          isStillValid: () {
            if (!mounted) {
              return false;
            }
            final prompt = ref.read(namePromptNotifierProvider);
            return prompt.isConversationActive &&
                !prompt.pendingCheck &&
                !prompt.saved &&
                prompt.questionTick == tick;
          },
        );
  }
}
