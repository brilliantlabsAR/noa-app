part of 'package:noa/services/voice_activity_service.dart';

/// Ending a user turn after EOT and the hybrid manual-turn protocol
/// with the agent (open, commit, seal or cancel).
mixin _VasHybridTurnMixin on _$VoiceActivityService, VasStateMixin {
  @override
  Future<void> _finishUserTurnAfterEotBody({
    required String reason,
    required bool continueListening,
  }) async {
    _vadBuffer.clear();
    final sttNotifier = ref.read(sttAudioServiceProvider.notifier);
    final finishing = sttNotifier.isFinishing;
    final sttActive = ref.read(sttAudioServiceProvider);
    final pcm = _pcmForSmartTurnEot(sttNotifier);

    // The policy's own speech clock: its last confident frame and the silence
    // run that followed. The latency box measures the decision on the frames
    // it was made on; the stamps survive a split or veto, so a silent clip B
    // still reports clip A's last word.
    final lastVoicedAt = _policyLastVoicedAt ?? _lastStrongSpeechAt;
    final silenceStartedAt =
        _policySilenceStartedAt ?? _smartTurnPauseStartedAt;
    final speechEvidence =
        SmartTurnLocalEndpointing.hasSpeechEvidenceForWhisper(
          bargeSeeded: _turnSeededByBarge,
          strongVoicedMs: _smartTurnVoicedMs,
          softVoicedFrames: _softVoicedFramesSinceEotReset,
          minStrongMs: PipelineConfig.sttMinStrongVoicedMsForTurn,
          minSoftFrames: PipelineConfig.sttMinSoftVoicedFramesForTurn,
        );
    // Weak: the text is the only sign of speech, or every voiced frame sat
    // under the route's barge floor (a voice across the room, a TV). Logged
    // only — a weak turn is transcribed and sent like any other.
    final weakSpeechEvidence =
        !_turnSeededByBarge &&
        (!speechEvidence || _turnPeakVoicedRms < _interruptionRmsFloor());
    if (!continueListening) {
      _log.info(
        '[VAS] EOT speech evidence ($reason): strong=${_smartTurnVoicedMs}ms '
        'soft=$_softVoicedFramesSinceEotReset frames '
        'peakRms=${_turnPeakVoicedRms.toStringAsFixed(4)} '
        'bargeSeeded=$_turnSeededByBarge → '
        '${speechEvidence ? (weakSpeechEvidence ? 'weak' : 'ok') : 'none'}',
      );
    }

    // Read before the reset below clears them.
    final lexicalReopenWithoutCarry = _lexicalReopenWithoutCarry;
    final voicedMsSinceReopen = _smartTurnVoicedMs;
    final bargeSeeded = _turnSeededByBarge;
    _resetSmartTurnEotState();
    if (continueListening) {
      // Pause-resume split: this is not the end of the turn, so carry the mark
      // into clip B. Clip B's own speech overwrites it; if clip B turns out to
      // be silence, clip A's last word is still the truthful end of speech —
      // without this the final EOT has no mark at all and the ladder reads "—".
      _lastStrongSpeechAt = _lastStrongSpeechAt ?? lastVoicedAt;
    } else {
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordUserSpeechEndEot(
            reason: reason,
            lastVoicedAt: lastVoicedAt,
            silenceStartedAt: silenceStartedAt,
            speechProb: _smartTurnPolicyVoicedProb(),
          );
    }

    // Pause-resume must yield too — Whisper must not race TTS on NPU.
    if (_isAgentSpeechBlockingSmartTurnCommit()) {
      if (continueListening) {
        _log.info('[VAS] pause-resume suppressed — agent owns turn ($reason)');
        return;
      }
      _log.info('[VAS] EOT held — agent still speaking ($reason)');
      ref.read(voiceTurnLatencyTrackerProvider.notifier).recordEotReopened();
      if (ref.read(voiceSessionModeProvider) ==
          VoiceSessionMode.hybridListening) {
        sttNotifier.startHybridUtteranceCapture();
      } else if (sttActive && !finishing) {
        sttNotifier.startAccumulation(clearHeldText: false);
      }
      return;
    }

    // Hybrid capture uses SttAudioService as a PCM bucket (state=true) with
    // no Whisper. Must commit_turn before the full-on-device STT branch,
    // or LiveKit never gets the turn.
    final mode = ref.read(voiceSessionModeProvider);
    final hybridPcmBucket =
        mode == VoiceSessionMode.hybridListening ||
        (mode.usesCloudAgentSpeech &&
            sttActive &&
            !VasCapability.isOnDeviceSpeechSupported());
    if (hybridPcmBucket) {
      if (mode == VoiceSessionMode.hybridListening) {
        await _syncHybridManualTurnsIfNeeded(reason: 'eot_$reason');
        _openHybridManualTurnIfNeeded();
      }
      if (continueListening) {
        // New local clip so later words are not mixed into A — do not
        // commit_turn while the user may still be talking.
        try {
          sttNotifier.startHybridUtteranceCapture();
        } catch (e) {
          _log.warning('[VAS] pause-resume clip B capture: $e');
        }
        _log.info(
          '[VAS] pause-resume split — clip B open, no commit_turn '
          '(pcm=${pcm.length})',
        );
        _resetSmartTurnEotState();
        return;
      }
      // The cloud transcript is live (Soniox streams while the user talks), so
      // a mid-sentence end is caught before `commit_turn` — nothing to undo.
      final cloudTranscript = ref
          .read(liveKitControllerProvider.notifier)
          .hybridCloudUserTranscript;
      if (SmartTurnLocalEndpointing.shouldVetoCommit(
        enabled:
            PipelineConfig.smartTurnLexicalHoldEnabled &&
            mode == VoiceSessionMode.hybridListening,
        transcript: cloudTranscript,
        vetoCount: _hybridLexicalVetoCount,
      )) {
        _hybridLexicalVetoCount++;
        final vetoKind = SmartTurnLocalEndpointing.commitVetoKind(
          cloudTranscript,
        );
        _log.info(
          '[VAS] Commit veto (hybrid $reason, $vetoKind) — "$cloudTranscript" '
          'is not a finished request; no commit_turn, '
          '${PipelineConfig.smartTurnLexicalHoldFloorMs}ms lexical floor',
        );
        ref
            .read(voiceTurnLatencyTrackerProvider.notifier)
            .recordEotReopened(vetoKind: vetoKind);
        // The capture keeps accumulating: the eventual commit still flushes
        // the whole turn's PCM to the uplink.
        _resetSmartTurnEotState();
        _localUserTurnOpenedAt = DateTime.now();
        _ensureSmartTurnPolicy();
        _smartTurnPolicy!.armLexicalHold(
          floorMs: PipelineConfig.smartTurnLexicalHoldFloorMs,
        );
        return;
      }
      var sealed = false;
      if (_clientOwnsHybridManualEot()) {
        _log.info(
          '[VAS] hybrid smart-turn COMMIT ($reason, pcm=${pcm.length}, '
          'manualConfigured=$_hybridManualTurnsConfigured, '
          'continueListening=$continueListening)',
        );
        sealed = await _commitHybridSmartTurn(pcm, notifyCoordinator: true);
      } else if (mode == VoiceSessionMode.hybridListening) {
        // Recover with commit if mic restart wiped local flags but STT painted.
        // Never for a realtime agent: it ends turns itself, rejects
        // commit_turn, and the cancel_turn that follows clears what the user
        // has said so far.
        final cloudText = ref
            .read(liveKitControllerProvider.notifier)
            .hybridCloudUserTranscript
            .trim();
        if (cloudText.isNotEmpty && !VasCapability.realtimeAgentSession) {
          _log.warning(
            '[VAS] hybrid EOT: recover commit after local flag miss '
            '(cloudSttChars=${cloudText.length}, pcm=${pcm.length})',
          );
          _hybridManualTurnsConfigured = true;
          _openHybridManualTurnIfNeeded();
          sealed = await _commitHybridSmartTurn(pcm, notifyCoordinator: true);
        } else {
          _log.info(
            '[VAS] hybrid EOT without manual turns ($reason) — '
            'automatic endpointing',
          );
        }
      } else {
        _log.info(
          '[VAS] cloud hybrid-bucket EOT ($reason) — '
          'no local Whisper; latch silence',
        );
      }
      // Do not arm a new bucket immediately — leftover tails would become
      // the next turn. Post-response / barge onset starts capture again.
      final coordAfterCommit = ref.read(conversationCoordinatorProvider);
      if (sealed) {
        try {
          sttNotifier.cancel();
        } catch (_) {}
      } else if (coordAfterCommit == ConversationPhase.awaitingUserSpeech) {
        try {
          sttNotifier.cancel();
        } catch (_) {}
        _rearmHybridListeningTurn(reason: 'commit_not_sealed');
      }
      // Stop Android no-Whisper finishTranscribeAndSend spam after seal.
      _hybridSilenceEotLatched = true;
      return;
    }

    if (sttActive && !finishing) {
      String? selfBargeEchoReference;
      if (!continueListening) {
        final suspectSelfBarge =
            SmartTurnLocalEndpointing.shouldDropLikelySelfBarge(
              bargeSeeded: bargeSeeded,
              graceEndedShort: _bargeGraceEndedShort,
              acceptedSidScore: _acceptedBargeSidScore,
              maxSidScore: SpeakerIdConstants.selfBargeMaxSidScore,
            );
        final acceptedScore = _acceptedBargeSidScore;
        _bargeGraceEndedShort = false;
        _acceptedBargeSidScore = null;
        if (suspectSelfBarge) {
          // SID and speech length alone also catch real interrupts (field
          // 10-08: 0.183 / 0.241). Transcribe; STT drops it only when the
          // text is Noa's own words, empty text re-arms as before.
          selfBargeEchoReference = ref
              .read(ttsAudioServiceProvider.notifier)
              .recentSpokenText;
          _log.info(
            '[VAS] Possible self-barge '
            '(sid=${acceptedScore?.toStringAsFixed(3)}, little speech after '
            'cut) — transcribing, dropped only if it is Noa\'s words',
          );
        }
      }
      // Wake turn with nothing spoken after the phrase: the capture is the
      // conversing chime plus room tone, and Whisper hallucinates on it.
      if (SmartTurnLocalEndpointing.shouldAbandonTurnWithoutSpeechEvidence(
        continueListening: continueListening,
        speechEvidence: speechEvidence,
        hasHeldText: sttNotifier.hasOpenTurnHeldText,
        hasWakeTurnLiveText: sttNotifier.hasWakeTurnLiveText,
      )) {
        _abandonEmptyUserTurn(reason: '$reason, no speech evidence');
        return;
      }
      final heldOnly = SmartTurnLocalEndpointing.shouldSendHeldTextWithoutClip(
        continueListening: continueListening,
        voicedMsSinceReopen: voicedMsSinceReopen,
        minResumeSpeechMs: PipelineConfig.smartTurnLexicalResumeMinSpeechMs,
        bargeSeeded: bargeSeeded,
        hasHeldText: sttNotifier.hasOpenTurnHeldText,
        lexicalReopenWithoutCarry: lexicalReopenWithoutCarry,
      );
      _log.info(
        '[VAS] User finished speaking → '
        '${heldOnly ? 'sending held text (reopened clip had no speech)' : 'transcribing'} '
        '($reason, pcm=${pcm.length}, continueListening=$continueListening)',
      );
      if (!continueListening) {
        // STT stops accumulating while Whisper decodes — keep what the user
        // says meanwhile for the next turn's prefill.
        _postCommitCarry.start();
      }
      await sttNotifier.finishTranscribeAndSend(
        continueListening: continueListening,
        heldOnly: heldOnly,
        selfBargeEchoReference: selfBargeEchoReference,
      );
      if (!continueListening && sttNotifier.lastFinishLexicalVeto) {
        _resumeAfterLexicalVeto(reason);
      }
      return;
    }
    if (finishing || _awaitingAgentReply) {
      _log.fine(
        '[VAS] userSpeaking: silence while STT finishing or '
        'awaiting agent — holding phase',
      );
      return;
    }
    _log.info(
      '[VAS] userSpeaking: STT inactive + silence → re-arming coordinator',
    );
    ref.read(conversationCoordinatorProvider.notifier).rearmForNextUtterance();
  }

  /// The transcript ended mid-sentence ("…fly to", "um"), so STT held it
  /// instead of sending. Reopen the turn once under the policy's lexical floor
  /// (AppleSDK eaaa928 B4); words said during the decode come back from the
  /// post-commit carry.
  void _resumeAfterLexicalVeto(String reason) {
    final stt = ref.read(sttAudioServiceProvider.notifier);
    final coord = ref.read(conversationCoordinatorProvider);
    final turnOpen =
        coord == ConversationPhase.userSpeaking ||
        coord == ConversationPhase.awaitingUserSpeech ||
        coord == ConversationPhase.postResponse;
    if (state.phase != VoiceActivityPhase.conversing ||
        !turnOpen ||
        _isAgentSpeechBlockingSmartTurnCommit()) {
      _log.info(
        '[VAS] Lexical veto ($reason) — turn no longer open '
        '(phase=${coord.name}); sending held text',
      );
      _postCommitCarry.clear();
      unawaited(stt.dispatchHeldText());
      return;
    }
    final carried = _postCommitCarry.takeOlderThan(0);
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .recordEotReopened(vetoKind: stt.lastFinishVetoKind);
    _resetSmartTurnEotState();
    _lexicalReopenWithoutCarry = carried.isEmpty;
    _localUserTurnOpenedAt = DateTime.now();
    stt.resumeAfterLexicalVeto(carried);
    _ensureSmartTurnPolicy();
    _smartTurnPolicy!.armLexicalHold(
      floorMs: PipelineConfig.smartTurnLexicalHoldFloorMs,
    );
    _log.info(
      '[VAS] Lexical veto ($reason) — turn reopened, '
      '${PipelineConfig.smartTurnLexicalHoldFloorMs}ms lexical floor '
      '(carry=${carried.length ~/ 16} ms)',
    );
  }

  bool _isSmartTurnReadyForManualTurns() {
    // A realtime agent ends turns itself (provider voice detection) and has
    // no commit_turn: Smart Turn must not own end-of-turn there.
    if (VasCapability.realtimeAgentSession) {
      return false;
    }
    final modelReady =
        ref.read(modelRegistryProvider)[ModelId.smartTurn]?.isReady ?? false;
    return SmartTurnDetector.isReadyForManualEndpointing(
      modelReady: modelReady,
    );
  }

  /// Hybrid + Smart Turn DNN ready → may opt into / keep using manual EOT.
  @override
  bool _shouldUseHybridManualTurns() {
    return HybridManualTurnAuthority.mayConfigureManual(
      mode: ref.read(voiceSessionModeProvider),
      smartTurnReady: _isSmartTurnReadyForManualTurns(),
    );
  }

  /// Client owns hybrid EOT while manual is configured or Smart Turn is ready.
  @override
  bool _clientOwnsHybridManualEot() {
    return HybridManualTurnAuthority.mustCommitTurn(
      mode: ref.read(voiceSessionModeProvider),
      manualConfigured: _hybridManualTurnsConfigured,
      smartTurnReady: _isSmartTurnReadyForManualTurns(),
    );
  }

  @override
  Future<void> _syncHybridManualTurnsIfNeeded({required String reason}) async {
    if (!_shouldUseHybridManualTurns()) {
      return;
    }
    if (_hybridManualTurnsConfigured) {
      return;
    }
    final lk = ref.read(liveKitControllerProvider);
    if (lk.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    try {
      final result = await ref
          .read(agentRpcClientProvider.notifier)
          .configureTurns(AgentTurnDetection.manual);
      _log.info('[VAS] configure_turns(manual) ($reason): $result');
      if (!AgentRpcClient.isFailure(result)) {
        _hybridManualTurnsConfigured = true;
      }
    } catch (e) {
      _log.warning('[VAS] configure_turns(manual) ($reason): $e');
    }
  }

  /// Smart Turn left ready — revert agent to automatic so we do not hang
  /// without commit_turn.
  ///
  /// Always pushes `automatic` on hybrid even if the local flag was never set
  /// (join-time configure_turns(manual) via LiveKit can race ahead of VAS).
  @override
  Future<void> _revertHybridManualTurnsIfNeeded({
    required String reason,
  }) async {
    final mode = ref.read(voiceSessionModeProvider);
    if (mode != VoiceSessionMode.hybridListening) {
      _hybridTurnOpen = false;
      _pendingHybridTurnSeq = null;
      _hybridManualTurnsConfigured = false;
      return;
    }
    final wasConfigured = _hybridManualTurnsConfigured;
    await _cancelHybridManualTurnIfNeeded(reason: 'revert_$reason');
    final lk = ref.read(liveKitControllerProvider);
    if (lk.roomStatus == RoomConnectionStatus.connected) {
      try {
        final result = await ref
            .read(agentRpcClientProvider.notifier)
            .configureTurns(AgentTurnDetection.automatic);
        _log.info(
          '[VAS] configure_turns(automatic) ($reason, '
          'wasConfigured=$wasConfigured): $result',
        );
      } catch (e) {
        _log.warning('[VAS] configure_turns(automatic) ($reason): $e');
      }
    }
    _hybridManualTurnsConfigured = false;
  }

  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  Future<void> _prepareHybridListenTurn({required String reason}) async {
    await _syncHybridManualTurnsIfNeeded(reason: reason);
    _openHybridManualTurnIfNeeded();
  }

  @override
  void _openHybridManualTurnIfNeeded() {
    if (!_clientOwnsHybridManualEot()) {
      return;
    }
    unawaited(_syncHybridManualTurnsIfNeeded(reason: 'open_turn'));
    if (_hybridTurnOpen && _pendingHybridTurnSeq != null) {
      return;
    }
    _hybridTurnSeq += 1;
    _pendingHybridTurnSeq = _hybridTurnSeq;
    _hybridTurnOpen = true;
    _hybridLexicalVetoCount = 0;
    _hybridTurnOpenedAt = DateTime.now();
    _localUserTurnOpenedAt = _hybridTurnOpenedAt;
    _lastStrongSpeechAt = DateTime.now();
    try {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .clearCloudUserTranscriptProgress();
    } catch (_) {}
    _log.info('[VAS] hybrid manual turn open turn_seq=$_pendingHybridTurnSeq');
  }

  /// Re-open hybrid capture + manual turn after a commit the agent ignored.
  @override
  void _rearmHybridListeningTurn({required String reason}) {
    if (ref.read(voiceSessionModeProvider) !=
        VoiceSessionMode.hybridListening) {
      return;
    }
    if (state.phase != VoiceActivityPhase.conversing) {
      return;
    }
    _awaitingAgentReply = false;
    _resetSmartTurnEotState();
    _smartTurnPolicy?.reset();
    _smartTurnVoicedMs = 0;
    _smartTurnCommitInFlight = false;
    try {
      ref.read(sttAudioServiceProvider.notifier).startHybridUtteranceCapture();
    } catch (e) {
      _log.warning('[VAS] hybrid re-arm capture ($reason): $e');
    }
    _openHybridManualTurnIfNeeded();
    _hybridEmptySttCommitSkips = 0;
    _log.info('[VAS] Hybrid listen re-armed ($reason)');
  }

  /// Returns true when `commit_turn` sealed the cloud turn.
  ///
  /// When [notifyCoordinator] is false (pause-resume split), stay in
  /// [ConversationPhase.userSpeaking] so uplink stays open for clip B.
  Future<bool> _commitHybridSmartTurn(
    List<double> pcm, {
    bool notifyCoordinator = true,
  }) async {
    if (!_clientOwnsHybridManualEot()) {
      _log.info(
        '[VAS] hybrid EOT skipped commit_turn — manual not configured '
        '(configured=$_hybridManualTurnsConfigured); '
        'leaving automatic endpointing',
      );
      return false;
    }
    final sttText = ref
        .read(liveKitControllerProvider.notifier)
        .hybridCloudUserTranscript;
    if (sttText.isEmpty) {
      _hybridEmptySttCommitSkips++;
      if (_hybridEmptySttCommitSkips < 2 && pcm.isNotEmpty) {
        _resetSmartTurnEotState();
        _smartTurnPolicy?.reset();
        _log.warning(
          '[VAS] hybrid COMMIT held — no cloud STT yet (pcm=${pcm.length})',
        );
        return false;
      }
      if (pcm.isEmpty) {
        _log.warning(
          '[VAS] hybrid COMMIT fail-open cancel — empty STT and empty PCM',
        );
        _hybridEmptySttCommitSkips = 0;
        await _cancelHybridManualTurnIfNeeded(reason: 'empty_stt_no_pcm');
        if (notifyCoordinator) {
          try {
            ref
                .read(conversationCoordinatorProvider.notifier)
                .rearmForNextUtterance();
          } catch (_) {}
        }
        return false;
      }
      _log.warning(
        '[VAS] hybrid COMMIT fail-open — empty STT but pcm=${pcm.length}',
      );
      _hybridEmptySttCommitSkips = 0;
    } else {
      _hybridEmptySttCommitSkips = 0;
    }
    await _syncHybridManualTurnsIfNeeded(reason: 'pre_commit');
    if (!_hybridManualTurnsConfigured) {
      _log.warning(
        '[VAS] hybrid configure_turns(manual) not sticky locally — '
        'attempting commit_turn anyway',
      );
    }
    final seq = _pendingHybridTurnSeq ?? (_hybridTurnSeq + 1);
    if (_pendingHybridTurnSeq == null) {
      _hybridTurnSeq = seq;
      _pendingHybridTurnSeq = seq;
      _hybridTurnOpen = true;
    }

    try {
      await ref
          .read(liveKitControllerProvider.notifier)
          .flushHybridCommitAudio(pcm16k: pcm, reason: 'smart_turn_commit');
    } catch (e) {
      _log.warning('[VAS] hybrid COMMIT audio flush: $e');
    }
    try {
      final rpc = ref.read(agentRpcClientProvider.notifier);
      final tracker = ref.read(voiceTurnLatencyTrackerProvider.notifier);
      tracker.recordHybridCommitTurnSent();
      var result = await rpc.commitTurnWithRetry(seq);
      _log.info('[VAS] hybrid commit_turn($seq): $result');
      if (!AgentRpcClient.isFailure(result)) {
        tracker.recordHybridCommitTurnAcked();
      }
      if (AgentRpcClient.isCommitTurnRejected(result)) {
        if (_shouldUseHybridManualTurns()) {
          _hybridManualTurnsConfigured = false;
          await rpc.configureTurns(AgentTurnDetection.manual);
          _hybridManualTurnsConfigured = true;
          result = await rpc.commitTurnWithRetry(seq);
          _log.info('[VAS] hybrid commit_turn($seq) retry: $result');
        } else {
          _log.warning(
            '[VAS] hybrid commit rejected and Smart Turn not ready — '
            'reverting to automatic',
          );
          await _revertHybridManualTurnsIfNeeded(
            reason: 'commit_rejected_no_smart_turn',
          );
          return false;
        }
      }
      if (AgentRpcClient.isFailure(result)) {
        // The commit never got through (network / rejoin). Do NOT cancel:
        // cancel_turn would wipe what the user said on the server. Keep the
        // turn open under a fresh seq, so the next commit carries this audio
        // too (or, if the lost one did land, only the new audio).
        _log.warning(
          '[VAS] hybrid commit_turn($seq) not delivered — keeping the turn '
          'for the next commit ($result)',
        );
        _pendingHybridTurnSeq = null;
        unawaited(
          ref
              .read(agentRpcClientProvider.notifier)
              .deliverUserFacingMessage(
                InteractionConstants.agentRpcUnavailableTts,
                dedupeKey: 'hybrid_commit_not_delivered',
                speakOnVas: false,
              ),
        );
        if (notifyCoordinator) {
          try {
            ref
                .read(conversationCoordinatorProvider.notifier)
                .rearmForNextUtterance();
          } catch (_) {}
        }
        return false;
      }
      final committed = AgentRpcClient.isCommitTurnCommitted(result);
      if (!committed) {
        _log.warning(
          '[VAS] hybrid commit_turn did not seal — re-arming ($result)',
        );
        await _cancelHybridManualTurnIfNeeded(reason: 'commit_failed');
        if (notifyCoordinator) {
          try {
            ref
                .read(conversationCoordinatorProvider.notifier)
                .rearmForNextUtterance();
          } catch (_) {}
        }
        return false;
      }
      _hybridTurnOpen = false;
      _pendingHybridTurnSeq = null;
      unawaited(_maybeBlendLongUserUtterance(pcm));
      ref
          .read(liveKitControllerProvider.notifier)
          .notifyHybridUserTurnCommitted();
      if (notifyCoordinator) {
        try {
          ref
              .read(conversationCoordinatorProvider.notifier)
              .notifyHybridTurnCommitted();
        } catch (_) {}
      }
      return true;
    } catch (e) {
      _log.warning('[VAS] hybrid commit_turn($seq): $e');
      await _cancelHybridManualTurnIfNeeded(reason: 'commit_exception');
      return false;
    }
  }

  Future<void> _maybeBlendLongUserUtterance(List<double> pcm) async {
    if (pcm.length < SpeakerIdConstants.onlineBlendLongUtteranceMinSamples) {
      return;
    }
    final speaker = ref.read(speakerIdNotifierProvider.notifier);
    if (!speaker.isEnrolled || !speaker.modelReady) {
      return;
    }
    final window = SpeakerIdService.loudestWindow(pcm);
    if (window == null) {
      return;
    }
    try {
      final (ok, score) = await speaker.verify(
        window,
        threshold: SpeakerIdConstants.onlineBlendMinScore,
      );
      if (!ok) {
        return;
      }
      await speaker.maybeBlendHighConfidenceSample(
        pcm,
        score: score,
        glasslessPhone: _isGlasslessVasSession,
        longUtterance: true,
      );
    } catch (e, st) {
      _log.fine('[VAS] long-utterance blend skipped: $e', e, st);
    }
  }

  /// Leaving conversing with an open manual turn: commit if we have PCM,
  /// otherwise cancel. Avoids cancel-only loops while agent stays manual.
  @override
  Future<void> _sealOrCancelHybridManualTurn({required String reason}) async {
    if (_hybridSealInFlight) {
      _log.fine('[VAS] hybrid seal skipped — already in flight ($reason)');
      return;
    }
    if (!_hybridTurnOpen || !_clientOwnsHybridManualEot()) {
      await _cancelHybridManualTurnIfNeeded(reason: reason);
      return;
    }
    if (ref.read(voiceSessionModeProvider) !=
        VoiceSessionMode.hybridListening) {
      await _cancelHybridManualTurnIfNeeded(reason: reason);
      return;
    }
    final stt = ref.read(sttAudioServiceProvider.notifier);
    final pcm = _pcmForSmartTurnEot(stt);
    if (pcm.isEmpty) {
      await _cancelHybridManualTurnIfNeeded(reason: reason);
      return;
    }
    _hybridSealInFlight = true;
    try {
      _log.info(
        '[VAS] hybrid seal on leave ($reason, pcm=${pcm.length}) — commit_turn',
      );
      await _commitHybridSmartTurn(pcm);
      if (_hybridTurnOpen) {
        await _cancelHybridManualTurnIfNeeded(reason: '${reason}_after_commit');
      }
    } finally {
      _hybridSealInFlight = false;
    }
  }

  /// Words said over the goodbye reached the agent without a turn of their
  /// own; left there, they would be committed with the next question.
  @override
  Future<void> _clearHybridSpeechAfterGoodbye() async {
    _hybridTurnOpen = true;
    await _cancelHybridManualTurnIfNeeded(reason: 'goodbye');
  }

  Future<void> _cancelHybridManualTurnIfNeeded({required String reason}) async {
    if (!_hybridTurnOpen) {
      return;
    }
    final mode = ref.read(voiceSessionModeProvider);
    final shouldRpc = HybridManualTurnAuthority.mustCancelOpenTurn(
      mode: mode,
      manualConfigured: _hybridManualTurnsConfigured,
      turnOpen: true,
    );
    _hybridTurnOpen = false;
    _pendingHybridTurnSeq = null;
    if (!shouldRpc) {
      _log.info(
        '[VAS] hybrid cancel skipped RPC ($reason) — '
        'manualConfigured=$_hybridManualTurnsConfigured mode=${mode.name}',
      );
      return;
    }
    try {
      final result = await ref
          .read(agentRpcClientProvider.notifier)
          .cancelTurn();
      _log.info('[VAS] hybrid cancel_turn ($reason): $result');
    } catch (e) {
      _log.warning('[VAS] hybrid cancel_turn ($reason): $e');
    }
  }

  @override
  void _resetSmartTurnEotState() {
    _smartTurnPauseStartedAt = null;
    _silenceFrameCount = 0;
    _smartTurnVoicedMs = 0;
    _sawAnyVoiceSinceEotReset = false;
    _softVoicedFramesSinceEotReset = 0;
    _turnPeakVoicedRms = 0;
    _turnSeededByBarge = false;
    _lexicalReopenWithoutCarry = false;
    _hybridTurnOpenedAt = null;
    _lastStrongSpeechAt = null;
    _localUserTurnOpenedAt = null;
    _smartTurnPolicyCommittedAt = null;
    _hardCapSilenceFrames = 0;
    _policySilenceFramesSeen = 0;
    _smartTurnPolicy?.reset();
  }
}
