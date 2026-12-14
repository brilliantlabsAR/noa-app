part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// Encounter intro / loading UI builders
extension on _UniversalInteractionOverlayState {
  Widget _buildPlayerIntroAvatar() {
    final bytes = ref.watch(cachedAvatarBytesProvider).value;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
      );
    }
    return Image.asset(
      AvatarConstants.pvcNpcDefaultAvatarAsset,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );
  }

  Widget _buildEncounterLoading(double headerBottom) {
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

  /// Encounter intro: challengePrompt → playerNameReveal → vsAnimation → opponentReveal → declined.
  Widget _buildEncounterIntro(
    BuildContext context,
    EncounterState encounter,
    double headerBottom,
  ) {
    final avatarBounds = _computeAvatarSlotBounds(context, headerBottom);
    final avatarSlotTop = avatarBounds['top']!;
    final avatarSlotBottom = avatarBounds['bottom']!;

    final opponentName =
        encounter.data?.opponent.name ??
        InteractionConstants.unknownOpponentName;
    final challengeName = encounter.data?.opponent.challengeName;
    final opponentImage = encounter.data?.opponent.imageUrl;
    // NPCs (non-PvP) never fall back to the embryo: invite / session image,
    // then the map pin ([EncounterOpponent.fallbackImageUrl]).
    final opponentIsNpc = !encounter.isPvp;
    final opponentAvatarUrl = opponentIsNpc
        ? (opponentImage ?? '')
        : pvpAvatarUrlOrDefault(opponentImage);
    final opponentFallbackUrl = encounter.data?.opponent.fallbackImageUrl;
    final playerName = (encounter.playerDisplayName?.trim().isNotEmpty == true)
        ? encounter.playerDisplayName!.trim().toUpperCase()
        : InteractionConstants.unknownPlayerName.toUpperCase();

    // Prefer server-provided description; fall back to composed template.
    final challengeIntroText = InteractionConstants.challengeIntroLine(
      opponentName: opponentName,
      challengeDescription: encounter.data?.opponent.challengeDescription,
      challengeName: challengeName,
    );

    final phase = encounter.chatPhase!;
    final acceptPrompt = ref.watch(
      overlayPromptInputProvider.select(
        (p) => (kind: p.kind, inputVisible: p.inputVisible),
      ),
    );
    final showAcceptInput =
        phase == EncounterChatPhase.challengePrompt &&
        !encounter.isPendingLoad &&
        acceptPrompt.kind == OverlayPromptInputKind.encounterAccept &&
        acceptPrompt.inputVisible;

    return Stack(
      fit: StackFit.expand,
      children: [
        Stack(
          children: [
            // Pre-cache opponent portrait (network or stage_0 fallback).
            Positioned(
              width: 0,
              height: 0,
              child: EncounterOpponentAvatar(
                avatarUrl: opponentAvatarUrl,
                fallbackUrl: opponentFallbackUrl,
                isNpc: opponentIsNpc,
                width: 0,
                height: 0,
              ),
            ),

            // ── Phase 1: the NPC under the Y/N bubble ─────────────────────
            // Same slot + widget as opponentReveal; drawn before the bubble
            // so a long invite line sits on top of it, never under it. The
            // URL is the invite's `image_url` (stage_0 NPC fallback).
            if (phase == EncounterChatPhase.challengePrompt)
              Positioned(
                top: avatarSlotTop,
                left: 0,
                right: 0,
                bottom: avatarSlotBottom,
                child: FadeTransition(
                  opacity: _bubbleFade,
                  child: Center(
                    child: EncounterOpponentAvatar(
                      avatarUrl: opponentAvatarUrl,
                      fallbackUrl: opponentFallbackUrl,
                      isNpc: opponentIsNpc,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              ),

            // ── Phase 1: Challenge bubble ─────────────────────────────────
            if (phase == EncounterChatPhase.challengePrompt)
              Positioned(
                top: headerBottom + 16,
                left: 16,
                right: 16,
                child: FadeTransition(
                  opacity: _bubbleFade,
                  child: SlideTransition(
                    position: _bubbleSlide,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 6),
                          child: OverlayNameTag(opponentName),
                        ),
                        PixelBubble(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EncounterCinematicText(
                                key: const ValueKey('challenge_intro'),
                                text: challengeIntroText,
                                typingSyncDuration:
                                    EncounterCinematicText.estimateTtsSyncWindow(
                                      challengeIntroText,
                                    ),
                                onTypingComplete: () =>
                                    setShowAcceptPrompt(true),
                                style: OverlayTheme.wizardPrompt(context),
                              ),
                              if (_showAcceptPrompt) ...[
                                const SizedBox(height: 10),
                                EncounterCinematicText(
                                  key: const ValueKey('challenge_prompt'),
                                  text: InteractionConstants
                                      .challengeAcceptPromptHint,
                                  onTypingComplete:
                                      _armEncounterAcceptPromptInput,
                                  style: OverlayTheme.wizardPromptBold(context),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Yes / No sit right under the bubble, like the
                        // non-combat answers do.
                        if (showAcceptInput) ...[
                          const SizedBox(height: 10),
                          EncounterAnswerOptions(
                            options: const ['Yes', 'No'],
                            onSelected: (index) => ref
                                .read(overlayPromptInputProvider.notifier)
                                .submitManual(index == 0 ? 'yes' : 'no'),
                            // One word each: short pills, like Close.
                            maxWidthFactor: 0.4,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

            // ── Phase 2: Player name + avatar reveal ───────────────────────
            if (phase == EncounterChatPhase.playerNameReveal) ...[
              Positioned(
                top: avatarSlotTop,
                left: 0,
                right: 0,
                bottom: avatarSlotBottom,
                child: FadeTransition(
                  opacity: _nameFade,
                  child: ScaleTransition(
                    scale: _nameScale,
                    child: Center(child: _buildPlayerIntroAvatar()),
                  ),
                ),
              ),
              Positioned(
                top: avatarSlotTop - 8,
                left: 0,
                right: 0,
                child: FadeTransition(
                  opacity: _nameFade,
                  child: ScaleTransition(
                    scale: _nameScale,
                    child: Center(
                      child: PixelBubble(
                        minWidth: 0,
                        child: Text(
                          playerName,
                          textAlign: TextAlign.center,
                          style: OverlayTheme.revealName(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],

            // ── Phase 3: VS logo punch ────────────────────────────────────
            if (phase == EncounterChatPhase.vsAnimation)
              Positioned.fill(
                child: Center(
                  child: FadeTransition(
                    opacity: _vsFade,
                    child: ScaleTransition(
                      scale: _vsScale,
                      child: Image.asset(
                        'assets/images/VS.png',
                        width: MediaQuery.of(context).size.width * 0.85,
                        height: MediaQuery.of(context).size.width * 0.85,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),

            // ── Phase 4: Opponent reveal ──────────────────────────────────
            if (phase == EncounterChatPhase.opponentReveal) ...[
              Positioned(
                top: avatarSlotTop,
                left: 0,
                right: 0,
                bottom: avatarSlotBottom,
                child: FadeTransition(
                  opacity: _oppFade,
                  child: SlideTransition(
                    position: _oppSlide,
                    child: Center(
                      child: EncounterOpponentAvatar(
                        avatarUrl: opponentAvatarUrl,
                        fallbackUrl: opponentFallbackUrl,
                        isNpc: opponentIsNpc,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: avatarSlotTop - 8,
                left: 0,
                right: 0,
                child: FadeTransition(
                  opacity: _oppFade,
                  child: Center(
                    child: PixelBubble(
                      minWidth: 0,
                      child: Text(
                        opponentName.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: OverlayTheme.revealName(context),
                      ),
                    ),
                  ),
                ),
              ),
            ],

            // ── Declined state (user decline or FCM timeout message) ───────
            if (phase == EncounterChatPhase.declined)
              Positioned(
                top: headerBottom + 16,
                left: 16,
                right: 16,
                child: Builder(
                  builder: (context) {
                    final message =
                        encounter.lastNarrative ??
                        InteractionConstants.challengeDeclined;
                    final awaitingFcmTimeout = ref
                        .read(encounterControllerProvider.notifier)
                        .isAwaitingFcmTimeoutDismiss;
                    final textStyle = OverlayTheme.wizardPrompt(context);

                    final bubbleColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 6),
                          child: OverlayNameTag(opponentName),
                        ),
                        PixelBubble(
                          child: awaitingFcmTimeout
                              ? EncounterCinematicText(
                                  key: ValueKey('fcm_timeout_$message'),
                                  text: message,
                                  style: textStyle,
                                  onTypingComplete: () {
                                    unawaited(
                                      _finishFcmTimeoutBubblePresentation(),
                                    );
                                  },
                                )
                              : Text(message, style: textStyle),
                        ),
                      ],
                    );

                    // FCM timeout jumps from loading → declined; skip fade-in
                    // so the bubble is visible at once.
                    if (awaitingFcmTimeout) {
                      return bubbleColumn;
                    }

                    return FadeTransition(
                      opacity: _bubbleFade,
                      child: SlideTransition(
                        position: _bubbleSlide,
                        child: bubbleColumn,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }
}
