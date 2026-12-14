part of '../livekit_controller.dart';

// =============================================================================
// Chat Handler — the conversation text-send path:
//
//   sendChatText    → Normal conversation (home bar, retro chat, VAS STT).
//                     Ensures the server is in conversing BEFORE the text
//                     arrives, preventing the ~10-second processing delay.
// =============================================================================

mixin _LiveKitChatHandler on _$LiveKitController {
  // ── Abstract cross-mixin dependencies ─────────────────────────────────────
  // Fields owned by _LiveKitRoomManager
  Room? get _room;
  bool get isSoftRejoinPending;

  // Fields owned by _LiveKitTranscriptionHandler
  Timer? get _chatTypingTimeoutTimer;
  set _chatTypingTimeoutTimer(Timer? v);
  set _lastInputWasVoice(bool v);
  void _onUserChatTextSent({required bool isVoice});
  // ignore: unused_element  // read in _LiveKitRoomManager cross-mixin
  DateTime? get _textQueuedAt;
  set _textQueuedAt(DateTime? v);

  // Methods owned by _LiveKitTranscriptionHandler
  void _appendTranscriptionChunk({
    required String from,
    required String text,
    bool flushToOverlay = true,
  });

  // Methods owned by the main LiveKitController
  Future<void> toggleConversing();

  Future<void> enterConversingPhase({bool forTypedText = false});

  // ===========================================================================
  // In-flight query — resent once after a LiveKit reconnect
  // ===========================================================================

  final PendingChatResend _pendingChatResend = PendingChatResend();
  Timer? _pendingChatExpiryTimer;
  bool _chatResendInFlight = false;

  /// A spoken turn held while the room rejoins waits this long, then stops
  /// auto-resending and offers Resend: the user is waiting on a reply and
  /// must not read the drop as latency.
  static const Duration _voiceHoldMaxWait = Duration(seconds: 10);
  static const String _voiceHoldStatus = 'Reconnecting…';
  Timer? _voiceHoldTimer;

  /// Disconnect cue played for a held message; the connect cue owes once.
  bool _dropCuePlayed = false;

  void _playDropCueOnce() {
    if (_dropCuePlayed) {
      return;
    }
    _dropCuePlayed = true;
    ref.read(bleConnectionSoundServiceProvider).playDisconnected();
  }

  void _startVoiceHold(String text) {
    _voiceHoldTimer?.cancel();
    ref
        .read(userSendStatusProvider.notifier)
        .markConnecting(text, isVoice: true);
    _voiceHoldTimer = Timer(_voiceHoldMaxWait, _onVoiceHoldExpired);
    showAppToast(_voiceHoldStatus, duration: const Duration(seconds: 4));
    unawaited(
      ref
          .read(displayControllerProvider.notifier)
          .showStatusHint(_voiceHoldStatus),
    );
  }

  void _cancelVoiceHold() {
    _voiceHoldTimer?.cancel();
    _voiceHoldTimer = null;
  }

  void _onVoiceHoldExpired() {
    _voiceHoldTimer = null;
    if (!ref.mounted || _isConnectedToRoom()) {
      return;
    }
    final query = _pendingChatResend.peekForResend(DateTime.now());
    if (query == null || !query.isVoice) {
      return;
    }
    _log.warning(
      '[CHAT] Voice turn held ${_voiceHoldMaxWait.inSeconds}s — room still '
      'down, offering Resend',
    );
    _clearPendingChatResend(reason: 'voice_hold_expired');
    ref
        .read(userSendStatusProvider.notifier)
        .markFailed(query.text, isVoice: true);
    _chatTypingTimeoutTimer?.cancel();
    ref.read(chatOverlayNotifierProvider.notifier).clearInFlightAgentReplyUi();
    if (isSoftRejoinPending) {
      // A rejoin is still in flight (slow token, deferred by model load):
      // offer Resend, but do not announce a disconnect that is not final.
      _log.info('[CHAT] Voice hold expired while rejoining — Resend only');
      return;
    }
    unawaited(
      ref
          .read(displayControllerProvider.notifier)
          .sendRasterizedText('Noa Disconnected'),
    );
    unawaited(
      ref
          .read(agentRpcClientProvider.notifier)
          .deliverUserFacingMessage(
            InteractionConstants.agentConnectionUnavailableTts,
            dedupeKey: 'voice_hold_expired',
          ),
    );
  }

  void _notePendingChat(String text, {required bool isVoice}) {
    _pendingChatResend.note(text, isVoice: isVoice, now: DateTime.now());
    _pendingChatExpiryTimer?.cancel();
    _pendingChatExpiryTimer = Timer(
      PendingChatResend.maxAge,
      _onPendingChatExpired,
    );
  }

  /// `lk.agent.state=thinking` — the agent has the query that was just sent.
  // ignore: unused_element  // called from other mixins of this library
  void _notePendingChatAgentAck() {
    _pendingChatResend.noteAgentAck();
  }

  /// Real room drop (not a silent media heal): a delivered query may now be
  /// resent after the rejoin.
  // ignore: unused_element  // called from other mixins of this library
  void _notePendingChatRoomDropped() {
    _pendingChatResend.noteRoomDropped();
  }

  /// Agent reply text arrived — see [PendingChatResend.clearOnAgentReply].
  // ignore: unused_element  // called from other mixins of this library
  void _clearPendingChatOnAgentReply() {
    if (_pendingChatResend.clearOnAgentReply()) {
      _log.fine('[CHAT] Pending query cleared (agent reply)');
      _pendingChatExpiryTimer?.cancel();
      _pendingChatExpiryTimer = null;
    }
  }

  /// A resend must never add a second user bubble, even when another row was
  /// appended after the original one.
  bool _recentUserBubbleHas(String trimmedText) {
    if (!ref.mounted) {
      return false;
    }
    final messages = ref.read(chatOverlayNotifierProvider).messages;
    final start = messages.length > 3 ? messages.length - 3 : 0;
    for (var i = messages.length - 1; i >= start; i--) {
      final message = messages[i];
      if (message.isUser && message.content.trim() == trimmedText) {
        return true;
      }
    }
    return false;
  }

  /// User left, or the agent refused the turn.
  // ignore: unused_element  // called from other mixins of this library
  void _clearPendingChatResend({required String reason}) {
    _cancelVoiceHold();
    _dropCuePlayed = false;
    if (!_pendingChatResend.hasPending) {
      return;
    }
    _log.fine('[CHAT] Pending query cleared ($reason)');
    _pendingChatResend.clear();
    _pendingChatExpiryTimer?.cancel();
    _pendingChatExpiryTimer = null;
  }

  /// No reply within [PendingChatResend.maxAge]. With the room still down, or
  /// a query the agent never acked (held text, or a resend blocked by an
  /// overlay), the reply can never come — end the "thinking" UI.
  void _onPendingChatExpired() {
    _pendingChatExpiryTimer = null;
    if (!_pendingChatResend.hasPending) {
      return;
    }
    final agentAcked = _pendingChatResend.agentAcked;
    final query = _pendingChatResend.query;
    _pendingChatResend.clear();
    if (!ref.mounted || (_isConnectedToRoom() && agentAcked)) {
      return;
    }
    if (query != null && !agentAcked) {
      ref
          .read(userSendStatusProvider.notifier)
          .markFailed(query.text, isVoice: query.isVoice);
    }
    _log.warning(
      '[CHAT] Pending query expired without a reply '
      '(acked=$agentAcked) — clearing thinking UI',
    );
    _chatTypingTimeoutTimer?.cancel();
    ref.read(chatOverlayNotifierProvider.notifier).clearInFlightAgentReplyUi();
  }

  /// Room (and agent session) is usable again: send the unanswered query once.
  // ignore: unused_element  // called from other mixins of this library
  Future<void> _resendPendingChatIfAny({required String reason}) async {
    if (_chatResendInFlight ||
        !ref.mounted ||
        state.manuallyDisconnected ||
        !_isConnectedToRoom()) {
      return;
    }
    _cancelVoiceHold();
    if (_dropCuePlayed) {
      _dropCuePlayed = false;
      ref.read(bleConnectionSoundServiceProvider).playConnected();
    }
    final query = _pendingChatResend.peekForResend(DateTime.now());
    if (query == null) {
      return;
    }
    _chatResendInFlight = true;
    _log.info(
      '[CHAT] Resending in-flight query after reconnect '
      '($reason, isVoice=${query.isVoice})',
    );
    try {
      await sendChatText(query.text, isVoice: query.isVoice, isResend: true);
    } finally {
      _chatResendInFlight = false;
    }
  }

  // ===========================================================================
  // Private helpers (shared by both paths)
  // ===========================================================================

  bool _isConnectedToRoom() =>
      _room != null &&
      _room!.connectionState == ConnectionState.connected &&
      _room!.localParticipant != null;

  /// Adds the user message to the overlay and arms the typing-indicator safety
  /// timer (clears "typing…" if the agent never responds).
  void _installTypingIndicator(String trimmedText, {bool isVoice = false}) {
    if (!ref.mounted) {
      return;
    }
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    final existing = ref.read(chatOverlayNotifierProvider).messages;
    if (existing.isNotEmpty) {
      final last = existing.last;
      if (last.isUser && last.content.trim() == trimmedText) {
        // Still clear Listening… if a prior fullOnDevice placeholder stuck.
        overlay.finalizeOnDeviceUserListening(trimmedText);
        return;
      }
    }
    // fullOnDevice: fill the empty Listening… bubble instead of a second row.
    if (overlay.finalizeOnDeviceUserListening(trimmedText)) {
      if (!overlay.isChatListExpanded) {
        return;
      }
      if (!VasCapability.isSupported()) {
        overlay.setTyping(true);
        _chatTypingTimeoutTimer?.cancel();
        _chatTypingTimeoutTimer = Timer(LiveKitConfig.chatTypingTimeout, () {
          if (ref.mounted) {
            ref
                .read(chatOverlayNotifierProvider.notifier)
                .clearInFlightAgentReplyUi();
          }
        });
      }
      return;
    }
    // If we failed to finalize the placeholder (e.g. it is stale/empty),
    // remove it so we don't create a second blue user bubble.
    overlay.cancelEmptyOnDeviceUserListening();
    overlay.ensureSurfaceForLiveKitTurn();
    overlay.onUserTurnStarted();
    overlay.addMessage(overlaychat.ChatMessage.user(content: trimmedText));
    if (!overlay.isChatListExpanded) {
      return;
    }
    // VAS uses beginAgentReplyPlaceholder on lk.agent.state=thinking — a second
    // global typing row stacks a duplicate thinking bubble.
    if (!VasCapability.isSupported()) {
      overlay.setTyping(true);
      _chatTypingTimeoutTimer?.cancel();
      _chatTypingTimeoutTimer = Timer(LiveKitConfig.chatTypingTimeout, () {
        if (ref.mounted) {
          ref
              .read(chatOverlayNotifierProvider.notifier)
              .clearInFlightAgentReplyUi();
        }
      });
    }
  }

  /// Sets the output mode (cloud path only, fire-and-forget) then publishes the
  /// text message to the LiveKit room.
  Future<void> _deliverText(String trimmedText, {required bool isVoice}) async {
    if (state.voiceSessionMode == VoiceSessionMode.fullOnDevice) {
      _log.info('[CHAT] VAS — output mode → text (isVoice=$isVoice)');
      ref
          .read(agentRpcClientProvider.notifier)
          .setOutputMode(AgentOutputMode.text)
          .ignore();
    } else {
      final AgentOutputMode resolvedMode;
      if (isVoice) {
        final route = ref.read(audioOutputProvider);
        resolvedMode = LiveKitConfig.isHaloBleAudioRoute(route)
            ? LiveKitConfig.agentAudioOutputMode
            : AgentOutputMode.audioWebRtc;
      } else {
        resolvedMode = AgentOutputMode.text;
      }
      _log.info(
        '[CHAT] Output mode → ${resolvedMode.value} (isVoice=$isVoice)',
      );
      ref
          .read(agentRpcClientProvider.notifier)
          .setOutputMode(resolvedMode)
          .ignore();
    }

    // Stamp dispatch at the actual publish, not at sendChatText entry. Anything
    // before this (attention ensure, transport wait) is ours and belongs in the
    // dispatch row — folding it into cloud TTFT would blame the agent for time
    // we spent locally.
    // Voice turns were opened at speech onset; typed turns in sendChatText.
    // A turn-less caller (overlay text) is a no-op inside the tracker.
    ref.read(voiceTurnLatencyTrackerProvider.notifier).recordChatDispatched();

    // Dev Tools GLiNEREL: an ID on the turn, so its tags can follow in a
    // `user_nlp` batch (server NLP contract, §9). None otherwise: sent as today.
    final nlpId =
        state.voiceSessionMode == VoiceSessionMode.fullOnDevice &&
            GlinerelConversationWire.batching
        ? GlinerelConversationWire.newId()
        : null;
    await _room!.localParticipant!.sendText(
      trimmedText,
      options: SendTextOptions(
        topic: LiveKitConfig.chatTopic,
        compress: false,
        attributes: nlpId == null
            ? const {}
            : GlinerelConversationWire.chatAttributes(nlpId),
      ),
    );
    if (kDebugMode) {
      _log.info('[CHAT] Sent: "$trimmedText"');
    }
    if (nlpId != null) {
      ref
          .read(glinerelConversingProbeProvider)
          .onTurn(trimmedText, GlinerelSource.conversingUser, messageId: nlpId);
    }
    _appendTranscriptionChunk(
      from: 'user',
      text: trimmedText,
      flushToOverlay: false,
    );
  }

  void _onChatSendError(Object e) {
    _log.warning('[CHAT] Failed to send text: $e');
    _chatTypingTimeoutTimer?.cancel();
    if (ref.mounted) {
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .clearInFlightAgentReplyUi();
    }
  }

  // ===========================================================================
  // sendChatText — Normal conversation path
  // ===========================================================================
  //
  // Callers: home chat bar, retro chat page, VAS STT result (stt_audio_service).
  //
  // Step 1 — local state (VAS phase + LK frame; typed text skips 10 s speech guard).
  // Step 2 — overlay typing indicator.
  // Step 3 — wait until the agent has acked set_attention(conversing).
  //          Never skip this based on local sessionPhase — after a flap the
  //          server can be capturing while the client still thinks conversing.
  // Step 4 — output mode + lk.chat send.
  /// The room dropped and is rejoining on its own: a user turn finished now
  /// is held by [sendChatText] and resent after the rejoin.
  bool get isRoomComingBack =>
      !state.manuallyDisconnected &&
      (isSoftRejoinPending ||
          state.roomStatus == RoomConnectionStatus.reconnecting ||
          state.roomStatus == RoomConnectionStatus.connecting);

  Future<void> sendChatText(
    String text, {
    bool isVoice = false,
    bool keepUserTurnOpen = false,

    /// Internal: second delivery of the in-flight query after a reconnect.
    bool isResend = false,

    /// Resend button: the bubble is already in the chat — do not add another.
    bool reuseBubble = false,
  }) async {
    _lastInputWasVoice = isVoice;
    _onUserChatTextSent(isVoice: isVoice);
    // Record timestamp NOW (synchronously, before any awaits) so the
    // AGENT_STATE 'thinking' handler can tell whether it fired before or after
    // this text send.  Using a timestamp avoids the boolean-flag race where
    // 'thinking' fires before sendChatText even runs.
    if (!isVoice) {
      _textQueuedAt = DateTime.now();
    } else {
      _textQueuedAt = null;
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    if (!isResend) {
      ref.read(userSendStatusProvider.notifier).clear();
    }
    _log.info(
      '[LK_TRANSCRIPT] TX user ${isVoice ? "voice-text" : "typed"}: "$trimmed"',
    );
    final chatQuota = ref.read(quotaNotifierProvider);
    if (isClientQuotaBlocked(quota: chatQuota)) {
      _log.warning('[CHAT] Quota blocked — dropping message');
      unawaited(
        ref
            .read(agentRpcClientProvider.notifier)
            .deliverUserFacingMessage(
              quotaExceededSpokenMessage(),
              dedupeKey: 'quota_exceeded',
            ),
      );
      unawaited(SubscriptionLimitPrompt.showIfNeeded(ref.read));
      return;
    }
    if (ref.read(appOverlayManagerProvider)) {
      _log.warning(
        '[CHAT] sendChatText: overlay active — dropping text '
        '(encounter/genesis owns voice)',
      );
      return;
    }
    if (!_isConnectedToRoom()) {
      if (!isResend && isRoomComingBack) {
        _log.warning(
          '[CHAT] sendChatText: room reconnecting — holding text for resend',
        );
        _notePendingChat(trimmed, isVoice: isVoice);
        _installTypingIndicator(trimmed, isVoice: isVoice);
        _playDropCueOnce();
        if (isVoice) {
          _startVoiceHold(trimmed);
        } else {
          ref
              .read(userSendStatusProvider.notifier)
              .markConnecting(trimmed, isVoice: false);
        }
        return;
      }
      _log.warning('[CHAT] sendChatText: room not connected — dropping text');
      // The bubble carries the "Not sent" line, so it must exist.
      _installTypingIndicator(trimmed, isVoice: isVoice);
      ref
          .read(userSendStatusProvider.notifier)
          .markFailed(trimmed, isVoice: isVoice);
      return;
    }

    // ── Step 1: local state machine ───────────────────────────────────────────
    final vasActive = VasCapability.isSupported(state.device);
    if (vasActive && !isVoice) {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .handleTextChatToConversing();
    }

    var attentionAlreadySet = false;
    if (state.sessionPhase == SessionPhase.capturing) {
      _log.info('[CHAT] sendChatText: capturing → conversing');
      if (vasActive) {
        if (isVoice) {
          ref
              .read(voiceActivityServiceProvider.notifier)
              .handleButtonToConversing();
        } else {
          await enterConversingPhase(forTypedText: true);
          attentionAlreadySet = true;
        }
      } else {
        await toggleConversing();
        attentionAlreadySet = true;
      }
    } else if (vasActive && !isVoice) {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyTextMessageSent();
    }

    // ── Step 2: overlay typing indicator ─────────────────────────────────────
    if ((!isResend && !reuseBubble) || !_recentUserBubbleHas(trimmed)) {
      _installTypingIndicator(trimmed, isVoice: isVoice);
    }

    if (!isVoice) {
      // Past every drop path — a turn that never sent must not exist.
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .startTextTurn(
            mode: state.voiceSessionMode,
            device: ref.read(glasslessModeNotifierProvider) ? 'Phone' : 'Halo',
            route: UserPrefs().audioOutputRoute,
            submittedAt: _textQueuedAt ?? DateTime.now(),
          );
    }

    // Past every drop gate. A resend that was blocked above stays eligible.
    if (isResend) {
      _pendingChatResend.markResent();
    } else {
      _notePendingChat(trimmed, isVoice: isVoice);
    }
    ref.read(userSendStatusProvider.notifier).clear();

    try {
      // Server ack is source of truth — not local sessionPhase.
      final rpc = ref.read(agentRpcClientProvider.notifier);
      final attOk = await rpc.ensureAttention(
        AgentAttentionState.conversing,
        speakOnFailure: !attentionAlreadySet,
      );
      if (!attOk) {
        _log.warning(
          '[CHAT] sendChatText: server attention not conversing — not delivering',
        );
        _onChatSendError('set_attention(conversing) not acked');
        // Refused with the room up → resending cannot help. A dropped room
        // keeps the query for the rejoin.
        if (_isConnectedToRoom()) {
          _clearPendingChatResend(reason: 'attention not acked');
        }
        return;
      }

      // ── Step 4: output mode + deliver ─────────────────────────────────────
      await _deliverText(trimmed, isVoice: isVoice);
      _pendingChatResend.noteDelivered();

      // Voice STT: cancel no-speech / re-arm timers — agent reply is in flight.
      // Pause-resume split keeps the user turn open so clip B still uplinks.
      if (isVoice && ref.mounted && !keepUserTurnOpen) {
        ref
            .read(conversationCoordinatorProvider.notifier)
            .notifyTextMessageSent();
      }
    } catch (e) {
      _onChatSendError(e);
      if (_isConnectedToRoom()) {
        _clearPendingChatResend(reason: 'send error');
      }
    }
  }
}
