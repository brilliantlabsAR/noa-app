part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// PvP challenge wizard UI builders
extension on _UniversalInteractionOverlayState {
  Widget _buildChallengeWizard(
    BuildContext context,
    ChallengeWizardState wizard,
    double headerBottom,
  ) {
    final media = MediaQuery.of(context);
    // Reserve space for HomeChatInput above the keyboard.
    // Keyboard height is handled separately via the Positioned bottom.
    final keyboardHeight = media.viewInsets.bottom;
    final inputBarReserve = media.padding.bottom + 60.0;

    final isConfirm = wizard.step == ChallengeWizardStep.confirm;
    final isSending = wizard.step == ChallengeWizardStep.sending;
    final isSent = wizard.step == ChallengeWizardStep.sent;

    // The challenged player, big in the avatar slot — same slot and widget as
    // an encounter opponent, whether or not they are on our map.
    final opponentAvatarUrl = wizard.opponent?.avatarUrl?.trim() ?? '';
    final avatarBounds = _computeAvatarSlotBounds(context, headerBottom);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (opponentAvatarUrl.isNotEmpty)
          Positioned(
            top: avatarBounds['top']!,
            left: 0,
            right: 0,
            bottom: avatarBounds['bottom']!,
            child: IgnorePointer(
              child: Center(
                child: EncounterOpponentAvatar(
                  avatarUrl: opponentAvatarUrl,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                ),
              ),
            ),
          ),

        // ── Scrollable conversation list ─────────────────────────────────────
        Positioned(
          top: headerBottom + 8,
          left: 0,
          right: 0,
          // Slide list bottom up with the keyboard.
          bottom: keyboardHeight,
          child: ListView(
            controller: _wizardScrollController,
            padding: EdgeInsets.fromLTRB(16, 4, 16, inputBarReserve),
            children: [
              // The whole challenge: one quiz card, Send or Cancel.
              if (isConfirm)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildWizardSuggestionCard(
                    context,
                    InteractionConstants.wizardQuizConfirm.replaceAll(
                      '%1',
                      wizard.opponent?.name ?? '',
                    ),
                    label: InteractionConstants.wizardQuizLabel,
                    primaryLabel: InteractionConstants.wizardQuizSend,
                    secondaryLabel: InteractionConstants.wizardQuizCancel,
                    onUse: () => ref
                        .read(challengeWizardProvider.notifier)
                        .sendChallenge(),
                    onEdit: () =>
                        ref.read(challengeWizardProvider.notifier).dismiss(),
                  ),
                ),

              // Thinking dots while create is in flight — no bubble wrapper,
              // same as Genesis and Encounter (dots float on the dark overlay).
              if (isSending)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ThinkingDots(variant: ThinkingDotsVariant.light),
                  ),
                ),

              // Error bubble.
              if (wizard.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PixelBubble(
                      child: Text(
                        '⚠️ ${wizard.errorMessage}',
                        style: OverlayTheme.errorLabel(context),
                      ),
                    ),
                  ),
                ),

              // Sent confirmation bubble — same style as system bubbles.
              if (isSent)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildWizardSystemBubble(
                    context,
                    InteractionConstants.wizardChallengeSent,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// White system bubble — left-aligned.
  Widget _buildWizardSystemBubble(BuildContext context, String text) {
    return Align(
      alignment: Alignment.centerLeft,
      child: PixelBubble(
        maxWidthFactor: 0.82,
        child: Text(
          text,
          style: OverlayTheme.bubbleBody(context, isBlue: false),
        ),
      ),
    );
  }

  /// AI suggestion card with [✓ Use this] and [✎ Edit] action buttons.
  ///
  /// Rendered as a solid white PixelBubble (no tail) for visual consistency
  /// with system question bubbles. Fills the full list width. The labels are
  /// overridable so other two-choice prompts (evolution "try again?") reuse
  /// the same card. A null [onUse] drops the filled button and leaves only the
  /// outlined one (story "Leave this story" while the next chapter is due).
  Widget _buildWizardSuggestionCard(
    BuildContext context,
    String suggestion, {
    required VoidCallback? onUse,
    required VoidCallback onEdit,
    String label = InteractionConstants.wizardAiSuggestionLabel,
    String primaryLabel = InteractionConstants.wizardUseSuggestion,
    String secondaryLabel = InteractionConstants.wizardEditSuggestion,
  }) {
    return PixelBubble(
      noTail: true,
      maxWidthFactor: 1.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: OverlayTheme.wizardSuggestionLabel(context)),
          const SizedBox(height: 8),
          Text(
            suggestion,
            style: OverlayTheme.bubbleBody(context, isBlue: false),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              // "✓ Use this" — accept AI suggestion as-is.
              if (onUse != null) ...[
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onUse,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: OverlayTheme.wizardActionFill(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          primaryLabel,
                          style: OverlayTheme.wizardActionPrimary(context),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              // "✎ Edit" — pre-fills HomeChatInput so the user can customise.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onEdit,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: OverlayTheme.wizardActionBorder(context),
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    secondaryLabel,
                    style: OverlayTheme.wizardActionSecondary(context),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
