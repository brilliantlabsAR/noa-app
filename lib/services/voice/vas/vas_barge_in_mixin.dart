part of 'package:noa/services/voice_activity_service.dart';

/// Barge-in while the agent speaks: stop-then-verify, ducking and the
/// parallel speaker check.
mixin _VasBargeInMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  // VasGlasslessMixin
  Future<void> _scheduleGlasslessMicRestartForBarge({required String reason});

  @override
  void _onAgentSpeakingStart() {
    unawaited(
      ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.speakerId),
    );
    // Promote deferred mic on speaking — VAD never runs while recorder paused.
    if (_glasslessMicRestartDeferred && _isGlasslessVasSession) {
      final interruptionOn = ref
          .read(micMutingServiceProvider.notifier)
          .realtimeInterruptionEnabled;
      if (interruptionOn &&
          ref.read(voiceSessionModeProvider).usesCloudAgentSpeech) {
        _glasslessMicRestartDeferred = false;
        _log.info(
          '[VAS][GLASSLESS] Promoting deferred mic → barge restart '
          '(onAgentSpeakingStart)',
        );
        unawaited(
          _scheduleGlasslessMicRestartForBarge(reason: 'agent_speaking_start'),
        );
      }
    }
    _bargeListenGraceUntil = null;
    _interruptBlockedUntil = DateTime.now().add(
      const Duration(milliseconds: PipelineConfig.interruptionTtsGuardMs),
    );
    // Keep WW RNN warm through the agent utterance — barge-in reuses it.
    _wwNeedsReset = false;
    _cancelStopThenVerify(discard: true);
    _cancelSoftBargeDuck(restore: true);
    _stopCapturingInterruptionSpeech();
    _resetBargeInState();
    _bargeSidRejectCooldownUntil = null;
    _adaptiveRmsStepGate.reset();
    _loggedBargeInterruptOffThisTurn = false;
    // Fresh utterance: local TTS will [noteLastTtsPlaybackDuration]; cloud
    // falls back to wall clock in [_onPostResponseStart].
    _lastTtsPlaybackMs = 0;
    _agentSpeakingWallClockStart = DateTime.now();
    _postTtsRmsHangoverUntil = null;
    _postResponseSpeechFrames = 0;
  }

  /// Barge-in wake word or interrupt accept handler.
  @override
  Future<void> _onBargeInWakeWordAccepted() async {
    // Halo BLE: SID first, hard-stop only on accept.
    if (_isHaloBleOutputRoute() && !_isGlasslessVasSession) {
      await _beginStopThenVerifyBarge(reason: 'ww_accepted');
      return;
    }
    // Halo mic + phone speaker: SID already accepted upstream and phone TTS
    // barely couples into the glasses mic — hard-stop (no soft-duck / 2nd SID).
    if (_isHaloMicWithPhoneSpeakerOutput()) {
      _log.info(
        '[VAS] Barge-in — Halo mic + phone speaker: hard-stop (low TTS leak)',
      );
      await _confirmRealtimeInterruption();
      return;
    }
    final mode = ref.read(voiceSessionModeProvider);
    if (mode.usesCloudAgentSpeech) {
      await _confirmRealtimeInterruption();
      return;
    }
    // Phone-mic / glassless TTS: verify-then-stop without wiping speech buffer.
    await _beginStopThenVerifyBarge(reason: 'ww_accepted');
  }

  @override
  void _cancelSoftBargeDuck({required bool restore}) {
    final duck = _duckCtrl;
    final wasActive = duck != null && duck.isActive;
    duck?.cancel();
    if (!restore || !wasActive) {
      return;
    }
    unawaited(
      ref
          .read(ttsAudioServiceProvider.notifier)
          .setDuck(1.0, PipelineConfig.duckRampMs),
    );
  }

  @override
  void _cancelStopThenVerify({required bool discard}) {
    _stopThenVerifyTimer?.cancel();
    _stopThenVerifyTimer = null;
    final was = _stopThenVerifyActive;
    _stopThenVerifyActive = false;
    _stopThenVerifyGen++;
    _bargeDuckConfirmPending = false;
    _stopThenVerifySidSoftRms = false;
    if (!_isHaloBleOutputRoute()) {
      unawaited(
        ref
            .read(ttsAudioServiceProvider.notifier)
            .setDuck(1.0, PipelineConfig.duckRampMs),
      );
    }
    if (discard && was) {
      _stopCapturingInterruptionSpeech();
      _bargeInDirectSpeechFrames = 0;
      _bargeInDirectSilenceFrames = 0;
    }
  }

  int _postStopSidGatherMs() {
    if (_isHaloBleOutputRoute() && !_isGlasslessVasSession) {
      return PipelineConfig.haloPostStopSidGatherMs;
    }
    return PipelineConfig.phonePostStopSidGatherMs;
  }

  /// Gather mic audio + SID while TTS continues; hard-stop only on accept.
  @override
  Future<void> _beginStopThenVerifyBarge({required String reason}) async {
    if (_stopThenVerifyActive) {
      return;
    }
    _endEarlyDuck(restore: false);
    _stopThenVerifyActive = true;
    _stopThenVerifyGen++;
    _stopThenVerifySidSoftRms = true;
    _bargeInDirectSpeechFrames = 0;
    _bargeInDirectSilenceFrames = 0;
    _duckCtrl?.reset();
    // Keep energy-confirm audio; do not stop TTS until SID accepts.
    if (!_capturingInterruptionSpeech) {
      _startCapturingInterruptionSpeech();
    }

    // On phone speaker, soft-duck immediately:
    // 1. Gives the user instant perceptual feedback that their voice was detected.
    // 2. Reduces speaker acoustic echo into the phone mic during the gather window.
    if (!_isHaloBleOutputRoute()) {
      final depth =
          _isGlasslessVasSession && !PhoneMicService.nativeVoiceEngineLive
          ? PipelineConfig.phoneRecordBargeCheckDuckDepth
          : PipelineConfig.duckDepth;
      unawaited(
        ref
            .read(ttsAudioServiceProvider.notifier)
            .setDuck(depth, PipelineConfig.duckRampMs),
      );
    }

    // Phone on the native VP engine: count continued speech from the duck on
    // while SID gathers, instead of after SID — no added wait.
    _bargeParallelVerify =
        _isGlasslessVasSession &&
        !_isHaloBleOutputRoute() &&
        PhoneMicService.nativeVoiceEngineLive;
    _bargeParallelSidOk = null;
    _bargeParallelContinued = false;
    if (_bargeParallelVerify) {
      _bargeDuckConfirmPending = true;
      _bargeDuckVoicedFrames = 0;
      _bargeDuckRmsGatedFrames = 0;
      _bargeDuckSilenceFrames = 0;
    }

    final gatherMs = _postStopSidGatherMs();
    _log.info(
      '[VAS] Barge verify-then-stop begin ($reason) '
      'gather=${gatherMs}ms '
      'haloBle=${_isHaloBleOutputRoute()} parallel=$_bargeParallelVerify '
      '(TTS kept until SID, ducked on phone)',
    );

    _stopThenVerifyTimer?.cancel();
    _stopThenVerifyTimer = Timer(Duration(milliseconds: gatherMs), () {
      unawaited(_finishStopThenVerifyBarge());
    });
  }

  /// The goodbye plays to its end: a barge that began before it was known to
  /// be one must not stop it, and the volume comes back.
  @override
  void _dropBargeForGoodbye() {
    if (_stopThenVerifyActive) {
      _log.info('[VAS] barge_discard reason=goodbye');
      _cancelStopThenVerify(discard: true);
    }
    _endEarlyDuck(restore: true);
    _cancelSoftBargeDuck(restore: true);
  }

  /// Hard-stop TTS + flush Halo TX + hybrid interrupt (SID already accepted).
  Future<void> _hardStopAgentSpeechForBarge() async {
    if (_capturingInterruptionSpeech) {
      _interruptionPostStopOffset = _interruptionSpeechBuffer.length;
    }
    await ref
        .read(ttsAudioServiceProvider.notifier)
        .setDuck(1.0, PipelineConfig.duckRampMs);
    await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    try {
      final device = ref.read(deviceControllerProvider.notifier);
      device.clearHaloSpeakerQueue(reason: 'bargeHardStop');
      // stopSpeaking already requests forcePlaybackRearm; clearing alone leaves
      // firmware TX in underrun comfort (logs say speaking, Halo silent).
    } catch (e) {
      _log.warning('[VAS] clearHaloSpeakerQueue on barge accept: $e');
    }
    if (ref.read(agentSpeakingProvider)) {
      ref.read(agentSpeakingProvider.notifier).reset();
    }

    final mode = ref.read(voiceSessionModeProvider);
    if (mode.usesCloudAgentSpeech) {
      try {
        ref
            .read(liveKitControllerProvider.notifier)
            .suppressAgentPcmForBargeIn();
      } catch (e) {
        _log.warning('[VAS] suppressAgentPcmForBargeIn: $e');
      }
      unawaited(_hybridBargeInterruptOnly());
    }

    try {
      // stopSpeaking already resumed VAD and may have cleared recent —
      // preserve any leftover for STT seed in commit.
      resumeInference(afterTts: true, preserveRecentAudio: true);
    } catch (_) {}
  }

  /// Hybrid interrupt without STT seed (called only after SID accept).
  Future<void> _hybridBargeInterruptOnly() async {
    if (!ref.read(voiceSessionModeProvider).usesCloudAgentSpeech) {
      return;
    }
    final rpc = ref.read(agentRpcClientProvider.notifier);
    try {
      final interruptResult = await rpc.interruptAgent();
      _log.info('[VAS] hybrid barge interrupt (post-SID): $interruptResult');
    } catch (e) {
      _log.warning('[VAS] hybrid barge interrupt (post-SID): $e');
    }
  }

  Future<void> _finishStopThenVerifyBarge() async {
    if (!_stopThenVerifyActive) {
      return;
    }
    _stopThenVerifyTimer = null;
    final gen = _stopThenVerifyGen;

    if (_speakerCheckInFlight) {
      // Retry shortly rather than drop the barge attempt.
      _stopThenVerifyTimer = Timer(const Duration(milliseconds: 80), () {
        unawaited(_finishStopThenVerifyBarge());
      });
      return;
    }

    // SID while TTS still playing — reject must leave agent speech alone.
    final speakerOk = await _verifySpeakerForWakeFire(bargeIn: true);
    // Cancelled while SID ran (TTS ended, new utterance, teardown) — the
    // capture is gone, so neither stop TTS nor seed a turn from it.
    // A newer verify may have begun meanwhile — the generation tells them apart.
    if (!_stopThenVerifyActive || gen != _stopThenVerifyGen) {
      _log.info('[VAS] Barge verify finished after cancel — ignored');
      return;
    }
    if (_bargeParallelVerify) {
      _onBargeParallelSid(speakerOk, gen);
      return;
    }
    if (!speakerOk) {
      _stopThenVerifyActive = false;
      _stopThenVerifySidSoftRms = false;
      if (!_isHaloBleOutputRoute()) {
        unawaited(
          ref
              .read(ttsAudioServiceProvider.notifier)
              .setDuck(1.0, PipelineConfig.duckRampMs),
        );
      }
      _log.info(
        '[VAS] barge_discard reason=sid_pre_stop '
        '(${_lastBargeVerifyRejectReason ?? "sid"}, '
        'n=${_interruptionSpeechBuffer.length}) — keeping agent TTS (volume restored)',
      );
      _noteBargeReject('sid_pre_stop');
      _keepRejectedBargeSpeech();
      _stopCapturingInterruptionSpeech();
      _bargeInDirectSpeechFrames = 0;
      _bargeInDirectSilenceFrames = 0;
      _resetBargeInState();
      return;
    }

    // Native VP engine only; the record-plugin phone mic (+74 path) stops TTS
    // at once on SID ok, like below.
    if (_isGlasslessVasSession &&
        PhoneMicService.nativeVoiceEngineLive &&
        !_isHaloBleOutputRoute()) {
      // Phone speaker: echo scores overlap the owner's SID (device logs
      // 2026-09-22: echo 0.25–0.42 accepted). Keep TTS ducked — echo can't
      // keep VAD voiced at duck depth — and stop only on continued speech.
      _beginBargeDuckConfirm(gen);
      return;
    }
    await _acceptStopThenVerifyBarge();
  }

  /// Phone barge after SID accept: TTS stays ducked; [_updateBargeDuckConfirm]
  /// stops it once the user keeps talking, else volume is restored.
  void _beginBargeDuckConfirm(int gen) {
    _bargeDuckConfirmPending = true;
    _bargeDuckVoicedFrames = 0;
    _bargeDuckRmsGatedFrames = 0;
    _bargeDuckSilenceFrames = 0;
    _log.info(
      '[VAS] Barge SID ok '
      '(sid=${_lastBargeSidScore?.toStringAsFixed(3) ?? "n/a"}) — TTS ducked, '
      'waiting for ${PipelineConfig.phoneBargeContinueSpeechMs}ms more speech',
    );
    _stopThenVerifyTimer?.cancel();
    _stopThenVerifyTimer = Timer(
      const Duration(milliseconds: PipelineConfig.phoneBargeContinueWindowMs),
      () {
        if (gen == _stopThenVerifyGen && _bargeDuckConfirmPending) {
          _discardBargeDuckConfirm('duck_window_timeout');
        }
      },
    );
  }

  /// Duck-confirm speech prob for one frame. Raw VAD, like the soft-duck
  /// continuation: the interruption RMS gate keeps its full-volume echo bar,
  /// so once TTS is ducked it zeroed the user's own frames (device 05:50:
  /// voiced=0ms with the mouth on the phone).
  @override
  double _bargeDuckFrameProb(
    List<double> chunk, {
    required double rawVadProb,
    required double prob,
  }) {
    final duckRms = audioRmsEnergyAc(chunk);
    var duckProb = duckRms >= SpeakerIdConstants.bargeAcceptMinRms
        ? rawVadProb
        : 0.0;
    if (duckProb >= _effectiveInterruptionVadThreshold() && prob == 0.0) {
      _bargeDuckRmsGatedFrames++;
    }
    // Native engine: echo is ~0 RMS, so a loud frame is the user even when
    // voice processing garbles VAD (device 14:30: SID ok twice, then
    // duck_no_continuation at voiced=64–128ms).
    if (_isGlasslessVasSession &&
        PhoneMicService.nativeVoiceEngineLive &&
        duckRms >= PipelineConfig.phoneEarlyDuckRms) {
      duckProb = 1.0;
    }
    return duckProb;
  }

  /// Per VAD frame while [_bargeDuckConfirmPending].
  @override
  void _updateBargeDuckConfirm(double prob) {
    if (prob >= _effectiveInterruptionVadThreshold()) {
      _bargeDuckSilenceFrames = 0;
      _bargeDuckVoicedFrames++;
      if (_bargeDuckVoicedFrames * _vadFrameMs >=
          PipelineConfig.phoneBargeContinueSpeechMs) {
        _bargeDuckConfirmPending = false;
        if (_bargeParallelVerify) {
          _onBargeParallelContinued();
          return;
        }
        _stopThenVerifyTimer?.cancel();
        _stopThenVerifyTimer = null;
        unawaited(_acceptStopThenVerifyBarge());
      }
      return;
    }
    _bargeDuckSilenceFrames++;
    if (_bargeDuckSilenceFrames * _vadFrameMs >=
        PipelineConfig.phoneBargeContinueSilenceMs) {
      _discardBargeDuckConfirm('duck_no_continuation');
    }
  }

  void _discardBargeDuckConfirm(String reason) {
    _bargeDuckConfirmPending = false;
    _log.info(
      '[VAS] barge_discard reason=$reason '
      '(voiced=${_bargeDuckVoicedFrames * _vadFrameMs}ms, '
      'rmsGated=$_bargeDuckRmsGatedFrames) — echo, TTS restored',
    );
    _noteBargeReject(reason);
    _cancelStopThenVerify(discard: true);
    _resetBargeInState();
  }

  /// Native engine: echo is cancelled to ~0 RMS, so an RMS rise during TTS is
  /// the user. Dip TTS at once so voice processing stops garbling the user's
  /// voice and VAD can confirm; restore after a quiet run with no confirm.
  @override
  void _updateEarlyDuck({required double rms, required double prob}) {
    final loud = rms >= PipelineConfig.phoneEarlyDuckRms;
    if (!_earlyDuckActive) {
      _earlyDuckHotFrames = loud ? _earlyDuckHotFrames + 1 : 0;
      if (_earlyDuckHotFrames < PipelineConfig.phoneEarlyDuckFrames) {
        return;
      }
      _earlyDuckActive = true;
      _earlyDuckQuietFrames = 0;
      _log.info(
        '[VAS] Barge early dip (rms=${rms.toStringAsFixed(3)}) — '
        'TTS → ${PipelineConfig.phoneEarlyDuckDepth}',
      );
      unawaited(
        ref
            .read(ttsAudioServiceProvider.notifier)
            .setDuck(
              PipelineConfig.phoneEarlyDuckDepth,
              PipelineConfig.duckRampMs,
            ),
      );
      return;
    }
    final voiced = prob >= _effectiveInterruptionVadThreshold();
    _earlyDuckQuietFrames = (loud || voiced) ? 0 : _earlyDuckQuietFrames + 1;
    if (_earlyDuckQuietFrames * _vadFrameMs <
            PipelineConfig.phoneEarlyDuckReleaseMs ||
        _bargeInDirectSpeechFrames > 0) {
      return;
    }
    _log.info('[VAS] Barge early dip released — no speech followed');
    _endEarlyDuck(restore: true);
  }

  /// [restore] false when the verify path takes the duck over.
  void _endEarlyDuck({required bool restore}) {
    final was = _earlyDuckActive;
    _earlyDuckActive = false;
    _earlyDuckHotFrames = 0;
    _earlyDuckQuietFrames = 0;
    if (was && restore) {
      unawaited(
        ref
            .read(ttsAudioServiceProvider.notifier)
            .setDuck(1.0, PipelineConfig.duckRampMs),
      );
    }
  }

  /// Phone barge diagnostic: one line per ~1 s of TTS showing whether the
  /// mic heard speech (raw VAD), and whether the RMS gate then dropped it.
  @override
  void _noteBargeMicWindow({
    required double rawVadProb,
    required double gatedProb,
    required double rms,
  }) {
    final threshold = _effectiveInterruptionVadThreshold();
    _bargeMicWinFrames++;
    if (rawVadProb >= threshold) {
      _bargeMicWinRawVoiced++;
      if (gatedProb < threshold) {
        _bargeMicWinGated++;
      }
    }
    if (rawVadProb > _bargeMicWinMaxRaw) {
      _bargeMicWinMaxRaw = rawVadProb;
    }
    if (rms > _bargeMicWinMaxRms) {
      _bargeMicWinMaxRms = rms;
    }
    if (_bargeMicWinFrames * _vadFrameMs < 1000) {
      return;
    }
    _log.info(
      '[VAS][BARGE_MIC] 1s: rawVoiced=$_bargeMicWinRawVoiced/'
      '$_bargeMicWinFrames rmsGated=$_bargeMicWinGated '
      'maxRaw=${_bargeMicWinMaxRaw.toStringAsFixed(2)} '
      'maxRms=${_bargeMicWinMaxRms.toStringAsFixed(3)} '
      'gate=${_adaptiveRmsStepGate.effectiveGate.toStringAsFixed(3)} '
      'native=${PhoneMicService.nativeVoiceEngineLive}',
    );
    _bargeMicWinFrames = 0;
    _bargeMicWinRawVoiced = 0;
    _bargeMicWinGated = 0;
    _bargeMicWinMaxRaw = 0;
    _bargeMicWinMaxRms = 0;
  }

  /// Parallel verify: first SID result. TTS stops once speech has also
  /// continued; a reject waits for that too, then retries SID once.
  void _onBargeParallelSid(bool ok, int gen) {
    _bargeParallelSidOk = ok;
    _log.info(
      '[VAS] Barge SID ${ok ? "ok" : "reject"} (parallel, '
      'sid=${_lastBargeSidScore?.toStringAsFixed(3) ?? "n/a"}, '
      'voiced=${_bargeDuckVoicedFrames * _vadFrameMs}ms, '
      'rmsGated=$_bargeDuckRmsGatedFrames, '
      'continued=$_bargeParallelContinued)',
    );
    if (_bargeParallelContinued) {
      if (ok) {
        unawaited(_acceptStopThenVerifyBarge());
      } else {
        unawaited(_retryBargeSidOnDuckedAudio(gen));
      }
      return;
    }
    // Native engine: echo is ~0 RMS, so VAD confirm + SID already prove the
    // user. The continued-speech wait dropped real barges at normal distance
    // (device 15:27: SID ok 0.268 / 0.308, then duck_no_continuation at
    // voiced=224–256ms; only mouth-on-mic reached 320ms).
    // Needs a little voiced audio too: at 32 ms a borderline SID (0.300) cut
    // Noa off and sent "Lambet board." (device 15:37:43).
    if (ok &&
        _isGlasslessVasSession &&
        PhoneMicService.nativeVoiceEngineLive &&
        _bargeDuckVoicedFrames * _vadFrameMs >=
            PipelineConfig.phoneNativeSidAcceptMinVoicedMs) {
      _bargeDuckConfirmPending = false;
      _stopThenVerifyTimer?.cancel();
      _stopThenVerifyTimer = null;
      _log.info('[VAS] Barge SID ok on native engine — stopping TTS now');
      unawaited(_acceptStopThenVerifyBarge());
      return;
    }
    // Still waiting for continued speech — its silence/window rules decide.
    _stopThenVerifyTimer?.cancel();
    _stopThenVerifyTimer = Timer(
      Duration(
        milliseconds:
            PipelineConfig.phoneBargeContinueWindowMs - _postStopSidGatherMs(),
      ),
      () {
        if (gen == _stopThenVerifyGen && _bargeDuckConfirmPending) {
          _discardBargeDuckConfirm('duck_window_timeout');
        }
      },
    );
  }

  /// Parallel verify: speech continued while ducked.
  void _onBargeParallelContinued() {
    _bargeParallelContinued = true;
    final sidOk = _bargeParallelSidOk;
    if (sidOk == null) {
      // SID still running — [_onBargeParallelSid] finishes the barge.
      return;
    }
    _stopThenVerifyTimer?.cancel();
    _stopThenVerifyTimer = null;
    if (sidOk) {
      unawaited(_acceptStopThenVerifyBarge());
    } else {
      unawaited(_retryBargeSidOnDuckedAudio(_stopThenVerifyGen));
    }
  }

  /// First SID rejected but the user kept talking: score once more. The
  /// newest audio was recorded with TTS ducked, so echo no longer masks it.
  Future<void> _retryBargeSidOnDuckedAudio(int gen) async {
    // The first reject armed the spam cooldown; this retry is the planned one.
    _bargeSidRejectCooldownUntil = null;
    final ok = await _verifySpeakerForWakeFire(bargeIn: true);
    if (!_stopThenVerifyActive || gen != _stopThenVerifyGen) {
      return;
    }
    _log.info(
      '[VAS] Barge SID retry on ducked audio '
      '${ok ? "ok" : "reject"} '
      '(sid=${_lastBargeSidScore?.toStringAsFixed(3) ?? "n/a"})',
    );
    if (ok) {
      await _acceptStopThenVerifyBarge();
      return;
    }
    _discardBargeDuckConfirm('sid_retry');
  }

  /// SID accepted (and, on phone, speech continued): stop TTS, seed the turn.
  Future<void> _acceptStopThenVerifyBarge() async {
    if (!_stopThenVerifyActive) {
      return;
    }
    _log.info(
      '[VAS] Barge-in confirmed (verify-then-stop'
      '${_lastBargeSidScore != null ? ", sid=${_lastBargeSidScore!.toStringAsFixed(3)}" : ""}) '
      '— hard-stopping TTS',
    );
    // Stay active through hard-stop + commit so postResponse (ours, or a late
    // one) does not wipe the accepted SID/STT seed.
    _stopThenVerifyHardStopping = true;
    try {
      await _hardStopAgentSpeechForBarge();
      await _commitStopThenVerifyBarge();
    } finally {
      _stopThenVerifyHardStopping = false;
      _stopThenVerifyActive = false;
      _stopThenVerifySidSoftRms = false;
    }
  }
}
