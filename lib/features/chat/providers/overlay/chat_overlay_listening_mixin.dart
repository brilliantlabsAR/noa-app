part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// The user's turn and the on-device listening row.
mixin _ChatOverlayListeningMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  /// Clears stale reply / cinematic state when the user starts a new turn.
  @override
  void onUserTurnStarted() {
    settleLiveCinematicReply();
    setTyping(false);
    _agentReplyPlaceholderId = null;
    _agentReplyTurnFinalized = false;
    scrubAgentThinkingOrphans();
  }

  /// fullOnDevice Listening… while Whisper runs (no live Soniox words).
  void beginOnDeviceUserListening() {
    if (suppressPassiveChatUi) {
      return;
    }
    // Skip empty Listening… while agent owns the turn (barge re-enters via userSpeaking).
    if (_agentOwnsTurnForListeningUi()) {
      return;
    }
    final openId = _onDeviceListeningMessageId;
    if (openId != null) {
      final existing = _messageById(openId);
      if (existing != null &&
          existing.isUser &&
          existing.metadata?[ChatConstants.userTranscriptStreamingKey] ==
              true) {
        ensureSurfaceForLiveKitTurn();
        return;
      }
      _onDeviceListeningMessageId = null;
    }

    // Reuse the last empty streaming user row if a prior cancel left it open.
    if (state.messages.isNotEmpty) {
      final last = state.messages.last;
      if (last.isUser &&
          last.content.trim().isEmpty &&
          last.metadata?[ChatConstants.userTranscriptStreamingKey] == true) {
        _onDeviceListeningMessageId = last.id;
        ensureSurfaceForLiveKitTurn();
        return;
      }
    }

    ensureSurfaceForLiveKitTurn();
    onUserTurnStarted();
    final message = ChatMessage(
      content: '',
      isUser: true,
      metadata: const {ChatConstants.userTranscriptStreamingKey: true},
    );
    _onDeviceListeningMessageId = message.id;
    addMessage(message);
  }

  /// Paint an interim speculative Whisper result into the open Listening… bubble.
  ///
  /// Keeps [ChatConstants.userTranscriptStreamingKey] = true so the bubble
  /// is still editable by [finalizeOnDeviceUserListening] / [cancelOnDeviceUserListening].
  /// Once [text] is non-empty the overlay stops rendering the dots+label pill
  /// and shows a real blue bubble instead — no widget changes required.
  ///
  /// Never shrinks an already-visible transcript (guards against a shorter
  /// speculative pass overwriting a longer previous one).
  ///
  /// Paints only a live row (user + streaming flag). A stale id — the row was
  /// finalized or replaced — falls back to the newest live row, the same rule
  /// [finalizeOnDeviceUserListening] uses, so interim text never lands in a
  /// finished bubble while the visible Listening… row stays empty.
  ///
  /// Returns `painted`, `unchanged` (text not longer) or `no-row`.
  String updateOnDeviceUserListeningInterim(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return 'unchanged';
    }
    bool isLive(ChatMessage m) =>
        m.isUser &&
        m.metadata?[ChatConstants.userTranscriptStreamingKey] == true;
    var idx = -1;
    final openId = _onDeviceListeningMessageId;
    if (openId != null) {
      idx = state.messages.indexWhere((m) => m.id == openId && isLive(m));
    }
    if (idx < 0) {
      idx = state.messages.lastIndexWhere(isLive);
      _onDeviceListeningMessageId = idx < 0 ? null : state.messages[idx].id;
    }
    if (idx < 0) {
      return 'no-row';
    }
    final existing = state.messages[idx];
    // Never replace a longer existing interim with a shorter one.
    if (existing.content.trim().length >= trimmed.length) {
      return 'unchanged';
    }
    final updated = List<ChatMessage>.from(state.messages);
    // Keep userTranscriptStreamingKey=true — bubble is still in-flight.
    updated[idx] = existing.copyWith(content: trimmed);
    state = state.copyWith(messages: updated);
    // ChatMessage == is id-only, so a content-only edit leaves state "equal"
    // and Riverpod skips the notify — the tick forces the repaint.
    _bumpChatOverlayStreamTick();
    return 'painted';
  }

  /// Replace Listening… with final Whisper/typed text. True if a bubble updated.
  bool finalizeOnDeviceUserListening(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      cancelOnDeviceUserListening();
      return false;
    }

    final openId = _onDeviceListeningMessageId;
    ChatMessage? target;
    if (openId != null) {
      target = _messageById(openId);
      if (target == null || !target.isUser) {
        target = null;
        _onDeviceListeningMessageId = null;
      }
    }
    if (target == null && state.messages.isNotEmpty) {
      final last = state.messages.last;
      if (last.isUser &&
          last.metadata?[ChatConstants.userTranscriptStreamingKey] == true) {
        target = last;
      }
    }
    if (target == null) {
      return false;
    }

    final clearedMeta = Map<String, dynamic>.from(target.metadata ?? const {});
    clearedMeta.remove(ChatConstants.userTranscriptStreamingKey);
    final updated = List<ChatMessage>.from(state.messages);
    final idx = updated.indexWhere((m) => m.id == target!.id);
    if (idx < 0) {
      _onDeviceListeningMessageId = null;
      return false;
    }
    updated[idx] = target.copyWith(
      content: trimmed,
      // Non-null map required — null would keep Listening… via copyWith.
      metadata: clearedMeta,
    );
    state = state.copyWith(messages: updated);
    _bumpChatOverlayStreamTick();
    _onDeviceListeningMessageId = null;
    return true;
  }

  /// True while agent owns the turn (no empty Listening… on the right).
  bool _agentOwnsTurnForListeningUi() {
    final phase = ref.read(conversationCoordinatorProvider);
    if (phase == ConversationPhase.awaitingAgent) {
      return true;
    }
    // Left-side latency mask ("Noa is thinking…" / tool label) is visible.
    return ref.read(agentToolActivityProvider) != null;
  }

  /// Drop the Listening… row only if it is still empty (no Whisper text yet).
  void cancelEmptyOnDeviceUserListening() {
    final openId = _onDeviceListeningMessageId;
    if (openId == null) {
      return;
    }
    final existing = _messageById(openId);
    if (existing == null) {
      _onDeviceListeningMessageId = null;
      return;
    }
    if (existing.content.trim().isNotEmpty) {
      return;
    }
    cancelOnDeviceUserListening();
  }

  /// Remove the live Listening… row even when it has text: the turn was
  /// abandoned and nothing reached LiveKit, so it must not look sent.
  void discardOnDeviceUserListening({required String reason}) {
    final openId = _onDeviceListeningMessageId;
    _onDeviceListeningMessageId = null;
    final captureIds = _captureLiveMessageIds.values.toSet();
    final removed = state.messages
        .where(
          (m) =>
              m.isUser &&
              !captureIds.contains(m.id) &&
              (m.id == openId ||
                  m.metadata?[ChatConstants.userTranscriptStreamingKey] ==
                      true),
        )
        .toList();
    if (removed.isEmpty) {
      return;
    }
    for (final m in removed) {
      if (m.content.trim().isNotEmpty) {
        _log.info(
          '[STT] Unsent live bubble removed ($reason): "${m.content.trim()}"',
        );
      }
      removeMessage(m.id);
    }
  }

  /// Drop the empty Listening… bubble (short speech / cancel / session end).
  void cancelOnDeviceUserListening() {
    final openId = _onDeviceListeningMessageId;
    _onDeviceListeningMessageId = null;
    if (openId == null) {
      // Lost id: scrub every empty Listening… row, not just the tail — a row
      // appended after it would otherwise pin it forever.
      final kept = state.messages
          .where(
            (m) =>
                !(m.isUser &&
                    m.content.trim().isEmpty &&
                    m.metadata?[ChatConstants.userTranscriptStreamingKey] ==
                        true),
          )
          .toList();
      if (kept.length != state.messages.length) {
        state = state.copyWith(messages: kept);
      }
      return;
    }
    final existing = _messageById(openId);
    if (existing == null) {
      return;
    }
    if (existing.content.trim().isEmpty) {
      removeMessage(openId);
      return;
    }
    final clearedMeta = Map<String, dynamic>.from(
      existing.metadata ?? const {},
    );
    clearedMeta.remove(ChatConstants.userTranscriptStreamingKey);
    final updated = List<ChatMessage>.from(state.messages);
    final idx = updated.indexWhere((m) => m.id == openId);
    if (idx < 0) {
      return;
    }
    updated[idx] = existing.copyWith(metadata: clearedMeta);
    state = state.copyWith(messages: updated);
    _bumpChatOverlayStreamTick();
  }
}
