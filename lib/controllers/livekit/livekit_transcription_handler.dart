// ignore_for_file: prefer_final_fields

part of '../livekit_controller.dart';

// =============================================================================
// Transcription Handler — lk.transcription (streaming via SDK receiver) and
// lk.chat (final agent text), utterance buffering, and session persistence.
// =============================================================================

mixin _LiveKitTranscriptionHandler on _$LiveKitController {
  // ── Fields owned by this mixin ─────────────────────────────────────────────
  String? _sessionId;
  DateTime? _sessionStart;
  final List<TranscriptionChunk> _pendingChunks = <TranscriptionChunk>[];
  String? _currentSpeaker;
  String _currentUtteranceBuffer = '';

  /// When false, [_commitCurrentUtterance] persists to the transcription log only
  /// (overlay was already updated by sendChatText / agent placeholder).
  bool _currentUtteranceFlushToOverlay = true;
  Timer? _utteranceFlushTimer;
  Timer? _sessionFlushTimer;
  Timer? _chatTypingTimeoutTimer;
  bool _lastInputWasVoice = false;
  // ignore: unused_field
  DateTime? _textQueuedAt;

  /// Manages on-device TTS streaming for agent replies.
  late final LiveKitAgentTtsStreamer _agentTtsStreamer =
      LiveKitAgentTtsStreamer(ref: ref);

  /// Dedupes TTS delivery when both lk.chat and lk.transcription carry the
  /// same agent reply on a VAS voice turn.
  bool get _vasAgentVoiceReplyHandled => _agentTtsStreamer.hasHandledVoiceReply;
  set _vasAgentVoiceReplyHandled(bool v) {
    if (v) {
      _agentTtsStreamer.markVoiceReplyHandled();
    } else {
      _agentTtsStreamer.resetVoiceReplyHandled();
    }
  }

  String get _agentStreamingLastCumulative =>
      _agentTtsStreamer.lastCumulativeText;
  set _agentStreamingLastCumulative(String v) =>
      _agentTtsStreamer.lastCumulativeText = v;

  /// Last cloud user transcript seen — used to refresh the userSpeaking timer
  /// only when interim STT text actually changes.
  String _lastCloudUserTranscript = '';

  /// Manages user chat bubble assembly, interim debouncing, and overlay upsert.
  late final CloudUserBubbleAssembler _userBubbleAssembler =
      CloudUserBubbleAssembler(
        ref: ref,
        getSessionId: () => _sessionId,
        onAppendUserChunk: (text) => _appendTranscriptionChunk(
          from: 'user',
          text: text,
          flushToOverlay: false,
        ),
        onResetAdapterTurn: () =>
            _vasTranscriptionAdapter?.resetUserTranscriptTurn(),
        onScheduleChatTypingTimeout: () {
          _chatTypingTimeoutTimer?.cancel();
          _chatTypingTimeoutTimer = Timer(LiveKitConfig.chatTypingTimeout, () {
            if (ref.mounted) {
              ref
                  .read(chatOverlayNotifierProvider.notifier)
                  .clearInFlightAgentReplyUi();
            }
          });
        },
      );

  /// Prevents re-painting a cloud agent segment that was already finalized.
  String? _lastFinalizedCloudAgentSegmentId;

  /// Pending or last-painted hybrid/cloud user STT for this turn.
  String get hybridCloudUserTranscript =>
      _userBubbleAssembler.hybridCloudUserTranscript;

  /// Last hybrid agent text painted into the streaming reply bubble.
  String _cloudAgentStreamPainted = '';

  /// Segment behind [_cloudAgentStreamPainted].
  String? _cloudAgentStreamSegmentId;

  VasTranscriptionStreamAdapter? _vasTranscriptionAdapter;

  DateTime? _turnSttFinalizedAt;
  DateTime? _transcriptionFirstChunkAt;
  bool _transcriptionFirstChunkLogged = false;

  // ignore: unused_element — invoked via _LiveKitChatHandler stub
  void _onUserChatTextSent({required bool isVoice}) {
    _agentTtsStreamer.allowReplyAudio();
    _resetVasAgentVoiceReplyHandled();
    _resetAgentStreamingSession();
    _resetTranscriptionTurnTelemetry();
    if (isVoice) {
      _markTurnSttFinalized();
    }
  }

  void _resetVasAgentVoiceReplyHandled() {
    _vasAgentVoiceReplyHandled = false;
  }

  void _resetTranscriptionTurnTelemetry() {
    _turnSttFinalizedAt = null;
    _transcriptionFirstChunkAt = null;
    _transcriptionFirstChunkLogged = false;
  }

  void _markTurnSttFinalized() {
    _turnSttFinalizedAt = DateTime.now();
    _transcriptionFirstChunkAt = null;
    _transcriptionFirstChunkLogged = false;
  }

  void _resetAgentStreamingSession() {
    _agentTtsStreamer.reset();
    _cloudAgentStreamPainted = '';
    _lastFinalizedCloudAgentSegmentId = null;
    // Discard — do not finalize, or the previous reply reappears in chat.
    _vasTranscriptionAdapter?.resetAgentSegment();
  }

  /// Fresh conversing turn after Hey Noa — drop stale STT / agent stream state.
  // ignore: unused_element — invoked via _LiveKitAudioHandler on wake
  void _resetCloudTranscriptOnWake() {
    _userBubbleAssembler.resetOnWake();
    _lastCloudUserTranscript = '';
    _lastFinalizedCloudAgentSegmentId = null;
    _resetAgentStreamingSession();
    _vasTranscriptionAdapter?.resetUserTranscriptTurn();
  }

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  void _notifyVasTranscriptionAgentState(String agentState) {
    _vasTranscriptionAdapter?.onAgentStateChanged(agentState);
  }

  /// Hybrid `commit_turn` sealed — flush UI bubble and reset assembler for next speech.
  void _onHybridUserTurnCommitted() {
    _userBubbleAssembler.onHybridUserTurnCommitted();
    _vasTranscriptionAdapter?.onUserTurnCommitted();
  }

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  void _onAgentThinkingForTranscription() {
    // The agent can flip back to thinking while its reply is still being
    // spoken (e.g. right after `session_ended`). That is the same reply:
    // resetting would drop the open speakStream, and the lk.chat fallback
    // would then start a second one that cancels the first.
    if (_agentTtsStreamer.isStreaming &&
        ref.mounted &&
        ref.read(agentSpeakingProvider)) {
      _log.fine('[VAS_VOICE] agent thinking mid-reply — keeping speakStream');
      return;
    }
    _resetAgentStreamingSession();
    _resetVasAgentVoiceReplyHandled();
    if (ref.mounted) {
      final overlay = ref.read(chatOverlayNotifierProvider.notifier);
      if (!overlay.hasActiveAgentReplyAfterLastUser()) {
        overlay.prepareForInboundAgentVoiceReply();
      }
    }
  }

  /// Promote [ConversationCoordinator] when cloud STT sees user speech during
  /// the post-response follow-up window (VAS may already be back in WW listening).
  void _notifyCloudUserSpeechFromTranscription(String text) {
    if (!ref.mounted) {
      return;
    }
    // On-device VAS owns follow-up via VAD + local STT — do not override with
    // cloud lk.transcription coordinator hooks.
    if (state.voiceSessionMode == VoiceSessionMode.fullOnDevice) {
      return;
    }
    final lkActive =
        state.sessionPhase == SessionPhase.conversing ||
        state.sessionPhase == SessionPhase.capturing ||
        state.isCaptureSessionActive ||
        state.isMicUplinkActive;
    if (!lkActive) {
      return;
    }
    // Ignore speaker-bleed STT until barge accept.
    if (shouldMuteHybridCloudInputDuringAgentTts(
      agentSpeaking: ref.read(agentSpeakingProvider),
      bargeInAccepted: _bargeInPcmSuppressed,
    )) {
      return;
    }

    _lastInputWasVoice = true;

    final coord = ref.read(conversationCoordinatorProvider);
    final notifier = ref.read(conversationCoordinatorProvider.notifier);
    if (coord == ConversationPhase.userSpeaking &&
        text == _lastCloudUserTranscript) {
      // Same interim partial re-published — extend fallback only.
      notifier.refreshUserSpeakingFallback();
      return;
    }
    _lastCloudUserTranscript = text;
    // Stamp text growth even when VAS governs follow-up (hybrid EOT).
    notifier.noteCloudUserTranscriptProgress(chars: text.trim().length);
    notifier.notifyCloudUserSpeechDetected();
  }

  // ── Abstract cross-mixin dependencies ─────────────────────────────────────
  Room? get _room;
  UserPrefs get _userPrefs;
  Future<void> _onQuotaExceeded();
  LiveKitRejoinPolicy get _rejoinPolicy;
  void _showAgentEndedSessionNotice(String message);
  // Owned by _LiveKitChatHandler.
  void _clearPendingChatOnAgentReply();
  void markAgentTranscriptAudioActive();
  void noteAgentTranscriptSegmentStarted();
  void clearAgentTranscriptAudioLatch(String reason);

  /// From [_LiveKitAudioHandler] — true after barge accept until next agent turn.
  bool get _bargeInPcmSuppressed;

  // ===========================================================================
  // Stream handler registration
  // ===========================================================================
  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  Future<void> _setupTranscriptionHandler() async {
    final room = _room;
    if (room == null) {
      return;
    }

    await _disposeTranscriptionAdapter();

    // User join/gap UI runs only when isFullOnDeviceVas is false
    // (hybridListening). fullOnDevice still uses the adapter for
    // agent stream → TTS deltas, but user Soniox ingest is skipped.
    _vasTranscriptionAdapter = VasTranscriptionStreamAdapter(
      room: room,
      isFullOnDeviceVas: () =>
          state.voiceSessionMode == VoiceSessionMode.fullOnDevice,
      callbacks: _LiveKitTranscriptionCallbacks(this as LiveKitController),
    );
    _vasTranscriptionAdapter!.start();
    // Seed assembler — agent often already `listening` before this handler
    // registers, so the leave-listening edge would otherwise never fire.
    for (final participant in room.remoteParticipants.values) {
      if (!participant.identity.startsWith('agent-')) {
        continue;
      }
      final initial = participant.attributes['lk.agent.state'];
      if (initial != null) {
        _vasTranscriptionAdapter!.onAgentStateChanged(initial);
      }
      break;
    }
    _log.info('[TRANSCRIPTION] TranscriptionStreamReceiver started');

    state = state.copyWith(isTranscriptionEnabled: true);
  }

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  Future<void> _disposeTranscriptionAdapter() async {
    _userBubbleAssembler.dispose();
    _resetAgentStreamingSession();
    final adapter = _vasTranscriptionAdapter;
    _vasTranscriptionAdapter = null;
    if (adapter != null) {
      await adapter.dispose();
    }
  }

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  void _registerAgentChatStreamHandler() {
    _room?.unregisterTextStreamHandler(LiveKitConfig.chatTopic);
    _log.info('[CHAT] Registering lk.chat handler');

    _room?.registerTextStreamHandler(LiveKitConfig.chatTopic, (
      TextStreamReader reader,
      String identity,
    ) async {
      if (!identity.startsWith('agent-')) {
        _log.fine('[CHAT] Ignoring non-agent text from: $identity');
        return;
      }

      // Rule 3(b): text-mode reply stream is a user-turn commit boundary.
      _vasTranscriptionAdapter?.onAgentChatTurnStarted();

      try {
        if (ref.mounted) {
          _chatTypingTimeoutTimer?.cancel();
          ref.read(agentToolActivityProvider.notifier).clear();
          ref.read(chatOverlayNotifierProvider.notifier).setTyping(false);
        }

        if (VasCapability.isSupported() &&
            _liveKitIsVasVoiceTurn(
              ref,
              _lastInputWasVoice,
              mode: state.voiceSessionMode,
              sessionPhase: state.sessionPhase,
              textQueuedAt: _textQueuedAt,
            )) {
          await _handleVoiceTurnChatReply(reader);
          return;
        }

        if (VasCapability.isSupported() &&
            !_liveKitIsVasVoiceTurn(
              ref,
              _lastInputWasVoice,
              mode: state.voiceSessionMode,
              sessionPhase: state.sessionPhase,
              textQueuedAt: _textQueuedAt,
            )) {
          await _handleTypedTurnChatReply(reader);
          return;
        }

        final rawText = await reader.readAll();
        final completeText = rawText.trim();
        if (kDebugMode) {
          _log.info('[CHAT] Agent response: "$completeText"');
        }
        if (completeText.trim().isEmpty) {
          return;
        }

        _appendTranscriptionChunk(
          from: 'agent',
          text: completeText,
          flushToOverlay: false,
        );

        final isVoiceTurn = _liveKitIsVasVoiceTurn(
          ref,
          _lastInputWasVoice,
          mode: state.voiceSessionMode,
          sessionPhase: state.sessionPhase,
          textQueuedAt: _textQueuedAt,
        );

        _log.info(
          '[CHAT] isVoiceTurn=$isVoiceTurn '
          '(flag=$_lastInputWasVoice, vasVoice=$isVoiceTurn)',
        );

        if (ref.mounted && VasCapability.isSupported()) {
          if (isVoiceTurn) {
            final speakFuture = ref
                .read(ttsAudioServiceProvider.notifier)
                .speak(completeText);
            if (ref.mounted) {
              final overlay = ref.read(chatOverlayNotifierProvider.notifier);
              final suppress = isVoiceTurn || overlay.suppressPassiveChatUi;
              overlay.replaceAgentReplyPlaceholder(
                completeText,
                suppressNotification: suppress,
              );
              overlay.settleLiveCinematicReply();
              overlay.scrubAgentThinkingOrphans();
            }
            final handle = await speakFuture;
            await handle.done;
            if (ref.mounted) {
              ref
                  .read(chatOverlayNotifierProvider.notifier)
                  .settleLiveCinematicReply();
            }
          } else {
            _log.info('[CHAT] Skipping TTS (text-to-text)');
            if (ref.mounted) {
              final overlay = ref.read(chatOverlayNotifierProvider.notifier);
              overlay.replaceAgentReplyPlaceholder(
                completeText,
                suppressNotification: overlay.suppressPassiveChatUi,
              );
              overlay.settleLiveCinematicReply();
              overlay.scrubAgentThinkingOrphans();
            }
          }
        } else if (ref.mounted) {
          final overlay = ref.read(chatOverlayNotifierProvider.notifier);
          overlay.addMessage(
            overlaychat.ChatMessage.ai(content: completeText),
            suppressNotification: overlay.suppressPassiveChatUi,
          );
        }
      } catch (e) {
        _log.warning('[CHAT] Error reading agent stream: $e');
        _chatTypingTimeoutTimer?.cancel();
        if (ref.mounted) {
          final overlay = ref.read(chatOverlayNotifierProvider.notifier);
          overlay.clearInFlightAgentReplyUi();
        }
      }
    });

    _log.info('[CHAT] lk.chat handler registered');

    // ── noa.event ─────────────────────────────────────────────────────────────
    _room?.unregisterTextStreamHandler(LiveKitConfig.noaEventTopic);
    _room?.registerTextStreamHandler(LiveKitConfig.noaEventTopic, (
      TextStreamReader reader,
      String identity,
    ) async {
      if (!identity.startsWith('agent-')) {
        return;
      }
      try {
        final raw = await reader.readAll();
        if (kDebugMode) {
          _log.info('[NOA_EVENT] $raw');
        }
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _handleNoaEvent(decoded);
        }
      } catch (e) {
        _log.warning('[NOA_EVENT] Failed to parse event: $e');
      }
    });
    _log.info('[NOA_EVENT] noa.event handler registered');

    // ── noa.note_transcript ───────────────────────────────────────────────────
    _room?.unregisterTextStreamHandler(CloudNoteMessage.topic);
    _room?.registerTextStreamHandler(CloudNoteMessage.topic, (
      TextStreamReader reader,
      String identity,
    ) async {
      if (!identity.startsWith('agent-')) {
        return;
      }
      try {
        final raw = await reader.readAll();
        if (ref.mounted && ref.read(cloudNoteLiveProvider).onMessage(raw)) {
          await _endNoteForDailyLimit();
        }
      } catch (e) {
        _log.warning('[NOTE_CLOUD] noa.note_transcript failed: $e');
      }
    });

    // ── noa.reply_id (Dev Tools GLiNEREL) ─────────────────────────────────────
    // The agent's ID for a Noa reply + the exact text it pushed to Narrative:
    // tagged on the phone and sent back in a `user_nlp` batch.
    _room?.unregisterTextStreamHandler(GlinerelConversationWire.replyIdTopic);
    _room?.registerTextStreamHandler(GlinerelConversationWire.replyIdTopic, (
      TextStreamReader reader,
      String identity,
    ) async {
      if (!identity.startsWith('agent-')) {
        return;
      }
      try {
        final reply = GlinerelConversationWire.parseReplyId(
          await reader.readAll(),
        );
        if (reply == null || !ref.mounted) {
          return;
        }
        final probe = ref.read(glinerelConversingProbeProvider);
        if (state.voiceSessionMode != VoiceSessionMode.fullOnDevice) {
          // Not tagged here: the server stops waiting for it.
          probe.skip(reply.id, reply.text);
          return;
        }
        probe.onTurn(
          reply.text,
          GlinerelSource.conversingNoa,
          messageId: reply.id,
        );
      } catch (e) {
        _log.warning('[NLP_CONV] noa.reply_id failed: $e');
      }
    });

    // ── lk.agent.session ──────────────────────────────────────────────────────
    _room?.registerByteStreamHandler(LiveKitConfig.sessionTopic, (
      reader,
      identity,
    ) async {
      try {
        final chunks = await reader.readAll();
        final totalBytes = chunks.fold<int>(0, (sum, c) => sum + c.length);
        _log.fine(
          '[AGENT_SESSION] Received ${totalBytes}B protobuf payload '
          'from $identity — session acknowledged.',
        );
      } catch (e) {
        _log.warning('[AGENT_SESSION] Failed to read session payload: $e');
      }
    });
    _log.info('[AGENT_SESSION] lk.agent.session handler registered');
  }

  /// The agent reports the limit twice, up to half a minute apart: as an event
  /// and at the end of the note's live words. The first one ends the note.
  Future<void> _endNoteForDailyLimit() =>
      ref.read(voiceActivityServiceProvider.notifier).endNoteForDailyLimit();

  void _handleNoaEvent(Map<dynamic, dynamic> decoded) {
    final type = decoded['type'] as String?;
    switch (type) {
      case LiveKitAgentConstants.noaEventTypeQuotaExceeded:
        if (ref.mounted) {
          ref.read(quotaNotifierProvider.notifier).markExceeded();
          // First, so the limit message lands in the chat after the note's
          // rows are cleared.
          unawaited(_endNoteForDailyLimit());
          unawaited(_onQuotaExceeded());
        }
      case LiveKitAgentConstants.noaEventTypeAssistantError:
        _handleAssistantErrorEvent(decoded);
      case LiveKitAgentConstants.noaEventTypeTurnMetrics:
        double? sec(Object? v) => v is num ? v.toDouble() : null;
        ref
            .read(voiceTurnLatencyTrackerProvider.notifier)
            .recordServerTurnMetrics(
              llmTtftSec: sec(decoded['llm_ttft']),
              llmTtltSec: sec(decoded['llm_ttlt']),
              replyTtfbSec: sec(decoded['reply_ttfb']),
              replyTtlbSec: sec(decoded['reply_ttlb']),
            );
      case LiveKitAgentConstants.noaEventTypeSessionEnded:
        if (ref.mounted) {
          // The agent leaves conversing on a goodbye: drop the cached ack so
          // the next turn ("Hey Noa" or a tap) sends
          // set_attention(conversing) again instead of skipping it.
          ref
              .read(agentRpcClientProvider.notifier)
              .invalidateAttention(reason: 'session_ended');
          ref
              .read(conversationCoordinatorProvider.notifier)
              .endAfterGoodbye(reason: decoded['reason']?.toString());
        }
      case LiveKitAgentConstants.noaEventTypeImage:
      case LiveKitAgentConstants.noaEventTypeSearchImage:
        if (ref.mounted) {
          ref.read(agentImagePresenterProvider).present(decoded);
        }
      case LiveKitAgentConstants.noaEventTypeToolActivity:
        if (ref.mounted) {
          ref.read(agentToolActivityProvider.notifier).reportFromEvent(decoded);
          // Soft latency mask via existing typing row — no extra bubbles/chimes.
          final label = ref.read(agentToolActivityProvider);
          if (label != null && label.isNotEmpty) {
            ref.read(chatOverlayNotifierProvider.notifier).setTyping(true);
          }
        }
      default:
        if (type != null) {
          _log.fine('[NOA_EVENT] Unhandled type: $type');
        }
    }
  }

  void _handleAssistantErrorEvent(Map<dynamic, dynamic> decoded) {
    final stage = decoded['stage'] as String? ?? 'unknown';
    final label = decoded['label'] as String? ?? '';
    final message = decoded['message'] as String? ?? '';
    final recoverable = decoded['recoverable'] == true;
    final noReconnect = assistantErrorForbidsReconnect(decoded);

    _log.warning(
      '[NOA_EVENT] assistant_error stage=$stage '
      'recoverable=$recoverable reconnect=${decoded['reconnect']} '
      'reason=${decoded['reason']} label=$label: $message',
    );

    if (!ref.mounted) {
      return;
    }

    if (noReconnect) {
      _handleAgentEndedSessionError(decoded, stage: stage, label: label);
      return;
    }

    final overlay = ref.read(chatOverlayNotifierProvider.notifier);

    // TTS failures (including recoverable Neuphonic retries) must not fall
    // through the generic recoverable early-return — that left the UI thinking
    // forever with no bubble hint when spoken audio never arrived.
    if (stage == 'tts_error') {
      clearAgentTranscriptAudioLatch(
        recoverable ? 'tts_error (recoverable)' : 'tts_error',
      );
      final painted = _cloudAgentStreamPainted.trim();
      if (painted.isNotEmpty) {
        _finalizeAgentTextAfterTtsFailure(overlay);
        overlay.markLatestAgentReplyVoiceUnavailable();
      } else if (recoverable) {
        overlay.armPendingAgentVoiceUnavailableHint();
        if (overlay.isChatListExpanded) {
          overlay.setTyping(false);
        } else {
          overlay.setTyping(true);
        }
      } else {
        _finalizeAgentTextAfterTtsFailure(overlay);
        overlay.markLatestAgentReplyVoiceUnavailable();
      }
      return;
    }

    if (recoverable) {
      if (overlay.isChatListExpanded) {
        overlay.setTyping(false);
      } else {
        overlay.setTyping(true);
      }
      return;
    }

    final userText = assistantErrorUserMessage(decoded);
    if (userText.isEmpty) {
      return;
    }

    overlay.cancelAgentReplyPlaceholder();
    overlay.setTyping(false);

    final suppressNotification =
        _lastInputWasVoice || overlay.suppressPassiveChatUi;

    unawaited(
      ref
          .read(agentRpcClientProvider.notifier)
          .deliverUserFacingMessage(
            userText,
            dedupeKey: 'assistant_error:$stage:$label',
            sessionId: _sessionId,
            suppressNotification: suppressNotification,
            speakOnVas: false,
          ),
    );
  }

  /// `reconnect: false` (today only `byok_key`): the agent ends the session
  /// and deletes the room right after. Stop instead of rejoining, and show
  /// the agent's text, which names the provider and the next step.
  void _handleAgentEndedSessionError(
    Map<dynamic, dynamic> decoded, {
    required String stage,
    required String label,
  }) {
    final userText = assistantErrorUserMessage(decoded);
    // The room delete that follows (~300 ms) is expected: the rejoin policy
    // now answers "stopped" until the user starts again or changes the key.
    _rejoinPolicy.noteAgentEnded(userText);
    _log.warning('[NOA_EVENT] Agent ended the session — no auto-rejoin');

    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    overlay.cancelAgentReplyPlaceholder();
    overlay.setTyping(false);
    unawaited(
      ref
          .read(agentRpcClientProvider.notifier)
          .deliverUserFacingMessage(
            userText,
            dedupeKey: 'assistant_error:$stage:$label',
            sessionId: _sessionId,
            speakOnVas: false,
          ),
    );
    _showAgentEndedSessionNotice(userText);
  }

  /// NeuPhonic / cloud TTS died — keep streamed agent text visible + answered.
  void _finalizeAgentTextAfterTtsFailure(ChatOverlayNotifier overlay) {
    final painted = _cloudAgentStreamPainted.trim();
    if (painted.isNotEmpty) {
      _log.info(
        '[NOA_EVENT] tts_error — finalize streamed agent text '
        '(chars=${painted.length})',
      );
      _updateAgentStreamingUi(painted, finalize: true);
      _cloudAgentStreamPainted = '';
      overlay.ensureSurfaceForLiveKitTurn();
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyAgentTextReplyReceived();
    } else {
      _log.info(
        '[NOA_EVENT] tts_error — no streamed text; clear empty placeholder',
      );
      overlay.cancelAgentReplyPlaceholder();
    }
    if (ref.mounted) {
      ref.read(agentToolActivityProvider.notifier).clear();
    }
    overlay.setTyping(false);
  }

  // ===========================================================================
  // lk.transcription streaming (primary path for full on-device VAS)
  // ===========================================================================

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  Future<void> _settleAgentReplyOnAgentListening() async {
    // Hybrid/cloud: settle the live-streamed reply bubble for this turn.
    if (_cloudAgentStreamPainted.isNotEmpty &&
        state.voiceSessionMode != VoiceSessionMode.fullOnDevice) {
      _updateAgentStreamingUi(_cloudAgentStreamPainted, finalize: true);
      _cloudAgentStreamPainted = '';
      // Its segment end only comes when the next reply starts; by then the
      // next user row is in the list and this reply must not be drawn again.
      _lastFinalizedCloudAgentSegmentId = _cloudAgentStreamSegmentId;
    }
    await _closeAgentStreamingTextInput();
  }

  Future<void> _closeAgentStreamingTextInput() async {
    await _agentTtsStreamer.onAgentListening();
  }

  void _onAgentTranscriptionStreamUpdate({
    required String segmentId,
    required String cumulativeText,
    required String deltaText,
  }) {
    if (!ref.mounted) {
      return;
    }

    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    if (overlay.isAgentReplyTurnFinalized) {
      return;
    }

    if (!_transcriptionFirstChunkLogged) {
      _transcriptionFirstChunkAt = DateTime.now();
      _transcriptionFirstChunkLogged = true;
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordAgentFirstToken(
            text: deltaText.isNotEmpty ? deltaText : cumulativeText,
          );
      final sttAt = _turnSttFinalizedAt;
      if (sttAt != null) {
        final gapMs = _transcriptionFirstChunkAt!
            .difference(sttAt)
            .inMilliseconds;
        _log.info(
          '[VAS_LATENCY] t_transcription_first_chunk '
          'gap_stt_finalize_to_first_chunk_ms=$gapMs',
        );
      } else {
        _log.info('[VAS_LATENCY] t_transcription_first_chunk');
      }
    }

    _lastCloudUserTranscript = '';

    final chunkText = cumulativeText.trim();
    if (chunkText.isEmpty) {
      return;
    }
    if (chunkText == _agentStreamingLastCumulative) {
      return;
    }

    _appendTranscriptionChunk(
      from: 'agent',
      text: chunkText,
      flushToOverlay: false,
    );

    _updateAgentStreamingUi(chunkText, finalize: false);
    _agentStreamingLastCumulative = chunkText;

    final isVoiceTurn = _liveKitIsVasVoiceTurn(
      ref,
      _lastInputWasVoice,
      mode: state.voiceSessionMode,
      sessionPhase: state.sessionPhase,
      textQueuedAt: _textQueuedAt,
    );
    if (!isVoiceTurn) {
      return;
    }

    _ensureAgentStreamingTts(segmentId);

    if (deltaText.isNotEmpty) {
      _agentTtsStreamer.addDelta(deltaText);
    }
  }

  Future<void> _onAgentTranscriptionSegmentEnd({
    required String segmentId,
    required String finalText,
  }) async {
    if (!ref.mounted) {
      return;
    }
    final text = finalText.trim();
    if (text.isEmpty) {
      return;
    }
    if (kDebugMode) {
      _log.info('[LK_TRANSCRIPT] RX agent segment end: "$text"');
    }
    // Dev Tools GLiNEREL: measure Noa's reply until the agent sends reply IDs
    // on `noa.reply_id` (those are tagged and batched instead).
    if (state.voiceSessionMode == VoiceSessionMode.fullOnDevice) {
      ref
          .read(glinerelConversingProbeProvider)
          .onTurn(
            text,
            GlinerelSource.conversingNoa,
            measureOnlyFallback: true,
          );
    }

    // Hybrid: finalize reply on segment end — lk.agent.state may never arrive.
    if (state.voiceSessionMode != VoiceSessionMode.fullOnDevice) {
      if (_lastFinalizedCloudAgentSegmentId == segmentId) {
        _log.fine(
          '[LK_TRANSCRIPT] Ignoring duplicate agent segment end id=$segmentId',
        );
        return;
      }
      _lastFinalizedCloudAgentSegmentId = segmentId;
      final paint = _cloudAgentStreamPainted.isNotEmpty
          ? _cloudAgentStreamPainted
          : text;
      _updateAgentStreamingUi(paint, finalize: true);
      _cloudAgentStreamPainted = '';
      clearAgentTranscriptAudioLatch('agent segment end');
      _closeCloudUserTranscriptBubble(reason: 'agent segment end');
      _unsealCloudUserTranscriptBubble();
    }

    if (_agentTtsStreamer.activeSegmentId == segmentId) {
      await _finalizeAgentStreamingTts();
    }
  }

  /// Hybrid/cloud agent text — stream it into the reply bubble as it arrives
  /// (like full on-device) instead of waiting for the debounced log flush.
  void _onCloudAgentTranscriptionUpdate({
    required String cumulativeText,
    required String segmentId,
    required bool isNewSegment,
  }) {
    if (!ref.mounted) {
      return;
    }
    final text = cumulativeText.trim();
    if (text.isEmpty) {
      return;
    }

    if (isNewSegment) {
      // New reply after barge-in / prior segment — unlock audio + new bubble.
      noteAgentTranscriptSegmentStarted();
      if (_cloudAgentStreamPainted.isNotEmpty) {
        _updateAgentStreamingUi(_cloudAgentStreamPainted, finalize: true);
        _cloudAgentStreamPainted = '';
      }
      _flushPendingCloudUserBubble(reason: 'agent segment start');
      _closeCloudUserTranscriptBubble(reason: 'agent segment start');
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .prepareForInboundAgentVoiceReply();
    }

    _log.fine('[LK_TRANSCRIPT] RX agent cloud chunk chars=${text.length}');
    // Speaking attr can lag TTS — latch Halo downlink from agent text.
    markAgentTranscriptAudioActive();
    if (!_userBubbleAssembler.isSealed) {
      _userBubbleAssembler.flushPending(reason: 'agent soft-speaking');
      _userBubbleAssembler.closeBubble(reason: 'agent soft-speaking');
    }
    _appendTranscriptionChunk(from: 'agent', text: text, flushToOverlay: false);

    if (text == _cloudAgentStreamPainted) {
      return;
    }
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    if (overlay.isAgentReplyTurnFinalized) {
      return;
    }
    // Agent bubble = exact lk.transcription cumulative from backend.
    _cloudAgentStreamPainted = text;
    _cloudAgentStreamSegmentId = segmentId;
    _updateAgentStreamingUi(text, finalize: false);
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyAgentTextReplyReceived();
  }

  /// Hybrid: paint user bubble from UtteranceAssembler cumulative text.
  void _onUserTranscriptionStreamUpdate({
    required String cumulativeText,
    bool isFinal = false,
    bool newBubble = false,
  }) {
    if (!ref.mounted) {
      return;
    }
    // Defense in depth — adapter already skips fullOnDevice user streams.
    if (state.voiceSessionMode == VoiceSessionMode.fullOnDevice) {
      return;
    }
    // Drop echo STT UI while agent TTS plays (unless barge already accepted).
    if (shouldHideCloudUserTextDuringAgentTts(
      agentSpeaking: ref.read(agentSpeakingProvider),
      bargeInAccepted: _bargeInPcmSuppressed,
      realtimeAgent: VasCapability.realtimeAgentSession,
    )) {
      return;
    }
    _notifyCloudUserSpeechFromTranscription(cumulativeText);
    _userBubbleAssembler.onStreamUpdate(
      cumulativeText: cumulativeText,
      isFinal: isFinal,
      newBubble: newBubble,
    );
  }

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  void _flushPendingCloudUserBubble({required String reason}) {
    _userBubbleAssembler.flushPending(reason: reason);
  }

  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  void _closeCloudUserTranscriptBubble({required String reason}) {
    _userBubbleAssembler.closeBubble(reason: reason);
  }

  /// Ready for the next user turn (agent returned to listening).
  // ignore: unused_element — invoked via _LiveKitRoomManager on agent listening
  void _unsealCloudUserTranscriptBubble() {
    _userBubbleAssembler.unsealBubble();
  }

  /// Barge-in: seal the interrupted agent reply and start a fresh user turn.
  // ignore: unused_element — invoked via _LiveKitAudioHandler
  void _onHybridBargeInTurnBoundary() {
    // Hybrid VAS paints via _agentStreamingLastCumulative; cloud path uses
    // _cloudAgentStreamPainted. Finalize whichever is live so interrupted
    // replies stay in the transcript (query/response pairs).
    final painted = _cloudAgentStreamPainted.isNotEmpty
        ? _cloudAgentStreamPainted
        : _agentStreamingLastCumulative.trim();
    if (painted.isNotEmpty) {
      _updateAgentStreamingUi(painted, finalize: true);
    }
    _cloudAgentStreamPainted = '';
    _agentStreamingLastCumulative = '';
    _userBubbleAssembler.resetForBargeIn();
    if (ref.mounted) {
      ref.read(chatOverlayNotifierProvider.notifier).onUserTurnStarted();
    }
  }

  void _ensureAgentStreamingTts(String segmentId) {
    _agentTtsStreamer.ensureStream(segmentId);
  }

  Future<int> _finalizeAgentStreamingTts({bool settleCinematic = true}) {
    return _agentTtsStreamer.finalize(settleCinematic: settleCinematic);
  }

  void _updateAgentStreamingUi(
    String cumulativeText, {
    required bool finalize,
  }) {
    if (!ref.mounted) {
      return;
    }
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    final suppress = overlay.suppressPassiveChatUi;
    final isVoiceTurn = _liveKitIsVasVoiceTurn(
      ref,
      _lastInputWasVoice,
      mode: state.voiceSessionMode,
      sessionPhase: state.sessionPhase,
      textQueuedAt: _textQueuedAt,
    );

    overlay.setTyping(false);
    overlay.replaceAgentReplyPlaceholder(
      cumulativeText,
      suppressNotification: isVoiceTurn || suppress,
      finalize: finalize,
    );
    // Surface chat so streamed text (and TTS-fail text) is visible on voice turns.
    overlay.ensureSurfaceForLiveKitTurn();
    if (finalize) {
      overlay.settleLiveCinematicReply();
      overlay.scrubAgentThinkingOrphans();
    }
  }

  /// lk.chat final text for typed VAS turns — transcription owns streaming UI.
  Future<void> _handleTypedTurnChatReply(TextStreamReader reader) async {
    final rawText = await reader.readAll();
    final completeText = rawText.trim();

    if (completeText.isEmpty) {
      if (ref.mounted) {
        ref
            .read(chatOverlayNotifierProvider.notifier)
            .cancelAgentReplyPlaceholder();
      }
      return;
    }

    if (kDebugMode) {
      _log.info('[CHAT] Agent final typed: "$completeText"');
    }
    if (ref.mounted) {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .markConversationAnswered();
    }

    _appendTranscriptionChunk(
      from: 'agent',
      text: completeText,
      flushToOverlay: false,
    );
    _commitCurrentUtterance();
    if (ref.mounted) {
      // Typed turns never reach TTS: reply-done is what closes the turn.
      final tracker = ref.read(voiceTurnLatencyTrackerProvider.notifier);
      tracker.recordAgentFirstToken(text: completeText);
      tracker.recordAgentReplyDone();
    }

    if (_transcriptionFirstChunkLogged) {
      _log.fine('[CHAT] Typed turn — UI already streaming via transcription');
      _updateAgentStreamingUi(completeText, finalize: true);
      return;
    }

    _log.info('[CHAT] Typed turn — lk.chat fallback (no transcription chunks)');
    if (ref.mounted) {
      final overlay = ref.read(chatOverlayNotifierProvider.notifier);
      overlay.replaceAgentReplyPlaceholder(
        completeText,
        suppressNotification: overlay.suppressPassiveChatUi,
        finalize: true,
      );
      overlay.settleLiveCinematicReply();
      overlay.scrubAgentThinkingOrphans();
    }
  }

  /// lk.chat final text — backward compat; skips TTS when transcription handled.
  Future<void> _handleVoiceTurnChatReply(TextStreamReader reader) async {
    final rawText = await reader.readAll();
    final completeText = rawText.trim();

    final lkChatFinalAt = DateTime.now();
    if (_transcriptionFirstChunkAt != null) {
      final gapMs = lkChatFinalAt
          .difference(_transcriptionFirstChunkAt!)
          .inMilliseconds;
      _log.info(
        '[VAS_LATENCY] t_lk_chat_final '
        'gap_first_chunk_to_chat_final_ms=$gapMs',
      );
    } else {
      _log.info('[VAS_LATENCY] t_lk_chat_final');
    }

    if (completeText.isEmpty) {
      await _finalizeAgentStreamingTts(settleCinematic: false);
      return;
    }

    if (kDebugMode) {
      _log.info('[CHAT] Agent final: "$completeText"');
    }
    ref
        .read(conversationCoordinatorProvider.notifier)
        .markConversationAnswered();

    _appendTranscriptionChunk(
      from: 'agent',
      text: completeText,
      flushToOverlay: false,
    );
    _commitCurrentUtterance();
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .recordAgentFirstToken(text: completeText);
    ref.read(voiceTurnLatencyTrackerProvider.notifier).recordAgentReplyDone();

    if (_vasAgentVoiceReplyHandled) {
      _log.fine(
        '[VAS_VOICE] lk.chat final — TTS already handled via transcription',
      );
      _injectAgentStreamingTailIfNeeded(completeText);
      _updateAgentStreamingUi(completeText, finalize: true);
      _vasTranscriptionAdapter?.notifyChatFinalReceived();
      await _agentTtsStreamer.fallbackSpeakIfNeeded(completeText);
      return;
    }

    _vasTranscriptionAdapter?.notifyChatFinalReceived();

    _log.info('[VAS_VOICE] lk.chat fallback — transcription did not start TTS');
    await _handleStreamingAgentVoiceReply(reader, preloadedText: completeText);
  }

  void _injectAgentStreamingTailIfNeeded(String completeText) {
    _agentTtsStreamer.injectTailIfNeeded(completeText);
  }

  /// Stream lk.chat deltas into local TTS (fallback when transcription absent).
  Future<void> _handleStreamingAgentVoiceReply(
    TextStreamReader reader, {
    String? preloadedText,
  }) async {
    if (_vasAgentVoiceReplyHandled) {
      _log.fine('[VAS_VOICE] lk.chat stream ignored — reply already handled');
      return;
    }
    _vasAgentVoiceReplyHandled = true;

    final textBuffer = StringBuffer();
    if (preloadedText != null) {
      textBuffer.write(preloadedText);
    }

    final deltaController = StreamController<String>();
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    final suppressNotification = overlay.suppressPassiveChatUi;

    final speakFuture = ref
        .read(ttsAudioServiceProvider.notifier)
        .speakStream(deltaController.stream);

    try {
      if (preloadedText == null) {
        await for (final chunk in reader) {
          if (!ref.mounted) {
            break;
          }
          final delta = utf8.decode(chunk.content.toList());
          if (delta.isEmpty) {
            continue;
          }
          textBuffer.write(delta);
          final cumulative = textBuffer.toString().trim();
          if (cumulative.isEmpty) {
            continue;
          }

          _appendTranscriptionChunk(
            from: 'agent',
            text: cumulative,
            flushToOverlay: false,
          );
          overlay.replaceAgentReplyPlaceholder(
            cumulative,
            suppressNotification: suppressNotification,
            finalize: false,
          );

          if (delta.isNotEmpty) {
            deltaController.add(delta);
          }
        }
      } else {
        final cumulative = preloadedText.trim();
        if (cumulative.isNotEmpty) {
          overlay.replaceAgentReplyPlaceholder(
            cumulative,
            suppressNotification: suppressNotification,
            finalize: false,
          );
        }
        if (preloadedText.isNotEmpty) {
          deltaController.add(preloadedText);
        }
      }
    } finally {
      await deltaController.close();
    }

    final completeText = textBuffer.toString().trim();
    if (completeText.isEmpty) {
      overlay.cancelAgentReplyPlaceholder();
      return;
    }

    if (kDebugMode) {
      _log.info('[CHAT] Agent voice stream complete: "$completeText"');
    }
    overlay.replaceAgentReplyPlaceholder(
      completeText,
      suppressNotification: suppressNotification,
      finalize: true,
    );
    overlay.settleLiveCinematicReply();
    overlay.scrubAgentThinkingOrphans();

    final handle = await speakFuture;
    await handle.done;
    if (ref.mounted) {
      overlay.settleLiveCinematicReply();
      overlay.scrubAgentThinkingOrphans();
    }
  }

  // ===========================================================================
  // Utterance buffering
  // ===========================================================================

  void _appendTranscriptionChunk({
    required String from,
    required String text,
    bool flushToOverlay = true,
  }) {
    final incoming = text.trim();
    if (incoming.isEmpty) {
      return;
    }

    if (from != 'user') {
      // The agent is answering — the in-flight query no longer needs a resend.
      _clearPendingChatOnAgentReply();
    }

    _utteranceFlushTimer?.cancel();
    _utteranceFlushTimer = null;

    if (_currentSpeaker != null && _currentSpeaker != from) {
      _commitCurrentUtterance();
    }

    _currentSpeaker = from;
    _currentUtteranceBuffer = incoming; // LiveKit sends cumulative — replace
    _currentUtteranceFlushToOverlay = flushToOverlay;

    _utteranceFlushTimer = Timer(LiveKitConfig.utteranceFlushTimeout, () {
      _commitCurrentUtterance();
    });
  }

  /// Flush the current utterance buffer to the chat overlay and transcription log.
  void _commitCurrentUtterance() {
    _utteranceFlushTimer?.cancel();
    _utteranceFlushTimer = null;

    final speaker = _currentSpeaker;
    final text = _currentUtteranceBuffer.trim();
    final flushToOverlay = _currentUtteranceFlushToOverlay;

    _currentUtteranceBuffer = '';
    _currentSpeaker = null;
    _currentUtteranceFlushToOverlay = true;

    if (speaker == null || text.isEmpty) {
      return;
    }

    if (flushToOverlay) {
      try {
        final overlay = ref.read(chatOverlayNotifierProvider.notifier);
        final msg = speaker == 'user'
            ? overlaychat.ChatMessage.user(content: text, sessionId: _sessionId)
            : overlaychat.ChatMessage.ai(content: text, sessionId: _sessionId);
        overlay.addMessage(
          msg,
          suppressNotification:
              (speaker == 'agent' && _lastInputWasVoice) ||
              (speaker == 'agent' && overlay.suppressPassiveChatUi),
        );
      } catch (e) {
        _log.fine('[FLUSH] Chat overlay add failed: $e');
      }
    }

    if (_sessionId != null && _sessionStart != null) {
      final nowMs = DateTime.now().difference(_sessionStart!).inMilliseconds;
      _pendingChunks.add(
        TranscriptionChunk(tMs: nowMs, from: speaker, text: text),
      );
      _persistPendingTranscriptChunks().catchError((e) {
        _log.fine('[FLUSH] Chunk flush error: $e');
      });
    }
  }

  Future<void> _persistPendingTranscriptChunks() async {
    _sessionFlushTimer?.cancel();
    _sessionFlushTimer = null;

    if (_sessionId == null || _sessionStart == null || _pendingChunks.isEmpty) {
      return;
    }

    final toWrite = List<TranscriptionChunk>.from(_pendingChunks);
    _pendingChunks.clear();

    try {
      await _userPrefs.appendLkSessionChunks(_sessionId!, toWrite);
      try {
        ref.invalidate(transcriptionSessionProvider(_sessionId!));
        ref.invalidate(transcriptionIndexProvider);
      } catch (_) {}
    } catch (e) {
      _log.fine('[FLUSH] appendLkSessionChunks error: $e');
    }
  }
}

/// Bridges [VasTranscriptionStreamAdapter] callbacks into the LiveKit mixin.
final class _LiveKitTranscriptionCallbacks
    implements VasTranscriptionStreamCallbacks {
  const _LiveKitTranscriptionCallbacks(this._host);

  final LiveKitController _host;

  @override
  void onAgentTranscriptionUpdate({
    required String segmentId,
    required String cumulativeText,
    required String deltaText,
  }) {
    _host._onAgentTranscriptionStreamUpdate(
      segmentId: segmentId,
      cumulativeText: cumulativeText,
      deltaText: deltaText,
    );
  }

  @override
  void onAgentTranscriptionSegmentEnd({
    required String segmentId,
    required String finalText,
  }) {
    unawaited(
      _host._onAgentTranscriptionSegmentEnd(
        segmentId: segmentId,
        finalText: finalText,
      ),
    );
  }

  @override
  void onCloudAgentTranscriptionUpdate({
    required String cumulativeText,
    required String segmentId,
    required bool isNewSegment,
  }) {
    _host._onCloudAgentTranscriptionUpdate(
      cumulativeText: cumulativeText,
      segmentId: segmentId,
      isNewSegment: isNewSegment,
    );
  }

  @override
  void onUserTranscriptionUpdate({
    required String cumulativeText,
    bool isFinal = false,
    bool newBubble = false,
  }) {
    // Hybrid: the cloud transcript; full on-device feeds this from the
    // Whisper bubble instead.
    _host.ref.read(conversationCaptionsProvider).onUserWords(cumulativeText);
    _host._onUserTranscriptionStreamUpdate(
      cumulativeText: cumulativeText,
      isFinal: isFinal,
      newBubble: newBubble,
    );
  }
}
