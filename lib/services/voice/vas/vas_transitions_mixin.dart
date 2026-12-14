part of 'package:noa/services/voice_activity_service.dart';

/// Phase transitions: wake word, VAD, conversing and listening.
mixin _VasTransitionsMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  // VasFormFillMixin
  void _cancelFormListen();
  void _showListeningHint({int delay = 400});
  // VasNoteTakingMixin
  Future<void> _cancelCapturingAmbientStt();
  bool get _isNoteTakingActive;
  // VasStandbyMixin
  void _clearStandbyWakeScoringFlags();
  bool _isStandbyAadWwGraceActive();
  void _noteStandbyWwWindowResult({required bool detected});

  // listeningVAD → listeningWakeWord
  @override
  void _transitionToWakeWord({bool bargeIn = false}) {
    // FIX #8: Guard against re-entrant calls within a single _runVadAndTurnTracking pump.
    // Without this, multiple speech chunks in one pump could each hit the
    // vadOnsetFrames threshold and call _transitionToWakeWord more than once,
    // corrupting _wwBuffer and resetting _wwStartedAt mid-detection.
    if (_speechOnsetConfirmed) {
      return;
    }
    if (!bargeIn && _isNoteTakingActive) {
      return;
    }

    _wwConsecutiveAboveThreshold = 0;
    _wwPeakProbThisWindow = 0.0;
    _wwPrefillSamplesAtOnset = 0;
    _wwChunksScoredThisWindow = 0;
    _wwThresholdAtOnset = _isStandbyAadWwGraceActive()
        ? _standbyGraceWakeWordThreshold()
        : _idleWakeWordThreshold();
    _idleSilenceFrameCount = 0;
    _postTransitionSilenceFrames = 0; // no longer needed once real speech seen
    _speechFrameCount = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
    _setSpeechOnsetConfirmed(true);
    _wwStartedAt = DateTime.now();
    if (_standbyAadVoiceWake || _isStandbyAadWwGraceActive()) {
      _aadStandbyWwSilenceHoldUntil = DateTime.now().add(
        StandbyConfig.aadWwSilenceHold,
      );
    }
    _wwBuffer.clear();
    if (bargeIn) {
      _wwBuffer.clear();
      const preFill = PipelineConfig.wwInterruptionPreFillSamples;
      final recent = _recentAudio.toList();
      if (recent.length > preFill) {
        _wwBuffer.addAll(recent.sublist(recent.length - preFill));
      } else {
        _wwBuffer.addAll(recent);
      }
      _log.info(
        '[VAS] Barge-in speech onset → Hey Noa '
        '(wwPrefill=${_wwBuffer.length} samples, chunk=#$_micChunkCount)',
      );
    } else {
      // Full recent ring prefill; do not arm wake_word reset on VAD onset.
      _wwBuffer.addAll(_recentAudio.toList());
      _wwPrefillSamplesAtOnset = _wwBuffer.length;
      _log.info(
        '[VAS] Speech onset → listening for wake word '
        '(wwPrefill=$_wwPrefillSamplesAtOnset samples, chunk=#$_micChunkCount)',
      );
    }
  }

  // listeningWakeWord → listeningVAD
  @override
  void _transitionToVAD() {
    if (_speechOnsetConfirmed) {
      _noteStandbyWwWindowResult(detected: false);
      _wwPeakProbThisWindow = 0.0;
    } else {
      _noteStandbyWwWindowResult(detected: false);
    }
    _speechFrameCount = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
    _idleSilenceFrameCount = 0;
    _bargeInWakeWordMode = false;
    _bargeInWwGateOpen = false;
    _setSpeechOnsetConfirmed(false);
    _wwStartedAt = null;
    _wwThresholdAtOnset = null;
    _wwConsecutiveAboveThreshold = 0;
    // Keep post-standby WW grace across failed windows so retries stay at 0.5
    // and do not require a long silence before the next onset.
    if (!_isStandbyAadWwGraceActive()) {
      _clearStandbyWakeScoringFlags();
    } else {
      _aadStandbyWwSilenceHoldUntil = null;
    }
    _wwBuffer.clear();
    _vadNeedsReset = true;
    _stopCapturingInterruptionSpeech();
  }

  // ── Wake Word ─────────────────────────────────────────────────

  Duration _effectiveWwWallClockTimeout() {
    if (_aadStandbyWwSilenceHoldUntil != null) {
      return StandbyConfig.aadWwSilenceHold + const Duration(seconds: 4);
    }
    return _wwWallClockTimeout;
  }

  @override
  Future<void> _processWakeWord({bool bargeIn = false}) async {
    // AAD empty-prewake: keep filling WW buffer until wall-clock arms.
    if (!bargeIn &&
        _speechOnsetConfirmed &&
        _wwStartedAt == null &&
        _isStandbyAadWwGraceActive()) {
      // Live PCM already appends to [_wwBuffer] (arm prefilled the ring) —
      // re-adding the ring tail here duplicated samples into the stateful model.
      return;
    }
    // Wall-clock timeout: if WW never fires within 5s of speech onset,
    // force-reset to VAD. Prevents being stuck in WW mode when the user
    // speaks slowly or pauses mid-phrase (silence counter alone isn't enough).
    if (_wwStartedAt != null &&
        DateTime.now().difference(_wwStartedAt!) >=
            _effectiveWwWallClockTimeout()) {
      if (bargeIn) {
        // Legacy barge-in WW path (gate no longer opened for hybrid).
        _log.info(
          '[VAS] Barge-in WW timeout — keeping TTS '
          '(peak=${_wwPeakProbThisWindow.toStringAsFixed(3)})',
        );
        _resetBargeInState();
        _stopCapturingInterruptionSpeech();
        _wwNeedsReset = true;
        return;
      }
      _log.info(
        '[VAS] WW wall-clock timeout '
        '(${_effectiveWwWallClockTimeout().inSeconds}s) → back to VAD',
      );
      _transitionToVAD();
      return;
    }

    _trimListeningWwBuffer();

    // Barge-in scores with 50% overlap. Idle + post-standby use contiguous
    // chunks: the WW model is streaming (RNN state across calls), so a 640
    // stride fed every sample twice and collapsed post-AAD scores (~0.2).
    final stride = bargeIn
        ? StandbyConfig.aadPrewakeWwStrideSamples
        : _wwChunkSamples;

    while (_wwBuffer.length >= _wwChunkSamples) {
      final raw = _wwBuffer.sublist(0, _wwChunkSamples);
      // The buffer tail is the newest mic sample, so this chunk ends here.
      final chunkEndAbs =
          _micSamplesTotal - (_wwBuffer.length - _wwChunkSamples);
      _wwBuffer.removeRange(0, stride);

      final gained = Float32List(_wwChunkSamples);
      for (int i = 0; i < raw.length; i++) {
        gained[i] = (raw[i] * PipelineConfig.wwSoftwareGain).clamp(-1.0, 1.0);
      }
      _wwChunksScoredThisWindow++;
      // Standby wake recorder is a standby-session debug artifact — barge-in
      // scoring must not append (overlap would double samples anyway).
      if (!bargeIn) {
        ref
            .read(standbyWakeRecorderProvider.notifier)
            .appendWwModelPcm(
              StandbyWakeRecorder.floatSamplesToPcm16(gained.toList()),
            );
      }

      try {
        final inputJson = <String, dynamic>{
          'audio': qlipInferAudioInputFromFloat32(gained),
          if (_wwNeedsReset) 'reset_state': true,
        };
        final result = await QlipSdk.infer(
          modelName: _wwModel,
          inputJson: inputJson,
        );
        _wwNeedsReset = false;

        final prob =
            (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
        if (prob > _wwPeakProbThisWindow) {
          _wwPeakProbThisWindow = prob;
        }
        ref.read(vasMicPipelineMonitorProvider.notifier).noteWakeWord(prob);
        final wwTh = bargeIn
            ? _effectiveBargeInWakeWordThreshold()
            : _effectiveWakeWordThreshold();
        // False AAD wake: peak stuck near floor — close WW early vs full 8s.
        // In capturing mode, do not abort as false noise if the user is actively speaking continuous
        // ambient speech — allow the full 2s capturing WW window to complete and transition
        // to note-taking if no "Hey Noa" was spoken.
        final isCapturingContinuousSpeech =
            !bargeIn &&
            ref.read(liveKitControllerProvider).sessionPhase ==
                SessionPhase.capturing &&
            _silenceFrameCount < PipelineConfig.silenceFrames;

        if (!bargeIn &&
            !isCapturingContinuousSpeech &&
            _standbyAadVoiceWake &&
            _wwStartedAt != null &&
            _wwChunksScoredThisWindow >=
                StandbyConfig.aadWwEmptyAbortMinChunks &&
            DateTime.now().difference(_wwStartedAt!) >=
                StandbyConfig.aadWwEmptyAbortMinListen &&
            _wwPeakProbThisWindow < StandbyConfig.aadWwEmptyAbortMaxPeak) {
          _log.info(
            '[VAS] AAD WW empty early abort '
            '(peak=${_wwPeakProbThisWindow.toStringAsFixed(3)}, '
            'chunks=$_wwChunksScoredThisWindow, '
            'listened=${DateTime.now().difference(_wwStartedAt!).inMilliseconds}ms) '
            '→ VAD',
          );
          _transitionToVAD();
          return;
        }

        if (prob >= wwTh) {
          if (bargeIn) {
            if (_capturingInterruptionSpeech &&
                _interruptionWwSpeechOffset == null) {
              _interruptionWwSpeechOffset = _interruptionSpeechBuffer.length;
            }
            _wwConsecutiveAboveThreshold++;
            const requiredBargeIn =
                PipelineConfig.wwInterruptionConsecutiveChunks;
            if (_wwConsecutiveAboveThreshold < requiredBargeIn) {
              continue;
            }
            _wwConsecutiveAboveThreshold = 0;
            _wwStartedAt = null;
            _log.info(
              '[VAS] Barge-in wake word detected! (p=${prob.toStringAsFixed(2)}, '
              '$requiredBargeIn consecutive) — no speaker-id on barge-in',
            );
            // StageAI: wake phrase alone confirms barge-in (TTS echo makes
            // speaker-id unreliable). Idle wake still verifies.
            _wwNeedsReset = true;
            _bargeInWakeWordMode = false;
            _bargeInWwGateOpen = false;
            _setSpeechOnsetConfirmed(false);
            _wwBuffer.clear();
            await _onBargeInWakeWordAccepted();
            return;
          }
          _wwConsecutiveAboveThreshold++;
          if (_wwConsecutiveAboveThreshold == 1) {
            _wwPhraseEndCandidateAbs = chunkEndAbs;
          }
          final requiredConsecutive = _wwConsecutiveChunksRequired();
          if (_wwConsecutiveAboveThreshold >= requiredConsecutive) {
            _wwConsecutiveAboveThreshold = 0;
            _wwWakePhraseEndAbs = _wwPhraseEndCandidateAbs;
            _wwPhraseEndCandidateAbs = null;
            _wwStartedAt = null;
            _log.info(
              '[VAS] Wake word detected! '
              '(p=${prob.toStringAsFixed(2)}, '
              '$requiredConsecutive consecutive)',
            );
            // Free the NPU / restore Whisper before speaker check + turn.
            ref
                .read(visionLanguageServiceProvider.notifier)
                .preemptForVoice('wake_word');
            final speakerOk = await _verifySpeakerForWakeFire(bargeIn: false);
            if (!speakerOk) {
              _log.info('[VAS] Wake fire rejected by speaker ID (not owner)');
              _resetAfterSpeakerReject(bargeIn: false);
              return;
            }
            _wwNeedsReset = true;
            await _transitionToConversing();
            return;
          }
        } else if (!bargeIn) {
          _wwConsecutiveAboveThreshold = 0;
          _wwPhraseEndCandidateAbs = null;
        } else {
          _wwConsecutiveAboveThreshold = 0;
        }
      } catch (e) {
        scheduleUnknownNativeRecover(e, fallbackId: ModelId.wakeWord);
        _log.warning('[VAS] WW infer error: $e');
        _wwNeedsReset = false;
      }
    }
  }

  // ── Transitions ───────────────────────────────────────────────

  Future<void> _transitionToConversing() async {
    final vasQuota = ref.read(quotaNotifierProvider);
    if (isClientQuotaBlocked(quota: vasQuota)) {
      _log.warning('[VAS] Quota blocked — ignoring wake word');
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

    try {
      final encounterActive =
          ref.read(encounterControllerProvider).status != EncounterStatus.idle;
      final genesisActive = ref
          .read(chatOverlayNotifierProvider)
          .showingQuestionnaire;
      if (encounterActive || genesisActive) {
        _log.info('[VAS] Blocked transition to conversing: overlay is active.');
        return;
      }
    } catch (_) {}

    _clearStandbyWakeScoringFlags();

    // Pocket / lock: LiveKit may be down while mic+WW stayed resident.
    // Restore the room before flipping to conversing so STT/agent RPCs work.
    try {
      final roomOk = await ref
          .read(liveKitControllerProvider.notifier)
          .ensureRoomConnectedForWakeWord();
      if (!roomOk) {
        _log.warning(
          '[VAS] Wake word ignored — LiveKit not connected after soft rejoin',
        );
        unawaited(ensureCapturingListening(reason: 'ww_rejoin_failed'));
        return;
      }
    } catch (e) {
      _log.warning('[VAS] ensureRoomConnectedForWakeWord failed: $e');
      unawaited(ensureCapturingListening(reason: 'ww_rejoin_error'));
      return;
    }

    _inWakeWordPhase = false;
    _vadBuffer.clear();
    _wwBuffer.clear();
    _speechFrameCount = 0;
    _idleSilenceFrameCount = 0;
    // Reset end-of-speech silence counter so the first utterance gets a full
    // silence window. Glassless forces userSpeaking on WW entry, so stale
    // silence frames from the WW phase would otherwise shorten end-of-speech.
    _silenceFrameCount = 0;
    _wwSamplesToDiscard = _wwBlankSamples;

    state = state.copyWith(phase: VoiceActivityPhase.conversing);
    _notifyStandbyListeningStopped();

    final cloudSpeech = ref.read(voiceSessionModeProvider).usesCloudAgentSpeech;
    final hybridListening =
        ref.read(voiceSessionModeProvider) == VoiceSessionMode.hybridListening;
    if (cloudSpeech) {
      // Hybrid: cloud STT owns the turn — passive PCM for smart-turn/seg.
      // Do NOT prefill/inject the WW ring: "Hey Noa" becomes Soniox ghosts
      // ("No,", "Know.") and smart-turn commits mid-thought.
      try {
        ref
            .read(liveKitControllerProvider.notifier)
            .clearHybridUplinkPrefillForWake();
      } catch (e) {
        _log.fine('[VAS] clearHybridUplinkPrefillForWake: $e');
      }
      try {
        ref.read(sttAudioServiceProvider.notifier).cancel();
      } catch (_) {}
      ref.read(sttAudioServiceProvider.notifier).startHybridUtteranceCapture();
      if (hybridListening) {
        _wwSamplesToDiscard = PipelineConfig.wwHybridPostWakeDiscardSamples;
      }
    } else {
      // Full on-device: one STT session per conversing entry; pre-fill WW tail
      // so first words are not lost when startAccumulation clears the buffer.
      final recentList = _recentAudio.toList();
      var prefillLen = PipelineConfig.wwPostFillSamples;
      // Wake word just fired: start the prefill where the wake phrase ended,
      // so "Hey Noa" is not transcribed ("I know, oh, …", "Yeah.") while words
      // spoken right after it are kept. No live samples are discarded then.
      final phraseEnd = _wwWakePhraseEndAbs;
      _wwWakePhraseEndAbs = null;
      if (phraseEnd != null) {
        final sinceEnd = _micSamplesTotal - phraseEnd;
        // Trust the phrase end anywhere inside the ring (2 s). The old 1 s
        // limit dropped the words of a one-breath "Hey Noa, what are you
        // doing" when the fire came 1.28 s after the phrase ("We're doing.",
        // log 10-06 23:14:05). If the estimate is wrong and "Hey Noa" leaks,
        // STT strips it from the text (stripLeadingWakePhrase).
        if (sinceEnd >= 0 && sinceEnd <= _recentAudioMax) {
          prefillLen = sinceEnd;
          _wwSamplesToDiscard = 0;
          _log.info(
            '[VAS] Wake prefill cut at wake phrase end '
            '($sinceEnd samples after phrase)',
          );
        } else {
          // Phrase end is older than the ring (or ahead of the mic clock):
          // nothing to cut to — STT strips the phrase from the text instead.
          _log.info(
            '[VAS] Wake prefill cut skipped — phrase end $sinceEnd samples '
            'back; using ${PipelineConfig.wwPostFillSamples}-sample prefill',
          );
        }
      }
      final prefill = recentList.length > prefillLen
          ? recentList.sublist(recentList.length - prefillLen)
          : recentList;
      ref
          .read(sttAudioServiceProvider.notifier)
          .startAccumulationWithPrefill(
            prefill,
            afterWakeWord: phraseEnd != null,
          );
    }

    ref.read(displayControllerProvider.notifier).clearTextLock();
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyConversationEntered();
    // Glassless-only: user is already speaking after WW; phone-mic VAD often
    // never promotes awaitingUserSpeech → userSpeaking (see glassless STT discard).
    if (_isGlasslessVasSession) {
      _logUserTurnOpened('glasslessWakeWord');
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyUserSpeechDetected();
    }

    _smartTurnHoldOpenStartedAt = DateTime.now();
    _wakeHoldVoicedMs = 0;
    _smartTurnHoldOpenUntil = _smartTurnHoldOpenStartedAt!.add(
      const Duration(milliseconds: PipelineConfig.smartTurnWakeHoldOpenMs),
    );
    _openHybridManualTurnIfNeeded();
    try {
      await ref.read(liveKitControllerProvider.notifier).toggleConversing();
      _log.info('[VAS] → conversing (toggleConversing called)');
    } catch (e) {
      _log.warning('[VAS] toggleConversing to conversing failed: $e');
    }
    // Intentionally no WW-tail uplink inject on hybrid wake — live mic only.
  }

  /// LiveKit dropped and the coordinator went idle while VAS was conversing.
  /// Seal the open turn (its text is held for the rejoin) and return to
  /// listening; left in conversing, every note button is refused.
  Future<void> endConversingForRoomDrop() async {
    if (state.phase != VoiceActivityPhase.conversing ||
        _formCompleter != null) {
      return;
    }
    _log.info('[VAS] Room drop while conversing — sealing open turn');
    final stt = ref.read(sttAudioServiceProvider.notifier);
    // An earlier turn still decoding refuses a second finish; let it land.
    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (stt.isFinishing && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!ref.mounted) {
        return;
      }
    }
    if (ref.read(sttAudioServiceProvider) && !stt.isFinishing) {
      await _finishUserTurnAfterEot(reason: 'room_drop');
    }
    if (!ref.mounted || state.phase != VoiceActivityPhase.conversing) {
      return;
    }
    _awaitingAgentReply = false;
    _log.info('[VAS] Room drop — conversing → listening');
    _transitionToListening(toggleLK: false);
  }

  @override
  void _interruptConversingForOverlay() {
    _cancelFormListen();
    if (state.phase != VoiceActivityPhase.conversing) return;
    _log.info('[VAS] Overlay active — interrupting conversing');
    ref.read(sttAudioServiceProvider.notifier).cancel();
    _transitionToListening(toggleLK: false);
  }

  @override
  void _transitionToListening({bool toggleLK = true}) {
    unawaited(_sealOrCancelHybridManualTurn(reason: 'transition_to_listening'));
    _resetWakeWordThresholdState();
    _resetBargeInState();
    _inWakeWordPhase = true;
    unawaited(_cancelCapturingAmbientStt());
    _vadBuffer.clear();
    _wwBuffer.clear();
    _recentAudio.clear();
    _speechFrameCount = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
    _idleSilenceFrameCount = 0;
    _setSpeechOnsetConfirmed(false);
    _clearPostTtsEchoGuard();
    _vadNeedsReset = true;
    _log.info('[VAS] _transitionToListening: cold-start complete');

    try {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyConversationEnded();
    } catch (_) {}

    try {
      ref
          .read(visionLanguageServiceProvider.notifier)
          .flushDeferredBuffer(force: true, reason: 'conversation_end');
    } catch (_) {}

    state = state.copyWith(phase: VoiceActivityPhase.listening);
    _deferStandbyOnListeningStarted();

    if (toggleLK) {
      try {
        ref.read(liveKitControllerProvider.notifier).toggleConversing();
        _log.info('[VAS] → listening (toggleConversing called)');
      } catch (e) {
        _log.warning('[VAS] toggleConversing to capturing failed: $e');
      }
    }

    _showListeningHint(delay: 500);

    if (_isGlasslessVasSession && !isDeviceModeSwitchInProgress()) {
      unawaited(ensureCapturingListening(reason: 'listening_rearm'));
    }
  }

  /// Drop the empty Listening… row and the listening hint on a transcribed
  /// one. A finish in flight still owns the row: it finalizes or cancels it.
  @override
  void _endConversingListeningBubble({required String reason}) {
    if (!ref.mounted) {
      return;
    }
    try {
      if (ref.read(sttAudioServiceProvider.notifier).isFinishing) {
        return;
      }
      _log.fine('[VAS] Listening bubble ended ($reason)');
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .discardOnDeviceUserListening(reason: reason);
    } catch (e) {
      _log.fine('[VAS] Listening bubble cleanup failed ($reason): $e');
    }
  }

  void _notifyStandbyListeningStopped() {
    _deferStandbyOnListeningStopped();
  }
}
