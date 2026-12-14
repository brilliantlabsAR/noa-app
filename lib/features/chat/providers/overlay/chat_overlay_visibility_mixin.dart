part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Showing, hiding, expanding and collapsing the overlay.
mixin _ChatOverlayVisibilityMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  // ─────────────────────────────────────────────────────────────────────────
  // Overlay visibility
  // ─────────────────────────────────────────────────────────────────────────

  void Function()? _createOverlayWidget;

  void setOverlayWidgetFactory(void Function()? factory) {
    _createOverlayWidget = factory;
  }

  void showOverlay({bool userInitiated = false}) {
    if (suppressPassiveChatUi && !userInitiated) {
      return;
    }
    final latest = state.messages.isNotEmpty ? state.messages.last : null;
    state = state.copyWith(
      state: ChatOverlayState.collapsed,
      indexMessageId: latest?.id ?? state.indexMessageId,
      expandAnchorMessageId: null,
    );
    _triggerOverlayUpdate();
    ref.read(globalOverlayLayerProvider.notifier).showChat();
  }

  @override
  void showOverlayExpanded({bool userInitiated = false}) {
    if (suppressPassiveChatUi && !userInitiated) {
      return;
    }
    // Passive LiveKit / agent turns must not cover MiniApp.
    if (!userInitiated && !_isOnMapHomeSurface()) {
      return;
    }
    final latest = state.messages.isNotEmpty ? state.messages.last : null;
    state = state.copyWith(
      state: ChatOverlayState.expanded,
      indexMessageId: latest?.id ?? state.indexMessageId,
      expandAnchorMessageId: latest?.id ?? state.expandAnchorMessageId,
    );
    _triggerOverlayUpdate();
    ref.read(globalOverlayLayerProvider.notifier).showChat();
    syncLiveCinematicEligibilityOnExpand();
  }

  @override
  void resetVisibility() {
    if (state.state == ChatOverlayState.hidden) {
      return;
    }
    state = state.copyWith(
      state: ChatOverlayState.hidden,
      showingQuestionnaire: false,
      isNarrativeTyping: false,
      cinematicText: null,
      genesisVasFormFillActive: false,
      genesisAnswerInputReady: false,
      genesisSubmitError: null,
    );
    ref.read(globalOverlayLayerProvider.notifier).hideChat();
  }

  void hideOverlay() {
    _cancelTts();
    state = state.copyWith(
      state: ChatOverlayState.hidden,
      unreadCount: 0,
      hasNewMessages: false,
      showingQuestionnaire: false,
      isNarrativeTyping: false,
      cinematicText: null,
      genesisVasFormFillActive: false,
      genesisAnswerInputReady: false,
      genesisSubmitError: null,
    );
    ref.read(globalOverlayLayerProvider.notifier).hideChat();
    // Restore Search Friends mode when the bubble is gone.
    _disableMapChromeForChat();
  }

  /// Triggers overlay update if not hidden and widget factory is available
  @override
  void _triggerOverlayUpdate() {
    if (state.state != ChatOverlayState.hidden &&
        _createOverlayWidget != null) {
      _createOverlayWidget!();
    }
  }

  /// Expand the overlay to fullscreen (user-initiated).
  @override
  void expandOverlay({bool userInitiated = true}) {
    if (state.state == ChatOverlayState.hidden) {
      showOverlayExpanded(userInitiated: userInitiated);
      return;
    }
    if (state.state == ChatOverlayState.collapsed) {
      // Use the current index bubble as the expand anchor; if none,
      // fall back to the latest message.
      final messages = state.messages;
      final latest = messages.isNotEmpty ? messages.last : null;
      final anchorId = state.indexMessageId ?? latest?.id;
      state = state.copyWith(
        state: ChatOverlayState.transitioning,
        unreadCount: 0, // Clear unread count when expanding
        expandAnchorMessageId: anchorId,
      );
      _triggerOverlayUpdate();

      // After a brief moment, complete the transition
      Future.delayed(const Duration(milliseconds: 50), () {
        if (state.state == ChatOverlayState.transitioning) {
          state = state.copyWith(state: ChatOverlayState.expanded);
          _triggerOverlayUpdate();
          syncLiveCinematicEligibilityOnExpand();
        }
      });
    }
  }

  @override
  void collapseOverlay() {
    if (state.state == ChatOverlayState.hidden ||
        state.state == ChatOverlayState.collapsed) {
      return;
    }
    final wasGenesisQuestionnaire = state.showingQuestionnaire;
    _cancelTts();
    setTyping(false);
    cancelAgentReplyPlaceholder();
    settleLiveCinematicReply();
    final latest = state.messages.isNotEmpty ? state.messages.last : null;
    state = state.copyWith(
      state: ChatOverlayState.collapsed,
      indexMessageId: latest?.id ?? state.indexMessageId,
      expandAnchorMessageId: null,
      showingQuestionnaire: false,
      isNarrativeTyping: false,
      cinematicText: null,
      genesisVasFormFillActive: false,
      genesisAnswerInputReady: false,
      genesisSubmitError: null,
    );
    _triggerOverlayUpdate();

    if (wasGenesisQuestionnaire && VasCapability.isSupported()) {
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (!ref.mounted) {
          return;
        }
        try {
          ref
              .read(conversationCoordinatorProvider.notifier)
              .notifyConversationEnded();
        } catch (_) {}
      });
    }
  }

  @override
  Future<void> collapseOverlayAnimated() {
    if (state.state == ChatOverlayState.hidden ||
        state.state == ChatOverlayState.collapsed) {
      final existing = _collapseCompleter;
      _collapseCompleter = null;
      if (existing != null && !existing.isCompleted) {
        existing.complete();
      }
      return Future.value();
    }
    final existing = _collapseCompleter;
    if (existing != null) {
      return existing.future;
    }
    final completer = Completer<void>();
    _collapseCompleter = completer;
    collapseOverlay();
    Future<void>.delayed(const Duration(milliseconds: 700)).then((_) {
      if (!completer.isCompleted) {
        completer.complete();
        if (identical(_collapseCompleter, completer)) {
          _collapseCompleter = null;
        }
      }
    });
    return completer.future;
  }

  void notifyCollapseAnimationComplete() {
    final completer = _collapseCompleter;
    _collapseCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void toggleOverlay() {
    switch (state.state) {
      case ChatOverlayState.hidden:
        showOverlay(userInitiated: true);
        break;
      case ChatOverlayState.collapsed:
        expandOverlay();
        break;
      case ChatOverlayState.expanded:
        collapseOverlay();
        break;
      case ChatOverlayState.transitioning:
        break;
    }
  }

  void openWithMessage({
    required String content,
    ChatOpenMode mode = ChatOpenMode.normal,
    String? sessionId,
  }) {
    final id = sessionId ?? DateTime.now().millisecondsSinceEpoch.toString();
    final tab = mode == ChatOpenMode.programs ? 'programs' : 'normal';
    ref.read(transcriptionUiStateProvider.notifier).selectTab(tab);
    final seed = ChatMessage.ai(content: content, sessionId: id);
    final updatedMessages = [...state.messages, seed];
    _bubbleGate.onLiveMessage();
    state = state.copyWith(
      messages: updatedMessages,
      currentSession: id,
      indexMessageId: seed.id,
      expandAnchorMessageId: seed.id,
    );
    showOverlayExpanded();
  }

  /// Header close (X): collapse on Local (bubble stays); hide on Global.
  /// No-op during mandatory Genesis questionnaire / hatch ceremony.
  Future<void> dismissFromHeaderClose() async {
    final hatching = ref.read(hatchingStateProvider);
    final nameLoadError =
        state.genesisSubmitError ==
        InteractionConstants.genesisNamePromptLoadError;
    // Naming-load error must remain dismissible (Retry/Close / header X).
    if (nameLoadError) {
      await dismissGenesisNameLoadError();
      return;
    }
    final genesisCeremonyLocked =
        state.showingQuestionnaire ||
        state.genesisHatchRevealPending ||
        (state.genesisHatchMeetPrompt != null &&
            state.genesisHatchMeetPrompt!.isNotEmpty) ||
        hatching == HatchingPhase.waitingForAvatar ||
        hatching == HatchingPhase.blasting ||
        hatching == HatchingPhase.revealingAvatar;
    if (genesisCeremonyLocked) {
      return;
    }
    settleLiveCinematicReply();
    setTyping(false);
    cancelAgentReplyPlaceholder();
    var onLocal = false;
    try {
      onLocal = ref.read(mapZoomLevelNotifierProvider).allowsMapChrome;
    } catch (_) {}
    if (onLocal) {
      _autoRevealSuppressedThisSession = false;
      _closedUntilNextUserTurn = true;
      // X returns to "no bubble" until the next session lands a message.
      _bubbleGate.onDismissed();
      if (state.state == ChatOverlayState.expanded ||
          state.state == ChatOverlayState.transitioning) {
        await collapseOverlayAnimated();
      }
      _ensureMapChromeForChat();
      if (_needsNonChatBubble()) {
        if (state.state == ChatOverlayState.hidden) {
          showOverlay();
        }
      } else if (state.state != ChatOverlayState.hidden) {
        hideOverlay();
      }
      return;
    }
    _autoRevealSuppressedThisSession = true;
    if (state.state == ChatOverlayState.expanded ||
        state.state == ChatOverlayState.transitioning) {
      await collapseOverlayAnimated();
    }
    if (state.state != ChatOverlayState.hidden) {
      hideOverlay();
    }
    _disableMapChromeForChat();
  }
}
