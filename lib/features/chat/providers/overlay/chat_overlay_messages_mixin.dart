part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Adding, updating and clearing chat messages and captured speech.
mixin _ChatOverlayMessagesMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  /// Two paths can land the same spoken turn (the same words, a few hundred
  /// ms apart) and drew two identical user bubbles over one reply. Same
  /// words as the newest user row, with only empty thinking rows after it,
  /// within [_repeatedUserRowWindow]: the same turn. Nobody can say the
  /// sentence again and have it transcribed that fast, so a real repeat is
  /// never dropped.
  static const Duration _repeatedUserRowWindow = Duration(seconds: 3);

  bool _repeatsLastUserRow(ChatMessage message) {
    final text = message.content.trim();
    if (text.isEmpty) {
      return false;
    }
    for (var i = state.messages.length - 1; i >= 0; i--) {
      final row = state.messages[i];
      if (!row.isUser) {
        if (row.isTyping == true && row.content.trim().isEmpty) {
          continue;
        }
        return false;
      }
      return row.content.trim() == text &&
          _sameCaptureSpeaker(row, message) &&
          message.timestamp.difference(row.timestamp).abs() <=
              _repeatedUserRowWindow;
    }
    return false;
  }

  /// Two people in a note can say the same words in a row.
  bool _sameCaptureSpeaker(ChatMessage a, ChatMessage b) =>
      a.metadata?[ChatConstants.captureSpeakerKey] ==
      b.metadata?[ChatConstants.captureSpeakerKey];

  @override
  void addMessage(ChatMessage message, {bool suppressNotification = false}) {
    // A Noa turn (typed or spoken) after a note resets the context: note
    // rows leave the list. Not while capturing — live capture rows are user
    // rows too.
    if (message.isUser &&
        !(message.metadata?.containsKey(ChatConstants.captureSpeakerKey) ??
            false) &&
        !ref.read(isNoteTakingActiveProvider) &&
        hasCaptureTranscript) {
      clearForNoteTakingTransition();
    }
    if (state.messages.isNotEmpty) {
      final last = state.messages.last;
      final incomingEmptyThinking =
          !message.isUser &&
          message.isTyping == true &&
          message.content.trim().isEmpty;
      final lastEmptyThinking =
          !last.isUser && last.isTyping == true && last.content.trim().isEmpty;
      if (incomingEmptyThinking && lastEmptyThinking) {
        _agentReplyPlaceholderId ??= last.id;
        return;
      }
      final isDuplicateAssistantPlaceholder =
          !message.isUser &&
          !last.isUser &&
          (message.isTyping == true || last.isTyping == true);
      if (!isDuplicateAssistantPlaceholder &&
          last.content == message.content &&
          last.isUser == message.isUser &&
          _sameCaptureSpeaker(last, message)) {
        return;
      }
    }
    if (message.isUser && _repeatsLastUserRow(message)) {
      return;
    }
    if (message.isUser) {
      settleLiveCinematicReply();
    }
    final passiveSuppress = suppressPassiveChatUi && !message.isUser;
    final effectiveSuppress = suppressNotification || passiveSuppress;

    var updatedMessages = List<ChatMessage>.from(state.messages);
    updatedMessages.add(message);
    if (updatedMessages.length > _maxMessages) {
      updatedMessages = updatedMessages.sublist(
        updatedMessages.length - _maxMessages,
      );
    }
    final isUserMessage = message.isUser;
    state = state.copyWith(
      messages: updatedMessages,
      unreadCount:
          effectiveSuppress ||
              state.state == ChatOverlayState.expanded ||
              isUserMessage
          ? state.unreadCount
          : state.unreadCount + 1,
      hasNewMessages: effectiveSuppress
          ? state.hasNewMessages
          : (!isUserMessage && state.state != ChatOverlayState.expanded),
    );
    _bubbleGate.onLiveMessage();
    if (isUserMessage) {
      _closedUntilNextUserTurn = false;
    }
    // User send expands chat on map only (never MiniApp), unless suppressed.
    if (isUserMessage &&
        !_autoRevealSuppressedThisSession &&
        _isOnMapHomeSurface()) {
      _ensureMapChromeForChat();
      if (state.state == ChatOverlayState.hidden ||
          state.state == ChatOverlayState.collapsed) {
        expandOverlay(userInitiated: true);
      }
    } else if (!isUserMessage && state.state == ChatOverlayState.hidden) {
      // Agent turn landed with no bubble on screen: reveal the collapsed one.
      ensureLocalCollapsedBubble();
    }
  }

  /// The user's words for a turn Noa is already answering: goes above the
  /// reply still being written, or at the end when no reply text came yet.
  void addLateUserMessage(ChatMessage message) {
    final replyId = _inFlightAgentReplyAfterLastUser();
    if (replyId == null) {
      onUserTurnStarted();
      addMessage(message);
      return;
    }
    addMessage(message);
    final messages = List<ChatMessage>.from(state.messages);
    final replyIdx = messages.indexWhere((m) => m.id == replyId);
    if (replyIdx < 0 || messages.last.id != message.id) {
      return;
    }
    messages.insert(replyIdx, messages.removeLast());
    state = state.copyWith(messages: messages);
    _bumpChatOverlayStreamTick();
  }

  /// fullOnDevice "Capturing for memory": one committed speaker turn. Rendered
  /// as a user-styled row carrying [ChatConstants.captureSpeakerKey] so the
  /// agent-reply machinery never treats it as a Noa turn.
  ///
  /// With [liveId] (streamed clip) the first turn replaces the clip's live
  /// row in place and later turns of the same clip sit right after it, so a
  /// newer clip that is already streaming keeps its position below.
  void addCapturedSpeechTurn({
    required String speakerName,
    required String text,
    String? liveId,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final message = ChatMessage(
      content: trimmed,
      isUser: true,
      metadata: {ChatConstants.captureSpeakerKey: speakerName},
    );
    final anchorId = liveId == null ? null : _captureLiveMessageIds[liveId];
    final idx = anchorId == null
        ? -1
        : state.messages.indexWhere((m) => m.id == anchorId);
    if (liveId == null || idx < 0) {
      addMessage(message, suppressNotification: true);
      if (liveId != null) {
        _captureLiveMessageIds[liveId] = message.id;
        _captureLiveCommitted.add(liveId);
      }
      return;
    }
    final updated = List<ChatMessage>.from(state.messages);
    if (_captureLiveCommitted.add(liveId)) {
      updated[idx] = message;
    } else {
      updated.insert(idx + 1, message);
    }
    _captureLiveMessageIds[liveId] = message.id;
    state = state.copyWith(messages: updated);
  }

  /// Streamed capture clip: paint Whisper's running text into the clip's
  /// live row (created on first text). The row carries the streaming flag, so
  /// it renders as a transcribing user bubble until the clip commits.
  /// [speakerName] when the speaker is known before the words are final.
  void updateCapturedSpeechLive(
    String liveId,
    String text, {
    String? speakerName,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _captureLiveCommitted.contains(liveId)) {
      return;
    }
    final existingId = _captureLiveMessageIds[liveId];
    final idx = existingId == null
        ? -1
        : state.messages.indexWhere((m) => m.id == existingId);
    final metadata = <String, dynamic>{
      ChatConstants.userTranscriptStreamingKey: true,
      ChatConstants.captureSpeakerKey: ?speakerName,
    };
    if (idx < 0) {
      final message = ChatMessage(
        content: trimmed,
        isUser: true,
        metadata: metadata,
      );
      _captureLiveMessageIds[liveId] = message.id;
      addMessage(message, suppressNotification: true);
      return;
    }
    final existing = state.messages[idx];
    if (existing.content == trimmed &&
        existing.metadata?[ChatConstants.captureSpeakerKey] == speakerName) {
      return;
    }
    final updated = List<ChatMessage>.from(state.messages);
    updated[idx] = existing.copyWith(content: trimmed, metadata: metadata);
    state = state.copyWith(messages: updated);
    _bumpChatOverlayStreamTick();
  }

  /// The clip is done publishing (or was abandoned): drop a live row no turn
  /// replaced (empty or discarded clip) and forget the clip.
  void endCapturedSpeechLive(String liveId) {
    final messageId = _captureLiveMessageIds.remove(liveId);
    final committed = _captureLiveCommitted.remove(liveId);
    if (messageId != null && !committed) {
      removeMessage(messageId);
    }
  }

  /// A speaker of the open note got their real name after their first rows
  /// were drawn.
  void renameCapturedSpeaker(String from, String to) {
    final updated = [
      for (final m in state.messages)
        m.metadata?[ChatConstants.captureSpeakerKey] == from
            ? m.copyWith(
                metadata: {...?m.metadata, ChatConstants.captureSpeakerKey: to},
              )
            : m,
    ];
    state = state.copyWith(messages: updated);
    _bumpChatOverlayStreamTick();
  }

  /// True while the list holds a memory-capture transcript (in memory only).
  bool get hasCaptureTranscript => state.messages.any(
    // The key marks a capture row even when the speaker is unknown (null).
    (m) => m.metadata?.containsKey(ChatConstants.captureSpeakerKey) ?? false,
  );

  /// "Live transcripts" tap: reopens the transcript that is still live (a
  /// note being captured, or the current Noa conversation).
  void openLiveNotes() {
    reopenTranscript();
  }

  /// Reopens the kept transcript (capture or Noa) from a user tap.
  void reopenTranscript() {
    if (state.messages.isEmpty) {
      return;
    }
    _autoRevealSuppressedThisSession = false;
    _closedUntilNextUserTurn = false;
    _ensureMapChromeForChat();
    _bubbleGate.onLiveMessage();
    if (state.state == ChatOverlayState.hidden) {
      showOverlayExpanded();
    } else if (state.state == ChatOverlayState.collapsed) {
      expandOverlay(userInitiated: true);
    }
  }

  /// Note-taking start or end: the transcript surface replaces the Noa
  /// conversation and vice versa, so the list is cleared both ways.
  void clearForNoteTakingTransition() {
    // The last capture row may have just started expanding the list
    // (transitioning → expanded 50 ms later): close that too, or the header X
    // stays over an empty transcript.
    final opening =
        state.state == ChatOverlayState.expanded ||
        state.state == ChatOverlayState.transitioning;
    if (state.messages.isEmpty && !opening) {
      return;
    }
    if (state.messages.isNotEmpty) {
      clearMessages();
    }
    if (opening) {
      collapseOverlay();
    }
    if (state.state == ChatOverlayState.collapsed && !_needsNonChatBubble()) {
      resetVisibility();
    }
  }

  void clearMessages() {
    _agentReplyPlaceholderId = null;
    _captureLiveMessageIds.clear();
    _captureLiveCommitted.clear();
    _bubbleGate.onDismissed();
    state = state.copyWith(
      messages: [],
      unreadCount: 0,
      currentSession: null,
      hasNewMessages: false,
    );
  }

  @override
  void setTyping(bool isTyping) {
    if (isTyping && !isChatListExpanded) {
      return;
    }
    state = state.copyWith(isTyping: isTyping);
  }

  void setSession(String? session) {
    state = state.copyWith(currentSession: session);
  }

  void updateMessages(List<ChatMessage> messages) {
    if (messages.length > state.messages.length) {
      _bubbleGate.onLiveMessage();
    }
    state = state.copyWith(messages: messages);
    // Streaming STT upserts must rebuild OverlayPortal children.
    _bumpChatOverlayStreamTick();
  }

  @override
  void removeMessage(String id) {
    final updated = state.messages.where((m) => m.id != id).toList();
    state = state.copyWith(messages: updated);
  }

  @override
  void markMessagesAsRead() {
    if (state.state == ChatOverlayState.expanded) {
      state = state.copyWith(unreadCount: 0, hasNewMessages: false);
    }
  }

  ChatMessage? get latestMessage =>
      state.messages.isNotEmpty ? state.messages.last : null;

  bool get shouldShowBadge => state.unreadCount > 0 || state.hasNewMessages;

  bool get isVisible => state.state != ChatOverlayState.hidden;

  bool get isInConversation => state.messages.isNotEmpty;
}
