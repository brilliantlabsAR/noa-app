part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Live cinematic reply reveal and background tool / mini-app build sessions.
mixin _ChatOverlayCinematicMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  ///  [ChangeNotifier.notifyListeners] on every stream
  /// delta; OverlayPortal children need the same explicit rebuild signal.
  @override
  void _bumpChatOverlayStreamTick() {
    ref.read(chatOverlayStreamTickProvider.notifier).state++;
  }

  /// True when the latest user turn already has thinking or assistant content.
  bool hasActiveAgentReplyAfterLastUser() {
    final lastUserIdx = _indexOfLastUserMessage();
    if (lastUserIdx < 0) {
      return false;
    }
    for (var i = lastUserIdx + 1; i < state.messages.length; i++) {
      final message = state.messages[i];
      if (message.isUser) {
        break;
      }
      if (message.isTyping == true && message.content.trim().isEmpty) {
        return true;
      }
      if (message.content.trim().isNotEmpty) {
        return true;
      }
      if (_isInFlightAgentReplyMessage(message)) {
        return true;
      }
    }
    return false;
  }

  /// Fullscreen chat list is open (or animating open).
  ///
  /// LiveKit thinking bubbles and cinematic typewriter run only in this state.
  /// When false, turns still append to [state.messages] for later viewing.
  @override
  bool get isChatListExpanded =>
      state.state == ChatOverlayState.expanded ||
      state.state == ChatOverlayState.transitioning;

  /// Only the current voice-reply bubble may use cinematic typewriter.
  @override
  bool isLiveCinematicMessage(String messageId) {
    if (!_liveCinematicSessionActive ||
        !_liveCinematicEligible ||
        _liveCinematicMessageId != messageId) {
      return false;
    }
    final message = _messageById(messageId);
    if (message?.metadata?[ChatConstants.cinematicSettledKey] == true) {
      return false;
    }
    return true;
  }

  @override
  ChatMessage? _messageById(String messageId) {
    for (final message in state.messages) {
      if (message.id == messageId) {
        return message;
      }
    }
    return null;
  }

  int liveCinematicRevealProgress(String messageId) {
    if (!isLiveCinematicMessage(messageId)) {
      return 0;
    }
    return _liveCinematicRevealedChars;
  }

  void updateLiveCinematicRevealProgress(String messageId, int charCount) {
    if (!isLiveCinematicMessage(messageId)) {
      return;
    }
    if (charCount <= _liveCinematicRevealedChars) {
      return;
    }
    _liveCinematicRevealedChars = charCount;

    final idx = state.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) {
      return;
    }
    final existing = state.messages[idx];
    final metadata = Map<String, dynamic>.from(existing.metadata ?? {})
      ..[ChatConstants.cinematicRevealedCharsKey] = charCount;
    final messages = List<ChatMessage>.from(state.messages)
      ..[idx] = existing.copyWith(metadata: metadata);
    state = state.copyWith(messages: messages);
  }

  /// Ends cinematic for the active voice reply — static text from here on.
  @override
  void settleLiveCinematicReply() {
    final messageId = _liveCinematicMessageId;
    _liveCinematicSessionActive = false;
    _liveCinematicEligible = false;
    _liveCinematicMessageId = null;
    _liveCinematicRevealedChars = 0;
    _finalizeCinematicMessages(settledMessageId: messageId);
  }

  void _finalizeCinematicMessages({String? settledMessageId}) {
    var changed = false;
    final messages = state.messages.map((message) {
      final metadata = message.metadata;
      final hadCinematic =
          metadata != null &&
          (metadata.containsKey(ChatConstants.cinematicRevealKey) ||
              metadata.containsKey(ChatConstants.agentReplyStreamingKey) ||
              metadata.containsKey(ChatConstants.cinematicRevealedCharsKey) ||
              metadata.containsKey(ChatConstants.cinematicSettledKey));
      final shouldSettle =
          message.id == settledMessageId ||
          metadata?[ChatConstants.cinematicRevealKey] == true;
      if (!hadCinematic && !shouldSettle) {
        return message;
      }
      final next = Map<String, dynamic>.from(metadata ?? {})
        ..remove(ChatConstants.cinematicRevealKey)
        ..remove(ChatConstants.agentReplyStreamingKey)
        ..remove(ChatConstants.cinematicRevealedCharsKey);
      if (shouldSettle) {
        next[ChatConstants.cinematicSettledKey] = true;
      }
      changed = true;
      // Empty map, not null: copyWith keeps the old metadata for null.
      return message.copyWith(metadata: next);
    }).toList();
    if (changed) {
      state = state.copyWith(messages: messages);
    }
  }

  bool _isOverlayExpandedForCinematic() => isChatListExpanded;

  @override
  void _beginLiveCinematicSession(String messageId) {
    final existing = _messageById(messageId);
    if (existing?.metadata?[ChatConstants.cinematicSettledKey] == true) {
      return;
    }

    if (_liveCinematicMessageId != messageId) {
      if (_liveCinematicMessageId != null) {
        _stripCinematicMetadata(_liveCinematicMessageId!);
      }
      _liveCinematicMessageId = messageId;
      final persisted =
          existing?.metadata?[ChatConstants.cinematicRevealedCharsKey];
      _liveCinematicRevealedChars = persisted is int ? persisted : 0;
      _liveCinematicEligible = _isOverlayExpandedForCinematic();
      _liveCinematicSessionActive = _liveCinematicEligible;
      if (_liveCinematicEligible) {
        _stripCinematicMetadataExcept(messageId);
      }
    }
  }

  /// Called when the chat list expands — no retroactive cinematic catch-up.
  @override
  void syncLiveCinematicEligibilityOnExpand() {
    markMessagesAsRead();
  }

  void _stripCinematicMetadataExcept(String keepMessageId) {
    var changed = false;
    final messages = state.messages.map((message) {
      if (message.id == keepMessageId) {
        return message;
      }
      final stripped = _messageWithoutCinematicMetadata(message);
      if (!identical(stripped, message)) {
        changed = true;
      }
      return stripped;
    }).toList();
    if (changed) {
      state = state.copyWith(messages: messages);
    }
  }

  void _stripCinematicMetadata(String messageId) {
    final idx = state.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) {
      return;
    }
    final existing = state.messages[idx];
    final stripped = _messageWithoutCinematicMetadata(existing);
    if (identical(stripped, existing)) {
      return;
    }
    final messages = List<ChatMessage>.from(state.messages)..[idx] = stripped;
    state = state.copyWith(messages: messages);
  }

  ChatMessage _messageWithoutCinematicMetadata(ChatMessage message) {
    final metadata = message.metadata;
    if (metadata == null ||
        (!metadata.containsKey(ChatConstants.cinematicRevealKey) &&
            !metadata.containsKey(ChatConstants.agentReplyStreamingKey) &&
            !metadata.containsKey(ChatConstants.cinematicRevealedCharsKey))) {
      return message;
    }
    final next = Map<String, dynamic>.from(metadata)
      ..remove(ChatConstants.cinematicRevealKey)
      ..remove(ChatConstants.agentReplyStreamingKey)
      ..remove(ChatConstants.cinematicRevealedCharsKey);
    // Empty map, not null: copyWith keeps the old metadata for null.
    return message.copyWith(metadata: next);
  }

  /// True when the header X should offer to dismiss active chat UI.
  bool get shouldShowHeaderCloseForChat {
    if (state.state == ChatOverlayState.expanded ||
        state.state == ChatOverlayState.transitioning) {
      return true;
    }
    if (state.state == ChatOverlayState.collapsed) {
      return state.isTyping ||
          hasAgentReplyPlaceholder ||
          _liveCinematicSessionActive ||
          state.messages.any((m) => m.isTyping == true);
    }
    return false;
  }

  bool get isBackgroundToolSessionActive => _backgroundToolSessionDepth > 0;

  /// True while tool/miniapp/system flows should not auto-expand chat or bump
  /// passive notification badges (same policy as quota [deliverUserFacingMessage]).
  @override
  bool get suppressPassiveChatUi =>
      isBackgroundToolSessionActive || _miniappBuildSuppressionDepth > 0;

  void _collapseIfExpandedForPassiveFlow() {
    if (state.state == ChatOverlayState.expanded ||
        state.state == ChatOverlayState.transitioning) {
      collapseOverlay();
    }
  }

  /// While active, [showOverlayExpanded] / [showOverlay] are no-ops unless
  /// [userInitiated] is true.
  /// [collapseOpenChat] false keeps a chat the user has open (a mini-app
  /// run asked for in that chat); it still stops the chat popping open.
  void beginBackgroundToolSession({bool collapseOpenChat = true}) {
    _backgroundToolSessionDepth++;
    if (collapseOpenChat) {
      _collapseIfExpandedForPassiveFlow();
    }
  }

  void endBackgroundToolSession() {
    if (_backgroundToolSessionDepth > 0) {
      _backgroundToolSessionDepth--;
    }
  }

  /// Call when vibe_code enqueues a miniapp job; pair with [endMiniappBuildSuppression]
  /// on terminal FCM or RPC failure.
  void beginMiniappBuildSuppression() {
    _miniappBuildSuppressionDepth++;
    _collapseIfExpandedForPassiveFlow();
    _miniappSuppressionSafetyTimer?.cancel();
    _miniappSuppressionSafetyTimer = Timer(const Duration(minutes: 15), () {
      if (_miniappBuildSuppressionDepth > 0) {
        _log.warning(
          'Miniapp build chat suppression safety timeout — releasing',
        );
        _miniappBuildSuppressionDepth = 0;
      }
      _miniappSuppressionSafetyTimer = null;
    });
  }

  void endMiniappBuildSuppression() {
    if (_miniappBuildSuppressionDepth > 0) {
      _miniappBuildSuppressionDepth--;
    }
    if (_miniappBuildSuppressionDepth == 0) {
      _miniappSuppressionSafetyTimer?.cancel();
      _miniappSuppressionSafetyTimer = null;
    }
  }

  /// Appends to the bubble stack without expanding chat or unread badges.
  void appendBackgroundChatMessage(String content, {bool isUser = false}) {
    addMessage(
      isUser
          ? ChatMessage.user(content: content)
          : ChatMessage.ai(content: content),
      suppressNotification: true,
    );
  }
}
