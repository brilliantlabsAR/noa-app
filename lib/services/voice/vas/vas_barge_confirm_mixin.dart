part of 'package:noa/services/voice_activity_service.dart';

/// Barge-in confirmation: committing the stop, capturing the
/// interruption speech and the realtime interruption path.
mixin _VasBargeConfirmMixin on _$VoiceActivityService, VasStateMixin {
  /// Seed STT / hybrid uplink after SID accept (TTS just stopped).
  @override
  Future<void> _commitStopThenVerifyBarge() async {
    _duckCtrl?.reset();
    _resetBargeInState();
    _vadBuffer.clear();

    final mode = ref.read(voiceSessionModeProvider);

    if (mode.usesCloudAgentSpeech) {
      final seeded = HybridBargeUplinkSeed.selectWithSource(
        interruptionBuffer: List<double>.from(_interruptionSpeechBuffer),
        wwSpeechOffset: _interruptionWwSpeechOffset,
        postStopOffset: _interruptionPostStopOffset,
        recentAudio: _recentAudio.toList(),
      );
      final slice = seeded.samples;
      _log.info(
        '[VAS] hybrid barge uplink seed src=${seeded.source} '
        'samples=${slice.length}',
      );
      if (mode == VoiceSessionMode.hybridListening) {
        ref
            .read(sttAudioServiceProvider.notifier)
            .startHybridUtteranceCapture(prefill: slice);
      }
      if (slice.isNotEmpty) {
        try {
          ref
              .read(liveKitControllerProvider.notifier)
              .injectHybridBargeInUplink(slice);
        } catch (e) {
          _log.warning('[VAS] injectHybridBargeInUplink failed: $e');
        }
      }
      if (!_shouldUseHybridManualTurns()) {
        try {
          final result = await ref
              .read(agentRpcClientProvider.notifier)
              .setAttention(
                AgentAttentionState.conversing,
                speakOnFailure: false,
              );
          _log.info('[VAS] hybrid barge set_attention(conversing): $result');
        } catch (e) {
          _log.warning('[VAS] hybrid barge set_attention: $e');
        }
      }
      try {
        ref
            .read(micMutingServiceProvider.notifier)
            .forceOpenForVoiceResume(reason: 'hybrid_barge_in');
      } catch (_) {}
      try {
        ref
            .read(conversationCoordinatorProvider.notifier)
            .refreshUserSpeakingFallback();
      } catch (_) {}
    }

    if (mode == VoiceSessionMode.fullOnDevice) {
      final stt = ref.read(sttAudioServiceProvider.notifier);
      // Seed STT with the full user interruption speech window (onset to current),
      // capped at 48000 samples (3.0 s @ 16 kHz) so user speech during TTS is NOT
      // discarded or truncated to 0.5s (which caused chopped words).
      const maxSeedSamples = 48000; // 3.0 s @ 16 kHz
      List<double> seed;
      var seedSrc = 'empty';
      if (_interruptionSpeechBuffer.isNotEmpty) {
        seedSrc = 'interrupt_buffer';
        final offset = (_interruptionWwSpeechOffset ?? 0).clamp(
          0,
          _interruptionSpeechBuffer.length,
        );
        final slice = _interruptionSpeechBuffer.sublist(offset);
        seed =
            _bargeSeedWithCarry(slice, offset) ??
            (slice.length > maxSeedSamples
                ? slice.sublist(slice.length - maxSeedSamples)
                : List<double>.from(slice));
      } else if (_recentAudio.isNotEmpty) {
        seedSrc = 'recent';
        final recentList = _recentAudio.toList();
        const preFill = PipelineConfig.interruptionPreFillSamples;
        seed = recentList.length > preFill
            ? recentList.sublist(recentList.length - preFill)
            : List<double>.from(recentList);
      } else {
        seed = <double>[];
      }
      seed = _prependFrozenPostCommitCarry(seed);
      stt.startAccumulationWithPrefill(seed);
      // `overlap` is how much of the seed was captured while agent TTS was
      // still playing (verify-then-stop keeps it until SID accepts), so a
      // garbled first word can be told apart from a plain Whisper miss.
      // The full window is deliberate — trimming to the post-stop tail chopped
      // the user's opening words (45cbb21b).
      final postStop = _interruptionPostStopOffset;
      final wwOffset = _interruptionWwSpeechOffset ?? 0;
      final overlap = postStop == null
          ? 'n/a'
          : '${(postStop - wwOffset).clamp(0, seed.length)}';
      _log.info(
        '[VAS] barge STT seeded ${seed.length} samples src=$seedSrc '
        '(interruptBuf=${_interruptionSpeechBuffer.length}, '
        'ttsOverlap=$overlap)',
      );
      _logBargeOnsetTrace('verifyThenStop');
    }

    _stopCapturingInterruptionSpeech();
    // Hold open smart-turn / vad-silence / pause-resume during grace.
    _bargeListenGraceUntil = DateTime.now().add(
      const Duration(milliseconds: PipelineConfig.bargeListenGraceMs),
    );
    _bargeGraceVoicedMs = 0;
    _bargeGraceSilenceMs = 0;
    _bargeGraceEndedShort = false;
    _acceptedBargeSidScore = _lastBargeSidScore;
    _logUserTurnOpened('bargeVerifyThenStop');
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyUserSpeechDetected();
    _silenceFrameCount = 0;
    // After the notify: the userSpeaking listener resets EOT state.
    _turnSeededByBarge = true;
    _log.info('[VAS] Real-time interruption confirmed — user speech armed');
  }

  /// Pre-fill + forward capture for STT during barge-in.
  ///
  /// When [prefillRecent] is false (post soft-duck), skip the recent-mic
  /// prefill so SID is not scored on TTS-loud audio captured before duck.
  @override
  void _startCapturingInterruptionSpeech({bool prefillRecent = true}) {
    if (_capturingInterruptionSpeech) {
      return;
    }
    _interruptionSpeechBuffer.clear();
    _interruptionWwSpeechOffset = null;
    if (prefillRecent) {
      const preFill = PipelineConfig.interruptionPreFillSamples;
      final recent = _recentAudio.toList();
      if (recent.length > preFill) {
        _interruptionSpeechBuffer.addAll(
          recent.sublist(recent.length - preFill),
        );
      } else {
        _interruptionSpeechBuffer.addAll(recent);
      }
    }
    _capturingInterruptionSpeech = true;
    _bargeOnsetPrefillSamples = _interruptionSpeechBuffer.length;
    final ring = _recentAudio.toList();
    final droppedEnd = ring.length - _bargeOnsetPrefillSamples;
    final droppedStart = (droppedEnd - 16000).clamp(0, droppedEnd);
    _bargeOnsetDroppedDb = droppedEnd > 0
        ? BargeOnsetTrace.rmsDbBlocks(ring.sublist(droppedStart, droppedEnd))
        : const [];
    _bargeSeedPrefix = _joinBargeCarry(
      prefillSamples: _interruptionSpeechBuffer.length,
    );
    _log.fine(
      '[VAS] Interruption speech capture started '
      '(prefill=${_interruptionSpeechBuffer.length} samples)',
    );
  }

  @override
  void _stopCapturingInterruptionSpeech() {
    if (!_capturingInterruptionSpeech &&
        _interruptionSpeechBuffer.isEmpty &&
        _interruptionWwSpeechOffset == null) {
      return;
    }
    _capturingInterruptionSpeech = false;
    _interruptionSpeechBuffer.clear();
    _interruptionWwSpeechOffset = null;
    _interruptionPostStopOffset = null;
    _bargeSeedPrefix = const [];
  }

  /// Accepted interrupt: loudness before / at the onset, to tell a firmware
  /// mute (dropped window near the floor) from a late app capture (speech in
  /// the dropped window). See the "tell me" → "More about that?" report.
  void _logBargeOnsetTrace(String path) {
    ref.read(vasMicPipelineMonitorProvider.notifier).noteBargeStop();
    final buf = _interruptionSpeechBuffer;
    final pre = _bargeOnsetPrefillSamples.clamp(0, buf.length);
    final startEnd = (pre + 8000).clamp(pre, buf.length);
    _log.info(
      '[BARGE_ONSET] $path dBFS/100ms dropped(1s before)=$_bargeOnsetDroppedDb '
      'kept(look-back ${pre * 1000 ~/ 16000}ms)='
      '${BargeOnsetTrace.rmsDbBlocks(buf.sublist(0, pre))} '
      'start(0.5s)=${BargeOnsetTrace.rmsDbBlocks(buf.sublist(pre, startEnd))}',
    );
  }

  /// SID rejected this barge try while TTS keeps playing: keep its speech
  /// (plus any carry it already joined) so a passing try moments later can
  /// hand the owner's first words to STT. SID scoring never sees this audio.
  @override
  void _keepRejectedBargeSpeech() {
    if (!_capturingInterruptionSpeech || _interruptionSpeechBuffer.isEmpty) {
      return;
    }
    // Echo-like tries (low owner match) are not carried — Noa's own leaked
    // words must not start the owner's transcript.
    final score = _lastBargeSidScore;
    if (score == null || score < PipelineConfig.bargeCarryMinSidScore) {
      _bargeCarrySamples = null;
      _bargeCarryAt = null;
      return;
    }
    _bargeCarrySamples = [..._bargeSeedPrefix, ..._interruptionSpeechBuffer];
    _bargeCarryEndPos = _micSamplesTotal;
    _bargeCarryAt = DateTime.now();
  }

  /// Joins a recent rejected try onto a capture that starts now with
  /// [prefillSamples] of [_recentAudio] — gap filled from the ring, overlap
  /// with the prefill removed, so no audio repeats or goes missing.
  List<double> _joinBargeCarry({required int prefillSamples}) {
    final carry = _bargeCarrySamples;
    final carryAt = _bargeCarryAt;
    _bargeCarrySamples = null;
    _bargeCarryAt = null;
    if (carry == null || carryAt == null) {
      return const [];
    }
    return BargeRejectedCarry.join(
      carry: carry,
      carryEndPos: _bargeCarryEndPos,
      captureStartPos: _micSamplesTotal - prefillSamples,
      ageMs: DateTime.now().difference(carryAt).inMilliseconds,
      recentAudio: _recentAudio.toList(),
      prefillSamples: prefillSamples,
    );
  }

  /// Full on-device barge seed: rejected-try speech first, then this capture.
  /// Not after a mid-TTS wake word (that slice starts past "Hey Noa").
  /// Null when there is nothing to join (caller keeps its own cap).
  List<double>? _bargeSeedWithCarry(List<double> seed, int? wwOffset) {
    if (_bargeSeedPrefix.isEmpty || (wwOffset ?? 0) > 0) {
      return null;
    }
    final joined = [..._bargeSeedPrefix, ...seed];
    const cap = PipelineConfig.bargeSeedWithCarryMaxSamples;
    _log.info(
      '[VAS] barge seed +${_bargeSeedPrefix.length} samples from rejected '
      'try (total=${joined.length})',
    );
    return joined.length > cap ? joined.sublist(joined.length - cap) : joined;
  }

  @override
  void _resetBargeInState() {
    if (!_bargeInWakeWordMode &&
        !_bargeInWwGateOpen &&
        _bargeInDirectSpeechFrames == 0 &&
        _bargeInDirectSilenceFrames == 0) {
      return;
    }
    _bargeInWakeWordMode = false;
    _bargeInWwGateOpen = false;
    _setSpeechOnsetConfirmed(false);
    _wwStartedAt = null;
    _wwBuffer.clear();
    _speechFrameCount = 0;
    _bargeInDirectSpeechFrames = 0;
    _bargeInDirectSilenceFrames = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
  }

  int _bargeInConfirmSpeechFramesNeeded() {
    // Halo BLE: short energy confirm before verify-then-stop gather.
    if (_isHaloBleOutputRoute() && !_isGlasslessVasSession) {
      return (PipelineConfig.haloStopThenVerifyConfirmMs /
              PipelineConfig.vadFrameMs)
          .ceil()
          .clamp(1, 1000);
    }
    final mode = ref.read(voiceSessionModeProvider);
    if (mode.usesCloudAgentSpeech) {
      return (PipelineConfig.hybridInterruptionMinSpeechMs /
              PipelineConfig.vadFrameMs)
          .ceil()
          .clamp(1, 1000);
    }
    return (PipelineConfig.interruptionMinSpeechMs / PipelineConfig.vadFrameMs)
        .ceil()
        .clamp(1, 1000);
  }

  int _bargeInConfirmSilenceFramesNeeded() {
    final mode = ref.read(voiceSessionModeProvider);
    final ms = mode.usesCloudAgentSpeech
        ? PipelineConfig.hybridInterruptionMinSilenceMs
        : PipelineConfig.interruptionMinSilenceMs;
    return (ms / PipelineConfig.vadFrameMs).ceil().clamp(1, 1000);
  }

  /// True while barge-in WW scoring should drain [_wwBuffer].
  /// Kept for idle WW path compatibility; hybrid barge-in no longer opens a WW gate.
  @override
  bool _isBargeInWwScoringActive() {
    return _bargeInWakeWordMode &&
        _bargeInWwGateOpen &&
        _speechOnsetConfirmed &&
        state.phase == VoiceActivityPhase.conversing;
  }

  @override
  Future<void> _updateBargeInDirectConfirm(double prob) async {
    if (_stopThenVerifyActive) {
      if (_bargeDuckConfirmPending) {
        _updateBargeDuckConfirm(prob);
      }
      return;
    }
    final vadThreshold = _effectiveInterruptionVadThreshold();
    if (prob >= vadThreshold) {
      _bargeInDirectSilenceFrames = 0;
      if (!_capturingInterruptionSpeech) {
        _startCapturingInterruptionSpeech();
      }
      _bargeInDirectSpeechFrames++;
      final needed = _bargeInConfirmSpeechFramesNeeded();
      if (_bargeInDirectSpeechFrames < needed) {
        return;
      }
      if (_speakerCheckInFlight) {
        return;
      }
      _bargeInDirectSpeechFrames = 0;

      // Verify-then-stop across Halo BLE and Phone mic:
      // Gather mic audio while TTS continues, then verify SID. Hard-stops TTS only on accept.
      // This prevents self-barge (assistant speech cannot match user embedding), eliminates
      // premature SID rejects on thin audio (stopping the 2s wipe-retry loop), and ensures
      // snappy, responsive interruption turnaround (~400ms on Phone, ~500ms on Halo).
      _log.info(
        '[VAS] Barge-in VAD confirm → verify-then-stop '
        '($needed frames, p=${prob.toStringAsFixed(3)}, haloBle=${_isHaloBleOutputRoute()}) '
        'echoPeak=${_adaptiveRmsStepGate.echoPeak?.toStringAsFixed(3)} '
        'echoAvg=${_adaptiveRmsStepGate.baseline?.toStringAsFixed(3)} '
        'bar=${_adaptiveRmsStepGate.effectiveGate.toStringAsFixed(3)}',
      );
      await _beginStopThenVerifyBarge(reason: 'direct_confirm');
      return;
    }

    if (_bargeInDirectSpeechFrames <= 0) {
      return;
    }
    _bargeInDirectSilenceFrames++;
    final silenceNeeded = _bargeInConfirmSilenceFramesNeeded();
    if (_bargeInDirectSilenceFrames >= silenceNeeded) {
      _log.info(
        '[VAS] barge_reject reason=confirm_wipe — '
        '$_bargeInDirectSilenceFrames silence frames '
        '(had $_bargeInDirectSpeechFrames speech frames) '
        'peakRms=${_bargeCandidatePeakRms.toStringAsFixed(3)} '
        'bar=${_adaptiveRmsStepGate.effectiveGate.toStringAsFixed(3)}',
      );
      _noteBargeReject('confirm_wipe');
      _bargeInDirectSpeechFrames = 0;
      _bargeInDirectSilenceFrames = 0;
      _stopCapturingInterruptionSpeech();
    }
  }

  @override
  void _trimListeningWwBuffer() {
    const cap = PipelineConfig.wwMaxBufferedSamples;
    if (_wwBuffer.length > cap) {
      final drop = _wwBuffer.length - cap;
      _wwBuffer.removeRange(0, drop);
      _log.fine('[VAS] trimmed listening WW backlog by $drop samples');
    }
  }

  /// Hybrid/cloud barge: `interrupt` cancels TTS/LLM; one conversing restore
  /// keeps Soniox listening (no capturing↔conversing dance).
  /// Full on-device never calls this (local Whisper path in
  /// [_confirmRealtimeInterruption]).
  Future<void> _hybridBargeInRestoreConversingAttention() async {
    if (!ref.read(voiceSessionModeProvider).usesCloudAgentSpeech) {
      return;
    }
    final rpc = ref.read(agentRpcClientProvider.notifier);
    try {
      await ref
          .read(liveKitControllerProvider.notifier)
          .flushUserAudioReliable(reason: 'hybrid_barge');
    } catch (e) {
      _log.warning('[VAS] hybrid barge audio flush: $e');
    }
    try {
      final interruptResult = await rpc.interruptAgent();
      _log.info('[VAS] hybrid barge interrupt: $interruptResult');
    } catch (e) {
      _log.warning('[VAS] hybrid barge interrupt: $e');
    }
    if (_shouldUseHybridManualTurns()) {
      _log.info('[VAS] hybrid barge interrupt only (manual turns)');
    } else {
      try {
        final result = await rpc.setAttention(
          AgentAttentionState.conversing,
          speakOnFailure: false,
        );
        _log.info('[VAS] hybrid barge restored conversing for STT: $result');
      } catch (e) {
        _log.warning('[VAS] hybrid barge set_attention(conversing): $e');
      }
    }
    try {
      ref
          .read(micMutingServiceProvider.notifier)
          .forceOpenForVoiceResume(reason: 'hybrid_barge_restore');
    } catch (_) {}
    try {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .refreshUserSpeakingFallback();
    } catch (_) {}
  }

  @override
  Future<void> _confirmRealtimeInterruption() async {
    _duckCtrl?.reset();
    _resetBargeInState();
    _vadBuffer.clear();

    // Hard-stop TTS on barge confirm, then uplink full WW→confirm window.
    if (_capturingInterruptionSpeech) {
      _interruptionPostStopOffset = _interruptionSpeechBuffer.length;
    }

    await ref
        .read(ttsAudioServiceProvider.notifier)
        .setDuck(1.0, PipelineConfig.duckRampMs);
    await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();

    final mode = ref.read(voiceSessionModeProvider);

    // Hybrid/cloud: suppress stale WebRTC TTS (cloud cannot cancel mid-stream).
    if (mode.usesCloudAgentSpeech) {
      try {
        ref
            .read(liveKitControllerProvider.notifier)
            .suppressAgentPcmForBargeIn();
      } catch (e) {
        _log.warning('[VAS] suppressAgentPcmForBargeIn failed: $e');
      }
      // Interrupt + restore conversing so Soniox keeps STT'ing the barge
      // utterance (no capturing↔conversing dance).
      unawaited(_hybridBargeInRestoreConversingAttention());
      final seeded = HybridBargeUplinkSeed.selectWithSource(
        interruptionBuffer: List<double>.from(_interruptionSpeechBuffer),
        wwSpeechOffset: _interruptionWwSpeechOffset,
        postStopOffset: _interruptionPostStopOffset,
        recentAudio: _recentAudio.toList(),
      );
      final slice = seeded.samples;
      _log.info(
        '[VAS] hybrid barge uplink seed src=${seeded.source} '
        'samples=${slice.length}',
      );
      if (mode == VoiceSessionMode.hybridListening) {
        ref
            .read(sttAudioServiceProvider.notifier)
            .startHybridUtteranceCapture(prefill: slice);
      }
      // Full confirm-window uplink; live mic continues after seed.
      if (slice.isNotEmpty) {
        try {
          ref
              .read(liveKitControllerProvider.notifier)
              .injectHybridBargeInUplink(slice);
        } catch (e) {
          _log.warning('[VAS] injectHybridBargeInUplink failed: $e');
        }
      }
      try {
        ref
            .read(micMutingServiceProvider.notifier)
            .forceOpenForVoiceResume(reason: 'hybrid_barge_in');
      } catch (_) {}
    }

    if (ref.read(agentSpeakingProvider)) {
      ref.read(agentSpeakingProvider.notifier).reset();
    }
    try {
      ref
          .read(deviceControllerProvider.notifier)
          .clearHaloSpeakerQueue(reason: 'bargeConfirm');
    } catch (e) {
      _log.warning('[VAS] clearHaloSpeakerQueue on interrupt failed: $e');
    }

    // Full on-device only — hybrid uses cloud STT uplink (injected above).
    if (mode == VoiceSessionMode.fullOnDevice) {
      final stt = ref.read(sttAudioServiceProvider.notifier);
      List<double> prefill = const [];

      if (_capturingInterruptionSpeech &&
          _interruptionSpeechBuffer.isNotEmpty) {
        final offset = _interruptionWwSpeechOffset ?? 0;
        final slice = offset < _interruptionSpeechBuffer.length
            ? _interruptionSpeechBuffer.sublist(offset)
            : <double>[];
        if (slice.isNotEmpty) {
          const maxSeedSamples = 48000;
          prefill =
              _bargeSeedWithCarry(slice, offset) ??
              (slice.length > maxSeedSamples
                  ? slice.sublist(slice.length - maxSeedSamples)
                  : List<double>.from(slice));
          _log.fine(
            '[VAS] STT armed from interruption buffer '
            '(${prefill.length} samples, wwTrimOffset=$offset)',
          );
          _logBargeOnsetTrace('hardStop');
        }
      } else {
        const preFillSamples = PipelineConfig.interruptionPreFillSamples;
        final recentList = _recentAudio.toList();
        prefill = recentList.length > preFillSamples
            ? recentList.sublist(recentList.length - preFillSamples)
            : List<double>.from(recentList);
      }

      prefill = _prependFrozenPostCommitCarry(prefill);
      // Atomic clear+prefill to avoid race where realtime addSamples lands
      // between buffer clear and seed PCM.
      stt.startAccumulationWithPrefill(prefill);
    }
    _stopCapturingInterruptionSpeech();
    // Same grace as verify-then-stop: hold open EOT / pause-resume after
    // hard-stop (Halo mic + phone speaker uses this path).
    _bargeListenGraceUntil = DateTime.now().add(
      const Duration(milliseconds: PipelineConfig.bargeListenGraceMs),
    );
    _bargeGraceVoicedMs = 0;
    _bargeGraceSilenceMs = 0;
    _bargeGraceEndedShort = false;
    // No verify-then-stop score on this path: the self-barge guard stays off.
    _acceptedBargeSidScore = null;

    _logUserTurnOpened('bargeHardStop');
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyUserSpeechDetected();
    _silenceFrameCount = 0;
    // After the notify: the userSpeaking listener resets EOT state.
    _turnSeededByBarge = true;
    _log.info('[VAS] Real-time interruption confirmed — user speech armed');
  }
}
