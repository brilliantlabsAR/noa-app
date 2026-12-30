part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Agent reply rows: reply slots, images and the reply placeholder.
mixin _ChatOverlayAgentReplyMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  @override
  int _indexOfLastUserMessage() {
    for (var i = state.messages.length - 1; i >= 0; i--) {
      if (state.messages[i].isUser) {
        return i;
      }
    }
    return -1;
  }

  @override
  bool _isInFlightAgentReplyMessage(ChatMessage message) {
    if (message.isUser) {
      return false;
    }
    if (_agentReplyPlaceholderId != null &&
        message.id == _agentReplyPlaceholderId) {
      return true;
    }
    final meta = message.metadata;
    return meta?[ChatConstants.agentReplyStreamingKey] == true ||
        meta?[ChatConstants.cinematicRevealKey] == true;
  }

  /// Last assistant row after the latest user message that represents an
  /// in-flight voice / lk.chat reply for the current turn.
  @override
  String? _inFlightAgentReplyAfterLastUser() {
    final slotIdx = _resolveAgentReplySlotIndex();
    if (slotIdx == null) {
      return null;
    }
    return state.messages[slotIdx].id;
  }

  /// Index of the assistant bubble for the current turn (after the last user msg).
  ///
  /// Prefers the tracked placeholder, then any in-flight assistant row for this turn.
  /// With no user message (Noa spoke first) the whole list is the turn.
  int? _resolveAgentReplySlotIndex() {
    final lastUserIdx = _indexOfLastUserMessage();

    final placeholderId = _agentReplyPlaceholderId;
    if (placeholderId != null) {
      final idx = state.messages.indexWhere((m) => m.id == placeholderId);
      if (idx > lastUserIdx) {
        return idx;
      }
    }

    for (var i = lastUserIdx + 1; i < state.messages.length; i++) {
      final message = state.messages[i];
      if (message.isUser) {
        break;
      }
      if (_isInFlightAgentReplyMessage(message)) {
        return i;
      }
    }
    return null;
  }

  /// Keeps a single assistant row after the latest user message for this turn.
  void _pruneExtraAgentRowsAfterLastUser({required String keepMessageId}) {
    final lastUserIdx = _indexOfLastUserMessage();
    if (lastUserIdx < 0) {
      return;
    }

    final filtered = <ChatMessage>[];
    var changed = false;
    for (var i = 0; i < state.messages.length; i++) {
      final message = state.messages[i];
      // Pictures Noa sent for this turn sit next to the reply; keep them.
      if (i > lastUserIdx &&
          !message.isUser &&
          !message.isImage &&
          message.id != keepMessageId) {
        changed = true;
        continue;
      }
      filtered.add(message);
    }
    if (changed) {
      state = state.copyWith(messages: filtered);
    }
  }

  /// Removes duplicate trailing thinking bubbles for the active turn.
  void _pruneOrphanAgentThinkingBubbles({String? keepMessageId}) {
    final lastUserIdx = _indexOfLastUserMessage();
    if (lastUserIdx < 0) {
      return;
    }

    final keepIds = <String>{};
    if (keepMessageId != null) {
      keepIds.add(keepMessageId);
    }
    if (_agentReplyPlaceholderId != null) {
      keepIds.add(_agentReplyPlaceholderId!);
    }

    // At most one empty thinking row may follow the latest user message.
    String? keptThinkingId;
    for (var i = lastUserIdx + 1; i < state.messages.length; i++) {
      final message = state.messages[i];
      if (message.isUser) {
        break;
      }
      if (message.isTyping != true || message.content.trim().isNotEmpty) {
        continue;
      }
      if (keepIds.contains(message.id)) {
        keptThinkingId = message.id;
        break;
      }
      keptThinkingId ??= message.id;
    }

    final filtered = <ChatMessage>[];
    var changed = false;
    for (var i = 0; i < state.messages.length; i++) {
      final message = state.messages[i];
      if (i <= lastUserIdx) {
        filtered.add(message);
        continue;
      }
      if (message.isUser) {
        filtered.add(message);
        continue;
      }
      final isEmptyThinking =
          message.isTyping == true && message.content.trim().isEmpty;
      if (isEmptyThinking && message.id != keptThinkingId) {
        changed = true;
        continue;
      }
      filtered.add(message);
    }
    if (!changed) {
      return;
    }
    state = state.copyWith(messages: filtered);
    if (_agentReplyPlaceholderId != null &&
        !_messageExists(_agentReplyPlaceholderId!)) {
      _agentReplyPlaceholderId = null;
    }
  }

  bool _messageExists(String messageId) {
    return state.messages.any((message) => message.id == messageId);
  }

  /// Passive LiveKit turn: append the final assistant message (no thinking/cinematic).
  void appendPassiveAgentReply(
    String content, {
    bool suppressNotification = false,
  }) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      return;
    }
    setTyping(false);
    cancelAgentReplyPlaceholder();
    settleLiveCinematicReply();
    addMessage(
      ChatMessage.ai(content: trimmed),
      suppressNotification: suppressNotification,
    );
  }

  /// A picture Noa sent for the current turn, under the turn's reply so it
  /// never pushes down the text being read (a reply row added later still
  /// goes above it). The same URL twice in one turn shows once.
  /// Returns the new row's id, or null when it was not added.
  /// [replaceTurnImage]: a newer picture for the same reply takes the place
  /// of the one already shown (search pictures: the latest wins).
  /// [pending]: still downloading — the row shows a placeholder until
  /// [markAgentImageReady].
  String? addAgentImage({
    required String url,
    String? caption,
    String? source,
    String? sourceUrl,
    String? title,
    int? width,
    int? height,
    bool replaceTurnImage = false,
    bool pending = false,
  }) {
    final lastUserIdx = _indexOfLastUserMessage();
    for (var i = lastUserIdx + 1; i < state.messages.length; i++) {
      if (state.messages[i].imageUrl == url) {
        return null;
      }
    }
    if (replaceTurnImage) {
      final kept = [
        for (var i = 0; i < state.messages.length; i++)
          if (i <= lastUserIdx || !state.messages[i].isImage) state.messages[i],
      ];
      if (kept.length != state.messages.length) {
        state = state.copyWith(messages: kept);
      }
    }
    final message = ChatMessage.image(
      url: url,
      caption: caption,
      source: source,
      sourceUrl: sourceUrl,
      title: title,
      width: width,
      height: height,
      pending: pending,
    );
    var updated = List<ChatMessage>.from(state.messages)..add(message);
    if (updated.length > _maxMessages) {
      updated = updated.sublist(updated.length - _maxMessages);
    }
    final expanded = state.state == ChatOverlayState.expanded;
    final suppress = suppressPassiveChatUi;
    state = state.copyWith(
      messages: updated,
      unreadCount: suppress || expanded
          ? state.unreadCount
          : state.unreadCount + 1,
      hasNewMessages: suppress ? state.hasNewMessages : !expanded,
    );
    _bubbleGate.onLiveMessage();
    if (state.state == ChatOverlayState.hidden) {
      ensureLocalCollapsedBubble();
    }
    _bumpChatOverlayStreamTick();
    return message.id;
  }

  /// The pending picture [id] downloaded: its row shows the picture.
  void markAgentImageReady(String id) {
    final idx = state.messages.indexWhere((m) => m.id == id);
    if (idx < 0) {
      return;
    }
    final message = state.messages[idx];
    final meta = Map<String, dynamic>.from(message.metadata ?? const {})
      ..remove(ChatMessage.imagePendingKey);
    final updated = List<ChatMessage>.from(state.messages)
      ..[idx] = message.copyWith(metadata: meta);
    state = state.copyWith(messages: updated);
    _bumpChatOverlayStreamTick();
  }

  /// Moves this turn's pictures below a reply row added after them.
  void _keepTurnImagesLast() {
    final lastUserIdx = _indexOfLastUserMessage();
    final turn = state.messages.sublist(lastUserIdx + 1);
    final images = [
      for (final m in turn)
        if (m.isImage) m,
    ];
    if (images.isEmpty || turn.last.isImage) {
      return;
    }
    state = state.copyWith(
      messages: [
        ...state.messages.take(lastUserIdx + 1),
        for (final m in turn)
          if (!m.isImage) m,
        ...images,
      ],
    );
  }

  /// Clears stale placeholder / cinematic state before a new agent reply.
  void prepareForInboundAgentVoiceReply() {
    settleLiveCinematicReply();
    setTyping(false);
    _agentReplyTurnFinalized = false;

    // Re-sync placeholder from an existing in-thread thinking row before pruning.
    if (_agentReplyPlaceholderId == null) {
      final adoptedId = _inFlightAgentReplyAfterLastUser();
      if (adoptedId != null) {
        final adopted = _messageById(adoptedId);
        if (adopted != null && adopted.isTyping == true) {
          _agentReplyPlaceholderId = adoptedId;
        }
      }
    }

    final placeholderId = _agentReplyPlaceholderId;
    if (placeholderId != null) {
      final message = _messageById(placeholderId);
      if (message != null && message.isTyping == true) {
        _pruneOrphanAgentThinkingBubbles(keepMessageId: placeholderId);
        return;
      }
      _agentReplyPlaceholderId = null;
    }

    final adopted = _inFlightAgentReplyAfterLastUser();
    if (adopted != null) {
      _agentReplyPlaceholderId = adopted;
      _pruneOrphanAgentThinkingBubbles(keepMessageId: adopted);
    } else {
      _pruneOrphanAgentThinkingBubbles();
    }
  }

  /// Agent reply slot — no thinking bubble; first lk.transcription chunk adds text.
  void beginAgentReplyPlaceholder({bool suppressNotification = false}) {
    setTyping(false);
    scrubAgentThinkingOrphans();
  }

  /// Replace the thinking placeholder with streamed or final assistant text.
  ///
  /// Always upserts a single assistant row after the latest user message so
  /// lk.transcription chunks update the same bubble (no duplicate AI rows).
  void replaceAgentReplyPlaceholder(
    String content, {
    bool suppressNotification = false,
    bool finalize = true,
    bool cinematic = false,
  }) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      return;
    }

    // Reply text arrived — drop tool_activity mask immediately (no stuck dots).
    ref.read(agentToolActivityProvider.notifier).clear();
    setTyping(false);

    Map<String, dynamic>? replyMetadata({
      required String messageId,
      Map<String, dynamic>? base,
      required bool finalizeReply,
    }) {
      final metadata = Map<String, dynamic>.from(base ?? {});
      if (!finalizeReply) {
        metadata[ChatConstants.agentReplyStreamingKey] = true;
      } else {
        metadata.remove(ChatConstants.agentReplyStreamingKey);
        metadata.remove(ChatConstants.cinematicRevealKey);
        metadata.remove(ChatConstants.cinematicRevealedCharsKey);
      }
      if (cinematic && isLiveCinematicMessage(messageId)) {
        metadata[ChatConstants.cinematicRevealKey] = true;
      }
      if (_pendingAgentVoiceUnavailableHint) {
        metadata[ChatConstants.agentReplyVoiceUnavailableKey] = true;
        _pendingAgentVoiceUnavailableHint = false;
      }
      return metadata.isEmpty ? null : metadata;
    }

    var slotIdx = _resolveAgentReplySlotIndex();
    final lastUserIdx = _indexOfLastUserMessage();
    if (lastUserIdx >= 0) {
      // Claim id synchronously so parallel first-chunk handlers share one row.
      _agentReplyPlaceholderId ??= generateUniqueId();
    }
    if (slotIdx == null && lastUserIdx >= 0) {
      final messageId = _agentReplyPlaceholderId!;
      if (!_messageExists(messageId)) {
        addMessage(
          ChatMessage(
            id: messageId,
            content: '',
            isUser: false,
            metadata: replyMetadata(messageId: messageId, finalizeReply: false),
            isTyping: false,
          ),
          suppressNotification: suppressNotification,
        );
        _keepTurnImagesLast();
      }
      slotIdx = _resolveAgentReplySlotIndex();
    }

    if (slotIdx != null) {
      final existing = state.messages[slotIdx];
      final existingLen = existing.content.trim().length;
      if (!finalize &&
          existing.isTyping != true &&
          existingLen > trimmed.length) {
        return;
      }
      if (!finalize &&
          _agentReplyTurnFinalized &&
          existing.isTyping != true &&
          existingLen > 0) {
        return;
      }
      final messageId = existing.id;
      if (cinematic) {
        _beginLiveCinematicSession(messageId);
      }
      final updated = existing.copyWith(
        content: trimmed,
        isTyping: false,
        // Empty map, not null: copyWith keeps the old metadata (and its
        // streaming flag) for null.
        metadata:
            replyMetadata(
              messageId: messageId,
              base: existing.metadata,
              finalizeReply: finalize,
            ) ??
            <String, dynamic>{},
      );
      final messages = List<ChatMessage>.from(state.messages)
        ..[slotIdx] = updated;
      state = state.copyWith(messages: messages);
      _agentReplyPlaceholderId = finalize ? null : messageId;
      if (finalize) {
        _agentReplyTurnFinalized = true;
      }
      _pruneOrphanAgentThinkingBubbles(keepMessageId: messageId);
      _pruneExtraAgentRowsAfterLastUser(keepMessageId: messageId);
      if (finalize) {
        if (cinematic) {
          settleLiveCinematicReply();
        }
        scrubAgentThinkingOrphans(keepMessageId: messageId);
      }
      _bumpChatOverlayStreamTick();
      return;
    }

    final msg = ChatMessage.ai(content: trimmed);
    if (cinematic) {
      _beginLiveCinematicSession(msg.id);
    }
    addMessage(
      msg.copyWith(
        metadata: replyMetadata(messageId: msg.id, finalizeReply: finalize),
        isTyping: false,
      ),
      suppressNotification: suppressNotification,
    );
    _keepTurnImagesLast();
    _agentReplyPlaceholderId = finalize ? null : msg.id;
    if (finalize) {
      _agentReplyTurnFinalized = true;
    }
    _pruneOrphanAgentThinkingBubbles(keepMessageId: msg.id);
    if (finalize) {
      if (cinematic) {
        settleLiveCinematicReply();
      }
      scrubAgentThinkingOrphans(keepMessageId: msg.id);
    }
    _bumpChatOverlayStreamTick();
  }

  /// Drop an empty thinking placeholder when the agent turn is cancelled.
  @override
  void cancelAgentReplyPlaceholder() {
    settleLiveCinematicReply();
    final placeholderId = _agentReplyPlaceholderId;
    _agentReplyPlaceholderId = null;
    if (placeholderId != null) {
      final idx = state.messages.indexWhere((m) => m.id == placeholderId);
      if (idx >= 0) {
        final msg = state.messages[idx];
        if (msg.isTyping == true || msg.content.trim().isEmpty) {
          removeMessage(placeholderId);
        }
      }
    }
    scrubAgentThinkingOrphans();
  }

  /// Mark latest agent reply voice-unavailable, or arm pending if no bubble yet.
  void markLatestAgentReplyVoiceUnavailable() {
    for (var i = state.messages.length - 1; i >= 0; i--) {
      final message = state.messages[i];
      if (message.isUser || message.isImage) {
        continue;
      }
      if (message.content.trim().isEmpty && message.isTyping == true) {
        continue;
      }
      final meta = Map<String, dynamic>.from(message.metadata ?? const {});
      if (meta[ChatConstants.agentReplyVoiceUnavailableKey] == true) {
        return;
      }
      meta[ChatConstants.agentReplyVoiceUnavailableKey] = true;
      final updated = List<ChatMessage>.from(state.messages);
      updated[i] = message.copyWith(metadata: meta);
      state = state.copyWith(messages: updated);
      _bumpChatOverlayStreamTick();
      return;
    }
    _pendingAgentVoiceUnavailableHint = true;
  }

  /// Arms voice-unavailable for the next agent reply (no bubble yet).
  void armPendingAgentVoiceUnavailableHint() {
    _pendingAgentVoiceUnavailableHint = true;
  }

  /// Clears a pending latch when spoken audio actually starts.
  void clearPendingAgentVoiceUnavailableHint() {
    _pendingAgentVoiceUnavailableHint = false;
  }
}
