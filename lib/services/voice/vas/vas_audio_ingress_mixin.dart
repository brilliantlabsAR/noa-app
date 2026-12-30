part of 'package:noa/services/voice_activity_service.dart';

/// Mic audio in: PCM chunks from Halo or the phone mic, routing and
/// threshold helpers, and scheduling of the VAD / wake-word inference.
mixin _VasAudioIngressMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  // VasNoteTakingMixin
  bool get _isNoteTakingActive;
  Future<void> _rotateCapturingAmbientStt();
  // VasStandbyMixin
  void _accumulateStandbyWarmupAudio(Uint8List bytes);
  bool _isStandbyAadWwGraceActive();
  void _seedStandbyWakeVadFromRecentAudio();

  // ──────────────────────────────────────────────────────────────
  // Audio processing
  // ──────────────────────────────────────────────────────────────

  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  void _onMicPcmChunk(Uint8List bytes) {
    _micChunkCount++;

    final p = state.phase;
    if (p == VoiceActivityPhase.inactive ||
        p == VoiceActivityPhase.loading ||
        p == VoiceActivityPhase.ready ||
        p == VoiceActivityPhase.error) {
      return;
    }

    // Firmware (`feat/aec`) already snips the ~20 ms PDM pop at mic start.

    if (_postStandbyVadSuppressFrames > 0) {
      _postStandbyVadSuppressFrames--;
      _accumulateStandbyWarmupAudio(bytes);
      if (_postStandbyVadSuppressFrames == 0) {
        _vadNeedsReset = true;
        // Do NOT reset the WW model here — it carries RNN state from the
        // prewake probe so it can score the tail of "Hey Noa" that arrives
        // in the first live frames after suppress ends.
        _log.info('[VAS] Post-standby VAD suppress ended — onset armed');
        _seedStandbyWakeVadFromRecentAudio();
      }
      return;
    }

    // Halo: firmware AEC on-device. Phone glassless uses OS builtin AEC.
    _ingestMicPcm(bytes);
  }

  bool _shouldFeedSttSamples() {
    // Overlay form-fill (Genesis / encounter) keeps ConversationCoordinator
    // idle by design — still feed Whisper while a form completer is armed.
    if (_formCompleter != null) {
      return true;
    }
    final coordPhase = ref.read(conversationCoordinatorProvider);
    if (coordPhase == ConversationPhase.awaitingUserSpeech ||
        coordPhase == ConversationPhase.userSpeaking ||
        coordPhase == ConversationPhase.postResponse) {
      return true;
    }
    // During agent TTS, STT starts only after barge-in WW confirms
    // ([_confirmRealtimeInterruption]) — not while scoring Hey Noa.
    return false;
  }

  // ── Audio ingress / VAD pump ──────────────────────────────────

  void _ingestMicPcm(Uint8List bytes) {
    final p = state.phase;

    final samples = VoiceActivityService.pcm16ToFloat(bytes);
    if (samples.isEmpty) {
      return;
    }

    if (_standbyWakePassthrough ||
        (_standbyAadVoiceWake && _isStandbyAadWwGraceActive())) {
      ref.read(standbyWakeRecorderProvider.notifier).notePrewakeLc3Pcm(bytes);
    }

    if (_isWakeWordScoringActive() &&
        (_standbyAadVoiceWake || _isStandbyAadWwGraceActive())) {
      ref.read(standbyWakeRecorderProvider.notifier).appendWwModelPcm(bytes);
    }

    _pushMicPipelineMonitorDebug(bytes);

    final notePublisher = ref.read(capturedSpeechPublisherProvider);
    if (p == VoiceActivityPhase.listening &&
        _isNoteTakingActive &&
        notePublisher.isLiveNoteActive) {
      // Live note: every sample (speech and pauses) goes to the stream.
      notePublisher.addLiveNoteSamples(samples);
    } else if (p == VoiceActivityPhase.listening &&
        _isNoteTakingActive &&
        VasCapability.isOnDeviceSpeechSupported()) {
      ref.read(sttAudioServiceProvider.notifier).addSamples(samples);
      final n = ref
          .read(sttAudioServiceProvider.notifier)
          .accumulationSampleCount;
      if (n >= PipelineConfig.onDeviceWhisperMaxAccumulationSamples - 16000) {
        unawaited(_rotateCapturingAmbientStt());
      }
    } else if (p == VoiceActivityPhase.listening && _isNoteTakingActive) {
      ref.read(cloudNoteLiveProvider).addSamples(samples);
    }

    if (p == VoiceActivityPhase.conversing && _shouldFeedSttSamples()) {
      final cloudSpeech = _sessionMode.usesCloudAgentSpeech;
      if (VasCapability.isOnDeviceSpeechSupported()) {
        // Feed samples to STT, skipping the initial 'Hey Noa' tail.
        if (_wwSamplesToDiscard > 0) {
          final discard = samples.length < _wwSamplesToDiscard
              ? samples.length
              : _wwSamplesToDiscard;
          _wwSamplesToDiscard -= discard;
          if (discard < samples.length) {
            ref
                .read(sttAudioServiceProvider.notifier)
                .addSamples(samples.sublist(discard));
          }
        } else {
          ref.read(sttAudioServiceProvider.notifier).addSamples(samples);
        }

        // The VAD can fail to promote the coordinator while STT is already
        // accumulating — promote from the PCM path instead. Glassless: the
        // phone-mic VAD misses the onset outright, so sample count is enough.
        // Halo: a one-breath wake ("Hey Noa, what are you doing?") leaves the
        // question inside the wake window, so no onset ever follows and the
        // turn sat out the full 10 s guard. Whisper painting real words is the
        // proof; a bare "Hey Noa" paints nothing and still times out.
        if (ref.read(conversationCoordinatorProvider) ==
            ConversationPhase.awaitingUserSpeech) {
          final sttNotifier = ref.read(sttAudioServiceProvider.notifier);
          final promote = _isGlasslessVasSession
              ? sttNotifier.accumulationSampleCount >=
                    PipelineConfig.wwPostFillSamples
              : sttNotifier.hasWakeTurnLiveText;
          if (promote) {
            if (!_isGlasslessVasSession) {
              _log.info(
                '[VAS] Whisper has text during the wake guard — '
                'promoting to userSpeaking',
              );
            }
            _logUserTurnOpened(
              _isGlasslessVasSession ? 'glasslessSampleCount' : 'wakeLiveText',
              rms: audioRmsEnergyAc(samples),
              sttSamples: sttNotifier.accumulationSampleCount,
            );
            ref
                .read(conversationCoordinatorProvider.notifier)
                .notifyUserSpeechDetected();
          }
        }
      } else if (cloudSpeech) {
        // Hybrid: passive PCM for smart-turn / commit seg (no Whisper).
        if (_wwSamplesToDiscard > 0) {
          final discard = samples.length < _wwSamplesToDiscard
              ? samples.length
              : _wwSamplesToDiscard;
          _wwSamplesToDiscard -= discard;
          if (discard < samples.length) {
            ref
                .read(sttAudioServiceProvider.notifier)
                .addSamples(samples.sublist(discard));
          }
        } else {
          ref.read(sttAudioServiceProvider.notifier).addSamples(samples);
        }
      }

      // Gate VAD to relevant coordinator phases only.
      final coordPhase = ref.read(conversationCoordinatorProvider);
      final isInterruptMode =
          ref
              .read(micMutingServiceProvider.notifier)
              .realtimeInterruptionEnabled &&
          VasCapability.isSupported();

      if (_formCompleter == null &&
          coordPhase != ConversationPhase.postResponse &&
          coordPhase != ConversationPhase.awaitingUserSpeech &&
          coordPhase != ConversationPhase.userSpeaking &&
          !(coordPhase == ConversationPhase.agentSpeaking && isInterruptMode)) {
        if (coordPhase != ConversationPhase.agentSpeaking) {
          _resetBargeInState();
        }
      }
    }

    // Update O(1) ring buffer.
    _recentAudio.addAll(samples);
    _micSamplesTotal += samples.length;
    while (_recentAudio.length > _recentAudioMax) {
      _recentAudio.removeFirst();
    }
    _feedPostCommitCarry(samples);

    if (_capturingInterruptionSpeech) {
      _interruptionSpeechBuffer.addAll(samples);
    }

    if (_shouldSkipVadWwInfer()) {
      return;
    }

    _vadBuffer.addAll(samples);
    final scoringWakeWord =
        _speechOnsetConfirmed &&
        ((_inWakeWordPhase && state.phase == VoiceActivityPhase.listening) ||
            (_bargeInWakeWordMode && _bargeInWwGateOpen));
    if (scoringWakeWord) {
      _wwBuffer.addAll(samples);
      _trimListeningWwBuffer();
    }

    _scheduleVadAndWakeWordInference();
  }

  /// Phone speaker routes use scaled post-TTS deaf windows.
  /// Diagnostics only — one line per opened user turn: which rule opened it
  /// and on what evidence. Six rules can open a turn and their old log lines
  /// could not be told apart (three shared one line, the glassless
  /// sample-count rule logged nothing), so a phantom turn in a tester log could
  /// not be traced to its cause. Changes no decision.
  @override
  void _logUserTurnOpened(
    String via, {
    double? prob,
    double? rms,
    int? sttSamples,
  }) {
    final endedAt = _postResponseStartedAt;
    final sinceTtsEndMs = endedAt == null
        ? 'n/a'
        : '${DateTime.now().difference(endedAt).inMilliseconds}';
    final stt = ref.read(sttAudioServiceProvider.notifier);
    _log.info(
      '[VAS][TURN_OPEN] via=$via '
      'coord=${ref.read(conversationCoordinatorProvider).name} '
      'prob=${prob?.toStringAsFixed(2) ?? 'n/a'} '
      'rms=${rms?.toStringAsFixed(4) ?? 'n/a'} '
      'sinceTtsEndMs=$sinceTtsEndMs deafLeft=$_postResponseDeafFrames '
      'mode=${_sessionMode.name} glassless=$_isGlasslessVasSession '
      'phoneSpeaker=${_isPhoneSpeakerOutputRoute()} '
      'sttActive=${ref.read(sttAudioServiceProvider)} '
      'wakeOpened=${stt.openedAfterWakeWord} '
      'sttSamples=${sttSamples ?? stt.accumulationSampleCount}',
    );
  }

  @override
  bool _isPhoneSpeakerOutputRoute() {
    final route = ref.read(audioOutputProvider);
    return route == AudioConstants.speaker || route == AudioConstants.earpiece;
  }

  @override
  bool _isHaloMicWithPhoneSpeakerOutput() {
    return !_isGlasslessVasSession && _isPhoneSpeakerOutputRoute();
  }

  @override
  bool _isHaloBleOutputRoute() {
    final route = ref.read(audioOutputProvider);
    return LiveKitConfig.isHaloBleAudioRoute(route);
  }

  /// Dev glassless session: phone mic + VAS, no connected Halo.
  @override
  bool get _isGlasslessVasSession =>
      ref.read(glasslessModeNotifierProvider) &&
      ref.read(liveKitControllerProvider).device == null;

  /// Halo BLE 0.6; phone glassless 0.7 (StageAI-aligned).
  @override
  double _idleWakeWordThreshold() => PipelineConfig.wwProbThresholdForSession(
    glasslessPhone: _isGlasslessVasSession,
  );

  @override
  double _effectiveInterruptionVadThreshold() {
    return PipelineConfig.interruptionVadThreshold;
  }

  @override
  double _effectiveBargeInWakeWordThreshold() {
    return PipelineConfig.wwInterruptionProbThreshold;
  }

  /// Idle consecutive WW chunks (StageAI-aligned: 2).
  @override
  int _wwConsecutiveChunksRequired() =>
      PipelineConfig.wwConsecutiveChunksToFireForSession(
        glasslessPhone: _isGlasslessVasSession,
      );

  bool _isRealtimeInterruptActive() {
    if (!VasCapability.isSupported()) {
      return false;
    }
    if (!ref
        .read(micMutingServiceProvider.notifier)
        .realtimeInterruptionEnabled) {
      return false;
    }
    if (state.phase != VoiceActivityPhase.conversing) {
      return false;
    }
    // Quiet SID gather runs after agentSpeaking→postResponse.
    if (_stopThenVerifyActive) {
      return true;
    }
    return ref.read(conversationCoordinatorProvider) ==
        ConversationPhase.agentSpeaking;
  }

  /// Mid-TTS RMS gate plus post-TTS deaf/hangover so residual cannot arm STT.
  @override
  bool _shouldApplyInterruptionRmsGate() {
    return shouldApplyInterruptionRmsGate(
      realtimeInterruptActive: _isRealtimeInterruptActive(),
      postResponseDeafFrames: _postResponseDeafFrames,
      hangoverUntil: _postTtsRmsHangoverUntil,
    );
  }

  @override
  void _noteBargeReject(String reason) {
    try {
      ref.read(vasMicPipelineMonitorProvider.notifier).noteBargeReject(reason);
    } catch (_) {}
  }

  @override
  void _armBargeSidRejectCooldown() {
    _bargeSidRejectCooldownUntil = DateTime.now().add(
      const Duration(milliseconds: PipelineConfig.bargeSidRejectCooldownMs),
    );
  }

  @override
  bool _isBargeSidRejectCooldownActive() {
    final until = _bargeSidRejectCooldownUntil;
    if (until == null) {
      return false;
    }
    return DateTime.now().isBefore(until);
  }

  @override
  double _interruptionRmsFloor() {
    if (_isHaloMicWithPhoneSpeakerOutput()) {
      return PipelineConfig.interruptionRmsEnergyThresholdHaloMicPhoneSpeaker;
    }
    if (!_isGlasslessVasSession && _isHaloBleOutputRoute()) {
      return PipelineConfig.interruptionRmsEnergyThresholdHaloMicHaloSpeaker;
    }
    return PipelineConfig.interruptionRmsEnergyThreshold;
  }

  /// SID energy floor. Adaptive onset already stepped above TTS leak — do not
  /// re-block soft owner speech with a higher static min on the verify clip.
  @override
  double _effectiveBargeSidMinRms() {
    // Halo barge gather: energy already confirmed; allow idle-wake levels.
    if (_stopThenVerifySidSoftRms) {
      return SpeakerIdConstants.bargePostStopSidMinRms;
    }
    // Halo mic + phone speaker: negligible TTS into glasses — soft floor.
    if (_isHaloMicWithPhoneSpeakerOutput()) {
      return SpeakerIdConstants.bargePostStopSidMinRms;
    }
    const configured = SpeakerIdConstants.bargeAcceptMinRms;
    final floor = _interruptionRmsFloor();
    final softCap = floor + 0.004;
    if (configured <= softCap) {
      return configured;
    }
    return softCap;
  }

  @override
  bool _interruptionRmsAllowsChunk(double rms) {
    final floor = _interruptionRmsFloor();
    final bargeCandidate =
        _bargeInDirectSpeechFrames > 0 ||
        _capturingInterruptionSpeech ||
        _stopThenVerifyActive;
    final updateBaseline = _isRealtimeInterruptActive() && !bargeCandidate;
    if (!bargeCandidate) {
      _bargeCandidatePeakRms = rms;
    } else if (rms > _bargeCandidatePeakRms) {
      _bargeCandidatePeakRms = rms;
    }
    final gate = _adaptiveRmsStepGate.observe(
      rms: rms,
      updateBaseline: updateBaseline,
    );
    final monitor = ref.read(vasMicPipelineMonitorProvider.notifier);
    if (monitor.isEnabled) {
      monitor.noteAdaptiveRmsGate(
        baseline: _adaptiveRmsStepGate.baseline,
        gate: math.max(gate, floor),
      );
    }
    return rms >= floor && _adaptiveRmsStepGate.passesRms(rms);
  }

  /// Only real speech (VAD ≥ threshold) resets the standby silence clock.
  @override
  bool _shouldRecordSpeechForStandby(double vadProb) {
    return vadProb >= PipelineConfig.vadThreshold;
  }

  void _pushMicPipelineMonitorDebug(Uint8List pcm16Le) {
    final monitor = ref.read(vasMicPipelineMonitorProvider.notifier);
    if (!monitor.isEnabled) {
      return;
    }

    final agentSpeaking = ref.read(agentSpeakingProvider);
    final localTts = ref.read(ttsAudioServiceProvider);
    final ttsActive = agentSpeaking || localTts || _inferSuspendedForTts;

    final glassless = ref.read(glasslessModeNotifierProvider);
    final micLabel = glassless
        ? 'Phone mic (glassless dev)'
        : 'Halo / glasses (LC3→PCM 16 kHz)';

    monitor.onMicChunk(
      pcm16Le,
      VasMicPipelineFrameContext(
        micPathLabel: micLabel,
        ttsActive: ttsActive,
        aecPathLabel: _micPipelineAecPathLabel(),
      ),
    );
  }

  /// Dev Tools label for firmware vs phone builtin AEC.
  String _micPipelineAecPathLabel() {
    final aec = ref.read(aecBridgeServiceProvider.notifier);
    if (aec.isHaloMicSession) {
      return 'firmware AEC (Halo)';
    }
    return switch (aec.mode) {
      AecMode.builtin => 'platform builtin AEC',
      AecMode.off => 'AEC off (raw mic)',
    };
  }

  /// Whether to skip Silero VAD and wake-word inference for this mic chunk.
  ///
  /// Mic/STT paths may still run; only NPU inference is suppressed.
  bool _shouldSkipVadWwInfer() {
    if (_inferSuspended) {
      // TTS suspendInference must not block interruption VAD/WW.
      if (_inferSuspendedForTts && _isRealtimeInterruptActive()) {
        return false;
      }
      return true;
    }
    if (!VasCapability.isSupported()) {
      return false;
    }

    final interruptionOn = ref
        .read(micMutingServiceProvider.notifier)
        .realtimeInterruptionEnabled;
    // Agent-speaking flag must not block idle wake-word listening — only
    // suppress echo during an active conversation turn.
    if (!interruptionOn &&
        ref.read(agentSpeakingProvider) &&
        state.phase != VoiceActivityPhase.listening) {
      if (!_loggedBargeInterruptOffThisTurn) {
        _loggedBargeInterruptOffThisTurn = true;
        _log.info(
          '[VAS] barge skipped — realtimeInterruptionEnabled=false '
          '(enable in Dev Tools / Settings to talk over Noa)',
        );
      }
      return true;
    }

    if (state.phase == VoiceActivityPhase.conversing) {
      if (_formCompleter != null) {
        return false;
      }
      final coordPhase = ref.read(conversationCoordinatorProvider);
      final needsVad =
          coordPhase == ConversationPhase.postResponse ||
          coordPhase == ConversationPhase.awaitingUserSpeech ||
          coordPhase == ConversationPhase.userSpeaking ||
          (coordPhase == ConversationPhase.agentSpeaking && interruptionOn) ||
          // Full on-device think window (pre-TTS): the post-commit carry's
          // voice marks need VAD here, so a barge keeps these words.
          (coordPhase == ConversationPhase.awaitingAgent &&
              _sessionMode == VoiceSessionMode.fullOnDevice);
      if (!needsVad) {
        if (coordPhase == ConversationPhase.agentSpeaking &&
            !interruptionOn &&
            !_loggedBargeInterruptOffThisTurn) {
          _loggedBargeInterruptOffThisTurn = true;
          _log.info(
            '[VAS] barge VAD skipped — realtimeInterruptionEnabled=false',
          );
        }
        return true;
      }
    }

    return false;
  }

  /// True while scoring Hey Noa in idle listening (not barge-in).
  bool _isWakeWordScoringActive() {
    if (!_speechOnsetConfirmed) {
      return false;
    }
    return _inWakeWordPhase && state.phase == VoiceActivityPhase.listening;
  }

  Future<void> _runWakeWordIfActive() async {
    if (!_speechOnsetConfirmed || _pipelineHalted) {
      return;
    }
    // An open note owns the mic — no wake word until the button ends it.
    if (_inWakeWordPhase &&
        state.phase == VoiceActivityPhase.listening &&
        !_isNoteTakingActive) {
      await _processWakeWord();
    }
  }

  void _scheduleVadAndWakeWordInference() {
    if (_inferSuspended &&
        !(_inferSuspendedForTts && _isRealtimeInterruptActive())) {
      return;
    }

    if (_pipelineHalted) {
      return;
    }
    _processingFuture = (_processingFuture ?? Future.value()).then((_) async {
      final skipInfer =
          _inferSuspended &&
          !(_inferSuspendedForTts && _isRealtimeInterruptActive());
      if (skipInfer || _pipelineHalted) {
        return;
      }
      // Score wake word before VAD silence-dismiss when already in WW mode.
      // On fresh onset, _runVadAndTurnTracking breaks out before counting buffered silence
      // so _runWakeWordIfActive runs on the prefilled buffer first.
      final alreadyScoringWw = _isWakeWordScoringActive();
      final scoringBargeWw = !alreadyScoringWw && _isBargeInWwScoringActive();
      final wwBacklog =
          (alreadyScoringWw || scoringBargeWw) &&
          _wwBuffer.length >= _wwChunkSamples;
      if (alreadyScoringWw) {
        await _runWakeWordIfActive();
      } else if (scoringBargeWw) {
        await _processWakeWord(bargeIn: true);
      }
      // While WW chunks are pending, skip VAD so Silero does not compete with
      // Hey Noa scoring on the same NPU (prevents multi-second WW backlog).
      if (!wwBacklog) {
        await _runVadAndTurnTracking();
      }
      if (!_pipelineHalted && !alreadyScoringWw) {
        await _runWakeWordIfActive();
      }
    });
  }
}
