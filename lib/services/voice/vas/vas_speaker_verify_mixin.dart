part of 'package:noa/services/voice_activity_service.dart';

/// Wake-word thresholds, audio snapshots and speaker verification
/// before a wake or barge-in fires.
mixin _VasSpeakerVerifyMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  // VasStandbyMixin
  void _clearStandbyWakeScoringFlags();
  bool _isStandbyAadWwGraceActive();

  @override
  double _effectiveWakeWordThreshold() {
    final graceUntil = _postStandbyWwGraceUntil;
    final idleThreshold = _idleWakeWordThreshold();
    if (graceUntil != null && DateTime.now().isBefore(graceUntil)) {
      // Post-standby wake audio is clipped by the AAD mic start — score at
      // the grace threshold (0.5) so a real Hey Noa at ~0.59 still fires.
      final graceThreshold = math.min(
        idleThreshold,
        StandbyConfig.postStandbyWwGraceThreshold,
      );
      if (_speechOnsetConfirmed && _wwThresholdAtOnset != null) {
        return math.min(_wwThresholdAtOnset!, graceThreshold);
      }
      return graceThreshold;
    }
    if (_speechOnsetConfirmed && _wwThresholdAtOnset != null) {
      return _wwThresholdAtOnset!;
    }
    return idleThreshold;
  }

  @override
  void _resetWakeWordThresholdState() {
    _wwThresholdAtOnset = null;
  }

  List<double> _recentAudioSnapshot() {
    final recent = _recentAudio.toList();
    const cap = PipelineConfig.wwMaxBufferedSamples;
    if (recent.length <= cap) {
      return recent;
    }
    return recent.sublist(recent.length - cap);
  }

  /// Audio for speaker-id at wake fire.
  ///
  /// [_wwBuffer] is consumed chunk-by-chunk during scoring, so at fire time it
  /// only holds post-phrase leftovers. The [_recentAudio] ring (last ~2s) still
  /// contains the full wake phrase — trim its leading hush so silence does not
  /// dominate the embedding.
  List<double> _speakerVerifyAudioSnapshot() {
    final source = _recentAudioSnapshot();
    if (source.isEmpty) {
      return source;
    }
    return _trimLeadingLowEnergy(source, minKeepSamples: 8000);
  }

  List<double> _bargeInVerifyAudioSnapshot() {
    if (_capturingInterruptionSpeech && _interruptionSpeechBuffer.isNotEmpty) {
      final buf = List<double>.from(_interruptionSpeechBuffer);
      const preferSamples = 9600; // 0.6 s @ 16 kHz
      final clip = buf.length <= preferSamples
          ? buf
          : buf.sublist(buf.length - preferSamples);
      return _trimLeadingLowEnergy(clip, minKeepSamples: 4800);
    }
    return _speakerVerifyAudioSnapshot();
  }

  /// Verify-then-stop: score several short tail windows and keep the best.
  /// User speech at the end of gather often scores higher than a TTS-heavy
  /// 600 ms average (e.g. 0.16 vs reject at 0.18).
  Future<(bool accepted, double score, List<double> audio, double rms)>
  _verifyBargeInBestTailClip({
    required SpeakerIdNotifier speaker,
    required double threshold,
    required double sidMinRms,
  }) async {
    final buf = List<double>.from(_interruptionSpeechBuffer);
    const tailSizes = <int>[3200, 6400, 9600];
    final candidates = <List<double>>[];
    for (final size in tailSizes) {
      if (buf.length < size) {
        continue;
      }
      final clip = _trimLeadingLowEnergy(
        buf.sublist(buf.length - size),
        minKeepSamples: math.max(2400, size ~/ 2),
      );
      if (clip.length >= 2400) {
        candidates.add(clip);
      }
    }
    if (candidates.isEmpty) {
      final snap = _bargeInVerifyAudioSnapshot();
      final snapRms = SpeakerIdService.computeRms(snap);
      final (accepted, score) = await speaker.verify(
        snap,
        threshold: threshold,
      );
      return (accepted, score, snap, snapRms);
    }

    var verified = false;
    var bestAccepted = false;
    var bestScore = double.negativeInfinity;
    List<double> bestAudio = candidates.first;
    var bestRms = 0.0;
    for (final clip in candidates) {
      final clipRms = SpeakerIdService.computeRms(clip);
      if (clipRms < sidMinRms) {
        continue;
      }
      final (accepted, score) = await speaker.verify(
        clip,
        threshold: threshold,
      );
      verified = true;
      if (score > bestScore) {
        bestScore = score;
        bestAccepted = accepted;
        bestAudio = clip;
        bestRms = clipRms;
      }
    }
    if (!verified) {
      final snap = _bargeInVerifyAudioSnapshot();
      final snapRms = SpeakerIdService.computeRms(snap);
      final (accepted, score) = await speaker.verify(
        snap,
        threshold: threshold,
      );
      return (accepted, score, snap, snapRms);
    }
    return (bestAccepted, bestScore, bestAudio, bestRms);
  }

  /// Drop leading near-silence so speaker-id embeds speech, not hush.
  List<double> _trimLeadingLowEnergy(
    List<double> samples, {
    required int minKeepSamples,
  }) {
    return SpeakerIdService.trimLeadingLowEnergy(
      samples,
      minKeepSamples: minKeepSamples,
    );
  }

  @override
  Future<bool> _verifySpeakerForWakeFire({required bool bargeIn}) async {
    final speaker = ref.read(speakerIdNotifierProvider.notifier);
    if (!speaker.gatingActive) {
      if (!speaker.isEnrolled) {
        _log.fine(
          '[VAS] Speaker gate inactive — no enrollment, allowing wake '
          '(modelReady=${speaker.modelReady} bargeIn=$bargeIn)',
        );
        return true;
      }
      if (!bargeIn) {
        unawaited(
          ref
              .read(modelRegistryProvider.notifier)
              .ensureReady(ModelId.speakerId),
        );
        final now = DateTime.now();
        final lastToast = _lastSpeakerIdLoadingToastAt;
        if (lastToast == null ||
            now.difference(lastToast) > const Duration(seconds: 20)) {
          _lastSpeakerIdLoadingToastAt = now;
          showAppToast(
            'Voice profile is still loading — Hey Noa works, voice check resumes in a moment',
          );
        }
        _log.warning(
          '[VAS] Speaker gate inactive — enrolled but model not ready; '
          'allowing wake while SID loads (bargeIn=false)',
        );
        return true;
      }
      await ref
          .read(modelRegistryProvider.notifier)
          .ensureReady(ModelId.speakerId);
      if (!speaker.gatingActive) {
        _log.info(
          '[VAS] barge_reject reason=sid_not_ready — keeping agent TTS',
        );
        _noteBargeReject('sid_not_ready');
        _lastBargeVerifyRejectReason = 'sid_not_ready';
        return false;
      }
    }
    if (bargeIn && _isBargeSidRejectCooldownActive()) {
      _lastBargeVerifyRejectReason = 'cooldown';
      return false;
    }
    if (_speakerCheckInFlight) {
      _lastBargeVerifyRejectReason = 'inflight';
      return false;
    }
    _speakerCheckInFlight = true;
    _lastBargeVerifyRejectReason = null;
    try {
      final usesInterruptClip =
          bargeIn &&
          _capturingInterruptionSpeech &&
          _interruptionSpeechBuffer.isNotEmpty;
      final useBestTail =
          bargeIn && _stopThenVerifySidSoftRms && usesInterruptClip;
      var audio = bargeIn
          ? _bargeInVerifyAudioSnapshot()
          : _speakerVerifyAudioSnapshot();

      // On fresh standby wake, the audio ring buffer may hold only 100-200ms
      // (< 4800 samples) because the BLE stream just started. Resemblyzer embedding
      // requires >= 300ms (4800 samples) to compute a valid vocal tract representation.
      // Gather incoming BLE audio chunks for up to 250ms (like barge-in gather) so
      // Resemblyzer has enough speech to compute a high-confidence biometric score (~0.50).
      if (!bargeIn &&
          (_isStandbyAadWwGraceActive() || _standbyAadVoiceWake) &&
          audio.length < 4800) {
        final stopwatch = Stopwatch()..start();
        while (audio.length < 4800 && stopwatch.elapsedMilliseconds < 250) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          audio = _speakerVerifyAudioSnapshot();
        }
        _log.info(
          '[VAS] Standby wake SID gather completed in ${stopwatch.elapsedMilliseconds}ms '
          '(samples=${audio.length})',
        );
      }

      var rms = SpeakerIdService.computeRms(audio);
      if (!useBestTail && (audio.isEmpty || rms < SpeakerIdConstants.minRms)) {
        _log.info(
          '[VAS] Speaker verify skipped — weak clip '
          '(samples=${audio.length} rms=${rms.toStringAsFixed(4)})',
        );
        if (bargeIn) {
          _lastBargeVerifyRejectReason = 'weak';
        }
        return false;
      }
      final sidMinRms = _effectiveBargeSidMinRms();
      // Skip SID embed when clip energy is below the barge floor.
      if (!useBestTail && bargeIn && rms < sidMinRms) {
        _log.info(
          '[VAS] barge_reject reason=sid_rms (early) '
          'rms=${rms.toStringAsFixed(4)} '
          'min=${sidMinRms.toStringAsFixed(4)}',
        );
        _noteBargeReject('sid_rms');
        _lastBargeVerifyRejectReason = 'sid_rms';
        _armBargeSidRejectCooldown();
        return false;
      }
      final glasslessPhone = _isGlasslessVasSession;
      var threshold = bargeIn
          ? SpeakerIdConstants.verifyInterruptionThresholdForSession(
              glasslessPhone: glasslessPhone,
            )
          : SpeakerIdConstants.verifyThresholdForSession(
              glasslessPhone: glasslessPhone,
            );
      // Phone speaker TTS → mic echo lowers the SID score vs clean enrollment.
      // Applies to both:
      //   • Halo mic + phone speaker (remote phone speaker)
      //   • Glassless phone mic + phone speaker (most severe: mic and speaker
      //     are on the same device, AEC residual still colors the embedding)
      // Both cases use [verifyInterruptionThresholdPhoneSpeakerEcho] (0.18).
      if (bargeIn && _isPhoneSpeakerOutputRoute()) {
        threshold = math.min(
          threshold,
          SpeakerIdConstants.verifyInterruptionThresholdPhoneSpeakerEcho,
        );
      }
      // AAD wake clips the verify window — lower the floor during grace so a
      // real owner (~0.17) is not rejected before the buffer fills.
      final graceUntil = _postStandbyWwGraceUntil;
      if (!bargeIn &&
          graceUntil != null &&
          DateTime.now().isBefore(graceUntil)) {
        threshold = math.min(
          threshold,
          StandbyConfig.postStandbySpeakerVerifyThreshold,
        );
      }
      late final bool accepted;
      late final double score;
      if (useBestTail) {
        final result = await _verifyBargeInBestTailClip(
          speaker: speaker,
          threshold: threshold,
          sidMinRms: sidMinRms,
        );
        accepted = result.$1;
        score = result.$2;
        audio = result.$3;
        rms = result.$4;
        if (audio.isEmpty || rms < SpeakerIdConstants.minRms) {
          _log.info(
            '[VAS] Speaker verify skipped — weak tail clip '
            '(samples=${audio.length} rms=${rms.toStringAsFixed(4)})',
          );
          _lastBargeVerifyRejectReason = 'weak';
          return false;
        }
      } else {
        final verifyResult = await speaker.verify(audio, threshold: threshold);
        accepted = verifyResult.$1;
        score = verifyResult.$2;
      }
      final enrolledRoute = speaker.service.enrolledMicRoute ?? 'unknown';
      final sessionRoute = SpeakerIdConstants.micRouteForSession(
        glasslessPhone: glasslessPhone,
      );
      _log.info(
        '[VAS] Speaker verify score=${score.toStringAsFixed(3)} '
        'accepted=$accepted bargeIn=$bargeIn threshold=$threshold '
        'src=${usesInterruptClip ? 'interrupt' : 'ring'} '
        'samples=${audio.length} rms=${rms.toStringAsFixed(4)} '
        'wwBuf=${_wwBuffer.length} recent=${_recentAudio.length} '
        'enrolledMicRoute=$enrolledRoute sessionMicRoute=$sessionRoute',
      );
      if (UserPrefs().speakerLabDebugEnabled) {
        ref
            .read(speakerLabTraceProvider.notifier)
            .recordVerify(
              score: score,
              accepted: accepted,
              threshold: threshold,
              rms: rms,
              samples: audio.length,
              bargeIn: bargeIn,
            );
      }
      var ok = accepted;
      if (ok && bargeIn && rms < sidMinRms) {
        ok = false;
        _log.info(
          '[VAS] barge_reject reason=sid_rms '
          'rms=${rms.toStringAsFixed(4)} '
          'min=${sidMinRms.toStringAsFixed(4)} '
          'score=${score.toStringAsFixed(3)}',
        );
        _noteBargeReject('sid_rms');
        _lastBargeVerifyRejectReason = 'sid_rms';
        _armBargeSidRejectCooldown();
      }
      // Halo speaker leak scores just above the mid-TTS floor. Echo-level
      // clips need an owner-grade score; louder clips keep the soft floor.
      if (ok &&
          bargeIn &&
          _stopThenVerifyActive &&
          !glasslessPhone &&
          _isHaloBleOutputRoute()) {
        final echoThreshold = SpeakerIdConstants.haloMidTtsBargeThreshold(rms);
        if (score < echoThreshold) {
          ok = false;
          _log.info(
            '[VAS] barge_reject reason=sid_echo_level '
            'rms=${rms.toStringAsFixed(4)} '
            'score=${score.toStringAsFixed(3)} '
            'min=${echoThreshold.toStringAsFixed(2)}',
          );
          _noteBargeReject('sid_echo_level');
          _lastBargeVerifyRejectReason = 'sid_echo_level';
          _armBargeSidRejectCooldown();
        }
      }
      if (!ok && score < threshold) {
        if (enrolledRoute != sessionRoute) {
          _log.info(
            '[VAS] Speaker verify rejected — re-enroll on this mic '
            '(phone vs Halo profiles are not interchangeable; '
            'enrolled=$enrolledRoute session=$sessionRoute)',
          );
        } else {
          _log.info(
            '[VAS] Speaker verify rejected — score below threshold '
            '(enrolled=$enrolledRoute session=$sessionRoute)',
          );
        }
      }
      if (ok && speaker.isEnrolled) {
        unawaited(
          speaker.maybeBlendHighConfidenceSample(
            audio,
            score: score,
            glasslessPhone: glasslessPhone,
          ),
        );
      }
      if (bargeIn) {
        _lastBargeSidScore = score;
        if (!ok) {
          _lastBargeVerifyRejectReason ??= 'sid';
          _armBargeSidRejectCooldown();
        } else {
          _lastBargeVerifyRejectReason = null;
        }
      }
      return ok;
    } finally {
      _speakerCheckInFlight = false;
    }
  }

  /// Soft reset after speaker-ID rejects a wake fire — clear buffers without
  /// re-arming wake_word model reset (preserves rolling classifier state).
  @override
  void _resetAfterSpeakerReject({required bool bargeIn}) {
    if (bargeIn) {
      _resetBargeInState();
      _wwBuffer.clear();
      _wwNeedsReset = false;
      return;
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
    _wwPrefillSamplesAtOnset = 0;
    _wwChunksScoredThisWindow = 0;
    _clearStandbyWakeScoringFlags();
    _wwNeedsReset = false;
    _vadBuffer.clear();
    _wwBuffer.clear();
    _vadNeedsReset = true;
    _stopCapturingInterruptionSpeech();
  }
}
