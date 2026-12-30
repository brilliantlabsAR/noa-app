part of 'package:noa/services/voice_activity_service.dart';

/// VAD and turn tracking per frame: user turn open / close, barge grace,
/// pause-resume splits and early-arm checks.
mixin _VasVadMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  // VasFormFillMixin
  Future<void> _finishFormCapture({required String reason});
  // VasGlasslessMixin
  Future<void> _scheduleGlasslessMicRestartForBarge({required String reason});
  // VasHaloSessionMixin
  Future<void> stop({bool unloadModels = true});
  // VasNoteTakingMixin
  void _beginCapturingAmbientStt();
  Future<void> _finishCapturingAmbientStt();
  bool get _isNoteTakingActive;
  // VasStandbyMixin
  void _clearStandbyWakeScoringFlags();
  bool _isStandbyAadWwGraceActive();

  // ── VAD ──────────────────────────────────────────────────────

  @override
  Future<void> _runVadAndTurnTracking() async {
    if (isDeviceModeSwitchInProgress()) {
      return;
    }

    while (_vadBuffer.length >= _vadChunkSamples) {
      final chunk = _vadBuffer.sublist(0, _vadChunkSamples);
      _vadBuffer.removeRange(0, _vadChunkSamples);

      double prob = 0.0;
      try {
        final inputJson = <String, dynamic>{
          'audio': qlipInferAudioInput(chunk),
        };
        if (_vadNeedsReset) {
          inputJson['reset_state'] = true;
          _vadNeedsReset = false;
        }
        final result = await QlipSdk.infer(
          modelName: _vadModel,
          inputJson: inputJson,
        );
        prob = (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
      } catch (e) {
        final msg = e.toString();
        if (msg.contains('SDK not initialized') ||
            msg.contains('initialization previously failed')) {
          _log.warning(
            '[VAS] Stopping VAD pipeline — SDK not initialized. '
            'Restart the app to try again.',
          );
          _pipelineHalted = true;
          unawaited(stop());
          return;
        }
        if (isUnknownNativeModelError(e)) {
          if (isDeviceModeSwitchInProgress()) {
            _log.fine('[VAS] VAD infer skipped — model not loaded');
            return;
          }
          scheduleUnknownNativeRecover(e, fallbackId: ModelId.vad);
          return;
        }
        _log.warning('[VAS] VAD infer error: $e');
        continue;
      }

      // Raw VAD before RMS gate (phone duck continuation).
      final rawVadProb = prob;
      if (_shouldApplyInterruptionRmsGate()) {
        final rms = audioRmsEnergyAc(chunk);
        if (!_interruptionRmsAllowsChunk(rms)) {
          // Throttled by fine level — diagnose shout vs leak filtering.
          _log.fine(
            '[VAS] barge_reject reason=rms_gate rms=${rms.toStringAsFixed(4)}',
          );
          _noteBargeReject('rms_gate');
          prob = 0.0;
        }
      }

      ref.read(vasMicPipelineMonitorProvider.notifier).noteVad(prob);

      final isSpeech = prob > PipelineConfig.vadThreshold;
      final p = state.phase;

      if (p == VoiceActivityPhase.listening) {
        if (_speechOnsetConfirmed) {
          // listeningWakeWord: count trailing silence; reset on continued speech.
          if (prob < PipelineConfig.vadNegThreshold) {
            _silenceFrameCount++;
            // silenceFrames × 32ms → back to VAD.
            if (_silenceFrameCount >= PipelineConfig.silenceFrames) {
              final holdUntil = _aadStandbyWwSilenceHoldUntil;
              final aadGrace =
                  _standbyAadVoiceWake && _isStandbyAadWwGraceActive();
              if ((holdUntil != null && DateTime.now().isBefore(holdUntil)) ||
                  aadGrace) {
                _silenceFrameCount = PipelineConfig.silenceFrames - 1;
              } else {
                _aadStandbyWwSilenceHoldUntil = null;
                _clearStandbyWakeScoringFlags();
                _transitionToVAD();
              }
            } else {
              _deferStandbyEvaluateVoiceIdleSilence();
            }
          } else {
            _silenceFrameCount = 0; // user still speaking — keep listening
            if (_shouldRecordSpeechForStandby(prob)) {
              _deferStandbyRecordSpeechActivity();
            }
          }
        } else {
          // listeningVAD: accumulate speech frames until onset threshold.
          if (isSpeech) {
            _speechFrameCount++;
            _onsetGapFrames = 0; // gap resolved — speech resumed
            _idleSilenceFrameCount = 0;
            if (_shouldRecordSpeechForStandby(prob)) {
              _deferStandbyRecordSpeechActivity();
            }
            if (_speechFrameCount >= PipelineConfig.vadOnsetFrames) {
              _deferStandbyRecordSpeechActivity(confirmedSpeech: true);
              // Red dot pulse removed — plan says no red dot in any state.
              // _transitionToWakeWord() zeros _postTransitionSilenceFrames internally.
              if (_isNoteTakingActive) {
                // Open note: never score WW — start/continue the clip.
                _speechFrameCount = PipelineConfig.vadOnsetFrames;
                _silenceFrameCount = 0;
                _beginCapturingAmbientStt();
              } else {
                _transitionToWakeWord();
                // Do not drain buffered VAD chunks as WW silence in this pump —
                // _runWakeWordIfActive runs next and needs the prefilled ww buffer.
                break;
              }
            }
          } else {
            _idleSilenceFrameCount++;
            if (_isNoteTakingActive && prob < PipelineConfig.vadNegThreshold) {
              // Sentence boundary commits the clip; the note stays open
              // until the button ends it (no silence hangover).
              _silenceFrameCount++;
              if (_silenceFrameCount == PipelineConfig.silenceFrames) {
                unawaited(_finishCapturingAmbientStt());
              }
            } else if (_isNoteTakingActive) {
              _silenceFrameCount = 0;
              if (_shouldRecordSpeechForStandby(prob)) {
                _deferStandbyRecordSpeechActivity(confirmedSpeech: true);
              }
            }

            // ── Onset gap tolerance ─────────────────────────────────────────
            // "Hey Noa" has a natural phoneme gap between the two words
            // (~32–64 ms). Without tolerance, a single silence frame wipes
            // the onset accumulator and WW mode is never reached.
            // Allow up to _onsetGapTolerance consecutive silence frames
            // mid-onset before resetting. Once the gap exceeds the budget
            // OR no speech had started yet, reset fully.
            if (_speechFrameCount > 0) {
              _onsetGapFrames++;
              if (_onsetGapFrames <= _onsetGapTolerance) {
                // Tolerate this gap — do NOT reset speech counter yet.
              } else {
                // Gap too wide — genuine pause, not a phoneme boundary.
                _speechFrameCount = 0;
                _onsetGapFrames = 0;
              }
            } else {
              // No onset accumulation started — ordinary silence.
              _onsetGapFrames = 0;
            }

            if (_postTransitionSilenceFrames > 0) {
              _postTransitionSilenceFrames--;
              if (_postTransitionSilenceFrames == 0) {
                _vadNeedsReset = true;
                _log.info(
                  '[VAS] 🔄 Post-transition fast reset fired '
                  '(chunk=#$_micChunkCount) — TTS-biased VAD RNN cleared',
                );
              }
            } else if (_idleSilenceFrameCount >= _vadIdleResetInterval) {
              _idleSilenceFrameCount = 0;
              _vadNeedsReset = true;
            }

            _deferStandbyEvaluateVoiceIdleSilence();
          }
        }
      } else if (p == VoiceActivityPhase.conversing) {
        // Was `return` — only burned one deaf frame per _runVadAndTurnTracking
        // call because `return` exits the method, not just the current iteration.
        // Changed to `continue` so all chunks in the buffer are processed.
        // Diagnostics: this frame ended the deaf window early (turn provenance).
        var deafEndedEarly = false;
        if (_postResponseDeafFrames > 0) {
          final mode = _sessionMode;
          // Hybrid + fullOnDevice: talking through the echo guard ends deaf
          // early and keeps recent mic so STT seed is not truncated.
          // Phone speaker route MUST NOT exit deaf early because speakerphone
          // acoustic bleed easily triggers VAD and causes Noa to pick up its own audio.
          final isPhoneSpeaker = _isPhoneSpeakerOutputRoute();
          final earlyDeafExit =
              !isPhoneSpeaker &&
              (mode == VoiceSessionMode.hybridListening ||
                  mode == VoiceSessionMode.fullOnDevice);
          if (earlyDeafExit && isSpeech) {
            _postResponseDeafSpeechFrames++;
            if (_postResponseDeafSpeechFrames >=
                PipelineConfig.vadOnsetFrames) {
              _postResponseDeafFrames = 0;
              _postResponseDeafSpeechFrames = 0;
              // Onset already proven during deaf — skip a second onset wait.
              _postResponseSpeechFrames = PipelineConfig.vadOnsetFrames;
              deafEndedEarly = true;
              _log.info(
                '[VAS] Post-response: deaf ended early — sustained speech',
              );
              // Fall through into normal conversing handling this frame.
            } else {
              _postResponseDeafFrames--;
              if (_postResponseDeafFrames == 0) {
                // Timer expired mid-onset — keep speech-seeded recent audio.
                _postResponseSpeechFrames = 0;
                _log.info(
                  '[VAS] Post-response: deaf ended — kept recent mic (speech)',
                );
              }
              continue;
            }
          } else {
            if (earlyDeafExit) {
              _postResponseDeafSpeechFrames = 0;
            }
            _postResponseDeafFrames--;
            if (_postResponseDeafFrames == 0) {
              // Audio collected during deaf is still mostly TTS bleed — drop it
              // so the first post-deaf STT seed is clean.
              _recentAudio.clear();
              _postResponseSpeechFrames = 0;
              _postResponseDeafSpeechFrames = 0;
              _log.info(
                '[VAS] Post-response: deaf ended — cleared recent mic (TTS tail)',
              );
            }
            continue;
          }
        }

        final coordPhase = ref.read(conversationCoordinatorProvider);

        // ── Form-fill mode ───────────────────────────────────────────────────
        if (_formCompleter != null) {
          if (!_formSpeechStarted) {
            final isOnsetSpeech = prob >= PipelineConfig.formFillOnsetThreshold;
            if (isOnsetSpeech) {
              _speechFrameCount++;
              if (_speechFrameCount >= _formFillOnsetFrames) {
                _formSpeechStarted = true;
                _speechFrameCount = 0;
                _silenceFrameCount = 0;
                ref.read(formReplySpeechProvider.notifier).set(true);
                _log.info('[VAS] Form-fill: speech onset confirmed');
              }
            } else {
              _speechFrameCount = 0;
            }
          } else {
            final isSilence = prob < PipelineConfig.vadNegThreshold;
            if (!isSilence) {
              _silenceFrameCount = 0;
              _formVoicedMs += _vadFrameMs;
              // Restart the inactivity deadline — user is still speaking.
              _formInactivityTimer?.cancel();
              _formInactivityTimer = Timer(_formInactivityTimeout, () {
                _formInactivityTimer = null;
                unawaited(
                  _finishFormCapture(
                    reason: 'inactivity timeout — no silence detected',
                  ),
                );
              });
            } else {
              _silenceFrameCount++;
            }
            final smartTurn = _formSmartTurn;
            if (smartTurn != null) {
              // Story Mode: Noa's end-of-turn ladder decides at the pause
              // (commit → _finishFormCapture); the plain 45-frame rule is
              // the Genesis / encounter form path.
              smartTurn.onFrame(
                voiced: !isSilence,
                voicedMs: _formVoicedMs,
                bufferMs: _smartTurnBufferMs(),
                holdOpen: false,
              );
            } else if (isSilence &&
                _silenceFrameCount >= _formFillSilenceFrames) {
              await _finishFormCapture(reason: 'silence detected');
            }
          }
          continue; // Skip coordinator logic in form-fill mode.
        }

        if (ref
            .read(conversationCoordinatorProvider.notifier)
            .ignoresSpeechForGoodbye) {
          _dropBargeForGoodbye();
          continue;
        }

        // ── Normal coordinator-driven VAD ──────────────────────────────────────
        // Quiet SID gather after optimistic Halo stop — do not arm STT yet.
        if (_stopThenVerifyActive) {
          // Phone duck-confirm needs these frames; this skip used to eat
          // them all (device log 05:04: every wait ended voiced=0ms).
          if (_bargeDuckConfirmPending) {
            _updateBargeDuckConfirm(
              _bargeDuckFrameProb(chunk, rawVadProb: rawVadProb, prob: prob),
            );
          }
          continue;
        }

        if (isSpeech) {
          _postCommitCarry.markVoiced();
        }

        if (coordPhase == ConversationPhase.awaitingAgent) {
          // The turn is sent, so the reply is owed: nothing cancels it here.
          // Words said while the agent thinks are kept by the post-commit
          // carry above and are prepended to the barge clip when the user
          // talks over the answer ([_prependFrozenPostCommitCarry]).
          continue;
        }

        if (coordPhase == ConversationPhase.awaitingUserSpeech ||
            coordPhase == ConversationPhase.postResponse) {
          if (isSpeech) {
            if (_postResponseDeafFrames > 0) {
              continue;
            }
            if (_inferSuspendedForTts || ref.read(agentSpeakingProvider)) {
              continue;
            }
            // Real-time barge-in: only the WW path may interrupt agent audio.
            // Coordinator can be postResponse while Halo PCM is still draining.
            final interruptionOn = ref
                .read(micMutingServiceProvider.notifier)
                .realtimeInterruptionEnabled;
            if (interruptionOn && ref.read(agentSpeakingProvider)) {
              continue;
            }

            // End-of-TTS tail catch: require sustained onset in postResponse
            // (awaitingUserSpeech after WW stays single-frame — STT already armed).
            if (coordPhase == ConversationPhase.postResponse) {
              _postResponseSpeechFrames++;
              _postResponseEarlyArmSilenceFrames = 0;
              if (_postResponseSpeechFrames < PipelineConfig.vadOnsetFrames) {
                // Arm STT early so short bursts are not lost before onset confirms.
                final sttEarly = ref.read(sttAudioServiceProvider);
                final cloudSpeechEarly = ref
                    .read(voiceSessionModeProvider)
                    .usesCloudAgentSpeech;
                if (!sttEarly &&
                    cloudSpeechEarly &&
                    _postResponseSpeechFrames == 1) {
                  final stt = ref.read(sttAudioServiceProvider.notifier);
                  stt.startHybridUtteranceCapture();
                  stt.addSamples(_recentAudio.toList());
                  // Live uplink stays muted for the whole postResponse
                  // phase — seed Soniox now so first words are not lost.
                  _injectHybridFollowUpCatchup(reason: 'post_response_early');
                }
                if (!sttEarly &&
                    !cloudSpeechEarly &&
                    _postResponseSpeechFrames == 1) {
                  final stt = ref.read(sttAudioServiceProvider.notifier);
                  final prefill = _prefillWithPostCommitCarry();
                  // Atomic clear+prefill to avoid race where realtime
                  // addSamples() lands between clear and prefill.
                  stt.startAccumulationWithPrefill(prefill);
                  _postResponseEarlyArmed = true;
                }
                continue;
              }
            }

            // User is speaking — notify coordinator (STT already running from WW).
            _vadBuffer.clear();
            _postResponseSpeechFrames = 0;
            _postResponseEarlyArmed = false;
            _log.info(
              '[VAS] conversing: user speaking → notifying coordinator',
            );
            _logUserTurnOpened(
              deafEndedEarly
                  ? 'deafEarlyExit'
                  : (coordPhase == ConversationPhase.postResponse
                        ? 'postResponseOnset'
                        : 'awaitingSingleFrame'),
              prob: prob,
              rms: audioRmsEnergyAc(chunk),
            );

            final sttActive = ref.read(sttAudioServiceProvider);
            final cloudSpeech = ref
                .read(voiceSessionModeProvider)
                .usesCloudAgentSpeech;
            if (!sttActive && cloudSpeech) {
              final stt = ref.read(sttAudioServiceProvider.notifier);
              stt.startHybridUtteranceCapture();
              stt.addSamples(_recentAudio.toList());
              _openHybridManualTurnIfNeeded();
            }
            if (!sttActive && !cloudSpeech) {
              // Full on-device only — hybrid STT is cloud.
              final stt = ref.read(sttAudioServiceProvider.notifier);
              final prefill = _prefillWithPostCommitCarry();
              // Atomic clear+prefill to avoid race where realtime
              // addSamples() lands between clear and prefill.
              stt.startAccumulationWithPrefill(prefill);
            }
            ref
                .read(conversationCoordinatorProvider.notifier)
                .notifyUserSpeechDetected();
            _silenceFrameCount = 0;
            // After the notify: the userSpeaking listener resets EOT state.
            // A short reply can spend its loudest frames confirming the onset.
            _turnPeakVoicedRms = audioRmsEnergyAc(chunk);
            _injectHybridFollowUpCatchup(reason: 'user_speech_onset');
          } else if (coordPhase == ConversationPhase.postResponse) {
            _postResponseSpeechFrames = 0;
            _maybeDropUnconfirmedEarlyArm(prob);
          }
        } else if (coordPhase == ConversationPhase.agentSpeaking) {
          // Barge-in during TTS.
          if (_isGlasslessVasSession) {
            _noteBargeMicWindow(
              rawVadProb: rawVadProb,
              gatedProb: prob,
              rms: audioRmsEnergyAc(chunk),
            );
          }
          // Promote deferred mic to barge restart once agent is speaking.
          if (_glasslessMicRestartDeferred) {
            final interruptionOn = ref
                .read(micMutingServiceProvider.notifier)
                .realtimeInterruptionEnabled;
            final cloudSpeech = ref
                .read(voiceSessionModeProvider)
                .usesCloudAgentSpeech;
            if (interruptionOn && cloudSpeech) {
              _glasslessMicRestartDeferred = false;
              _log.info(
                '[VAS][GLASSLESS] Promoting deferred mic → barge restart '
                '(agent speaking + interruption on)',
              );
              unawaited(
                _scheduleGlasslessMicRestartForBarge(
                  reason: 'agent_speaking_promote',
                ),
              );
            } else {
              _log.fine(
                '[VAS] barge waiting — glassless mic still deferred after focus loss',
              );
            }
          }
          final blockedUntil = _interruptBlockedUntil;
          if (blockedUntil != null && DateTime.now().isBefore(blockedUntil)) {
            _noteBargeReject('tts_guard');
            continue;
          }

          if (PipelineConfig.phoneEarlyDuckEnabled &&
              _isGlasslessVasSession &&
              PhoneMicService.nativeVoiceEngineLive) {
            _updateEarlyDuck(rms: audioRmsEnergyAc(chunk), prob: prob);
          }

          // Phone TTS soft-duck continuation.
          final duck = _duckCtrl;
          if (duck != null && duck.isActive) {
            final duckRms = audioRmsEnergyAc(chunk);
            if (duckRms >= SpeakerIdConstants.bargeAcceptMinRms) {
              duck.onVadProbability(rawVadProb);
            } else {
              duck.onVadProbability(0.0);
            }
            continue;
          }

          // Parallel verify keeps TTS playing, so duck-confirm frames land
          // here — the gated prob zeroed them (device 15:16: SID ok 3×, then
          // duck_no_continuation at voiced=64–192ms, BARGE_MIC rmsGated=5).
          if (_stopThenVerifyActive && _bargeDuckConfirmPending) {
            _updateBargeDuckConfirm(
              _bargeDuckFrameProb(chunk, rawVadProb: rawVadProb, prob: prob),
            );
            continue;
          }

          // Native engine: echo is ~0, so the interruption RMS gate only drops
          // the user's own frames (device 15:48: rawVoiced=12 rmsGated=4, then
          // confirm_wipe with 4 speech frames). SID still gates the stop.
          final confirmProb =
              _isGlasslessVasSession && PhoneMicService.nativeVoiceEngineLive
              ? rawVadProb
              : prob;
          await _updateBargeInDirectConfirm(confirmProb);
        } else if (coordPhase == ConversationPhase.userSpeaking) {
          // Use vadNegThreshold (not vadThreshold) for end-of-speech so
          // borderline frames (0.2–0.49) are not counted as silence.
          final isSilence = prob < PipelineConfig.vadNegThreshold;
          if (prob >= PipelineConfig.smartTurnWallClockSpeechProb) {
            _turnPeakVoicedRms = math.max(
              _turnPeakVoicedRms,
              audioRmsEnergyAc(chunk),
            );
          }
          // One endpointing path (AppleSDK style): the Smart Turn policy owns
          // the turn. With the model not ready its probes fail, so the
          // policy's silence floor seals instead — and hybrid never opts into
          // manual turns then, leaving endpointing to the server.
          _feedSmartTurnPolicy(voiced: !isSilence, speechProb: prob);
          continue;
        }
      }
    }
  }

  /// Prefer STT utterance buffer (Halo or phone); fall back to recent mic ring.
  @override
  List<double> _pcmForSmartTurnEot(SttAudioService stt) {
    final fromStt = stt.accumulationSamplesSnapshot();
    if (fromStt.isNotEmpty) {
      return fromStt;
    }
    return _recentAudio.toList();
  }

  /// Smart Turn probe window: only the trailing
  /// [PipelineConfig.smartTurnWindowSamples] the model reads.
  @override
  List<double> _smartTurnWindowPcm() {
    final stt = ref.read(sttAudioServiceProvider.notifier);
    if (stt.accumulationSampleCount > 0) {
      return stt.accumulationTailSnapshot(
        PipelineConfig.smartTurnWindowSamples,
      );
    }
    final skip = math.max(
      0,
      _recentAudio.length - PipelineConfig.smartTurnWindowSamples,
    );
    return _recentAudio.skip(skip).toList();
  }

  /// Capture length in ms, read every VAD frame — never copy the capture for
  /// it (a 30 s clip is ~480k samples per 32 ms frame of garbage and VAD lag).
  @override
  int _smartTurnBufferMs() {
    final count = ref
        .read(sttAudioServiceProvider.notifier)
        .accumulationSampleCount;
    final samples = count > 0 ? count : _recentAudio.length;
    return (samples * 1000 / SpeakerIdConstants.sampleRate).round();
  }

  @override
  bool _isSmartTurnWakeHoldOpen() {
    final until = _smartTurnHoldOpenUntil;
    if (until == null) {
      return false;
    }
    final now = DateTime.now();
    final startedAt = _smartTurnHoldOpenStartedAt;
    if (startedAt == null) {
      return now.isBefore(until);
    }
    // Both modes: a wake-phrase-only transcript is caught by the commit veto.
    return SmartTurnLocalEndpointing.wakeHoldOpen(
      listenedMs: now.difference(startedAt).inMilliseconds,
      voicedMs: _wakeHoldVoicedMs,
      ceilingMs: until.difference(startedAt).inMilliseconds,
      releaseSpeechMs: PipelineConfig.smartTurnWakeHoldReleaseSpeechMs,
    );
  }

  @override
  bool _shouldKeepHybridManualWhileSmartTurnReloads() {
    final bool midTurn;
    if (state.phase == VoiceActivityPhase.conversing) {
      midTurn = true;
    } else {
      final coord = ref.read(conversationCoordinatorProvider);
      midTurn =
          coord == ConversationPhase.userSpeaking ||
          coord == ConversationPhase.awaitingAgent ||
          coord == ConversationPhase.awaitingUserSpeech;
    }
    return HybridManualTurnAuthority.keepManualWhileSmartTurnReloads(
      mode: ref.read(voiceSessionModeProvider),
      manualConfigured: _hybridManualTurnsConfigured,
      midTurn: midTurn,
    );
  }

  /// Mirror a successful LiveKit `configure_turns(manual)` onto the VAS flag.
  void markHybridManualTurnsConfigured({required String reason}) {
    if (ref.read(voiceSessionModeProvider) !=
        VoiceSessionMode.hybridListening) {
      return;
    }
    if (_hybridManualTurnsConfigured) {
      return;
    }
    _hybridManualTurnsConfigured = true;
    _log.info('[VAS] hybrid manual turns marked configured ($reason)');
  }

  bool _hasUtteranceForPauseResumeSplit() {
    if (ref.read(voiceSessionModeProvider) ==
        VoiceSessionMode.hybridListening) {
      return ref
          .read(liveKitControllerProvider.notifier)
          .hybridCloudUserTranscript
          .isNotEmpty;
    }
    return SmartTurnLocalEndpointing.clipHasUtteranceForSplit(
      enoughSamples:
          ref.read(sttAudioServiceProvider.notifier).accumulationSampleCount >=
          PipelineConfig.minSpeechDurationSamples,
      sawVoiceSinceReset: _sawAnyVoiceSinceEotReset,
      bargeSeeded: _turnSeededByBarge,
    );
  }

  @override
  bool _isInBargeListenGrace() {
    final until = _bargeListenGraceUntil;
    if (until == null) {
      return false;
    }
    return DateTime.now().isBefore(until);
  }

  /// One strong-speech frame after a barge. Ends the grace early once the
  /// interrupt has clearly started, so its end is judged by the normal
  /// floors instead of a fixed 5 s (Halo barge turns committed 1.9–4.9 s
  /// after the last word). A barge with no speech behind it keeps the grace.
  @override
  void _maybeReleaseBargeGrace() {
    if (_bargeListenGraceUntil == null) {
      return;
    }
    _bargeGraceVoicedMs += PipelineConfig.vadFrameMs;
    _bargeGraceSilenceMs = 0;
    if (!SmartTurnLocalEndpointing.shouldReleaseBargeGrace(
      graceOpen: true,
      voicedMsSinceBarge: _bargeGraceVoicedMs,
      releaseMs: PipelineConfig.bargeListenGraceReleaseVoicedMs,
    )) {
      return;
    }
    _bargeListenGraceUntil = null;
    _log.info(
      '[VAS] Barge grace released — ${_bargeGraceVoicedMs}ms of speech '
      'after barge',
    );
  }

  /// One silence frame after a barge. A one-word interrupt ("Okay", "Stop")
  /// sits entirely in the SID-verified seed, so no strong frame follows the
  /// barge and [_maybeReleaseBargeGrace] never fires; the turn then waited
  /// out the full 5 s grace (4.7 s "Okay" ladders in the field). Once the
  /// capture holds an utterance and the user has been quiet for the release
  /// window, hand the endpoint back to the normal floors.
  @override
  void _maybeReleaseBargeGraceOnSilence() {
    if (_bargeListenGraceUntil == null) {
      return;
    }
    _bargeGraceSilenceMs += PipelineConfig.vadFrameMs;
    if (!SmartTurnLocalEndpointing.shouldReleaseBargeGraceOnSilence(
      graceOpen: true,
      hasUtterance: _hasUtteranceForPauseResumeSplit(),
      silenceMsSinceSpeech: _bargeGraceSilenceMs,
      releaseSilenceMs: PipelineConfig.bargeListenGraceReleaseSilenceMs,
    )) {
      return;
    }
    _bargeListenGraceUntil = null;
    _bargeGraceEndedShort =
        _bargeGraceVoicedMs < PipelineConfig.selfBargeMaxVoicedMs;
    _log.info(
      '[VAS] Barge grace released — ${_bargeGraceSilenceMs}ms silence after '
      'barge (speech ${_bargeGraceVoicedMs}ms)',
    );
  }

  @override
  void _maybeRefreshUserSpeakingFallback() {
    _userSpeakingFallbackRefreshFrames++;
    // ~1 s @ 32 ms VAD frames — avoid cancel/reschedule every frame.
    if (_userSpeakingFallbackRefreshFrames < 32) {
      return;
    }
    _userSpeakingFallbackRefreshFrames = 0;
    try {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .refreshUserSpeakingFallback();
    } catch (_) {}
  }

  @override
  void _maybeSplitTurnOnPauseResume() {
    // Streaming Whisper already transcribes each closed segment once; a split
    // would only finish and reopen the stream mid-turn (the SDK examples have
    // none). Only a clip whose stream failed splits, to bound the whole-clip
    // Whisper pass.
    if (ref.read(sttAudioServiceProvider.notifier).isWhisperStreaming) {
      return;
    }
    if (_isAgentSpeechBlockingSmartTurnCommit()) {
      return;
    }
    if (_isInBargeListenGrace()) {
      return;
    }
    if (_smartTurnCommitInFlight || _smartTurnPolicy?.committed == true) {
      return;
    }
    final pauseStarted = _smartTurnPauseStartedAt;
    if (pauseStarted == null) {
      return;
    }
    // Measure from the last strong frame, not the last sub-0.2 crossing —
    // otherwise breath / room noise / TTS tail at 0.25 restarts the pause
    // while the user's real last word sits seconds back (a 3.6 s tail on a
    // 0.3 s "Okay" in the field).
    final anchor = PauseResumeTurnSplit.pauseAnchor(
      pauseStartedAt: pauseStarted,
      lastStrongSpeechAt: _lastStrongSpeechAt,
      voicedMs: _smartTurnVoicedMs,
    );
    final pauseMs = DateTime.now().difference(anchor).inMilliseconds;
    final softTailMs = pauseStarted.difference(anchor).inMilliseconds;
    final hybrid =
        ref.read(voiceSessionModeProvider) == VoiceSessionMode.hybridListening;
    final splitMs = hybrid
        ? PipelineConfig.pauseResumeSplitMsHybrid
        : PipelineConfig.pauseResumeSplitMs;
    final pcmLen = ref
        .read(sttAudioServiceProvider.notifier)
        .accumulationSampleCount;
    final windowSaturated =
        hybrid && pcmLen >= PipelineConfig.smartTurnWindowSamples;
    final alreadyHoldingClipA =
        !hybrid &&
        ref.read(sttAudioServiceProvider.notifier).hasOpenTurnHeldText;
    if (!PauseResumeTurnSplit.shouldSplitOnResume(
      pauseMs: pauseMs,
      splitPauseMs: splitMs,
      wakeHoldOpen: _isSmartTurnWakeHoldOpen(),
      hasUtterance: _hasUtteranceForPauseResumeSplit(),
      windowSaturated: windowSaturated,
      windowFullSplitMs: PipelineConfig.pauseResumeSplitMsHybridWindowFull,
      clientOwnsHybridManualEot: hybrid && _clientOwnsHybridManualEot(),
      alreadyHoldingClipA: alreadyHoldingClipA,
    )) {
      return;
    }
    _log.info(
      '[VAS] Pause-resume split (${pauseMs}ms, softTail=${softTailMs}ms, '
      'windowFull=$windowSaturated) — sealing clip A',
    );
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .recordPauseResumeSplit(pauseMs: pauseMs, softTailMs: softTailMs);
    _smartTurnCommitInFlight = true;
    unawaited(_runPauseResumeSplit());
  }

  /// Replay up to 1s of local capture into Soniox after post-response / onset
  /// so first words are not lost while uplink was deaf.
  void _injectHybridFollowUpCatchup({required String reason}) {
    if (ref.read(voiceSessionModeProvider) !=
        VoiceSessionMode.hybridListening) {
      return;
    }
    final coord = ref.read(conversationCoordinatorProvider);
    if (coord == ConversationPhase.awaitingAgent ||
        coord == ConversationPhase.agentSpeaking) {
      return;
    }
    try {
      // Only the catch-up tail is used — do not copy the whole clip.
      var snap = ref
          .read(sttAudioServiceProvider.notifier)
          .accumulationTailSnapshot(
            PipelineConfig.hybridUplinkCatchupMaxSamples,
          );
      if (snap.isEmpty) {
        snap = _recentAudio.toList();
      }
      final slice = HybridUplinkCatchup.tail(
        snap,
        PipelineConfig.hybridUplinkCatchupMaxSamples,
      );
      if (slice.isEmpty) {
        return;
      }
      ref
          .read(liveKitControllerProvider.notifier)
          .injectHybridBargeInUplink(slice);
      _log.info(
        '[VAS] Hybrid follow-up catch-up ($reason, ${slice.length} samples)',
      );
    } catch (e) {
      _log.warning('[VAS] Hybrid follow-up catch-up ($reason): $e');
    }
  }

  Future<void> _runPauseResumeSplit() async {
    // Read before the finish resets them: they say whether clip A could have
    // held words at all.
    final strongMsBefore = _smartTurnVoicedMs;
    try {
      await _finishUserTurnAfterEot(
        reason: 'pause-resume-split',
        continueListening: true,
      );
      // Clip A came back empty and the VAD never heard strong speech: a
      // grunt barge or room tone. Nothing is held, so waiting for clip B
      // only runs Whisper on more silence and holds the phase open until
      // the coordinator's 10 s guards expire.
      final stt = ref.read(sttAudioServiceProvider.notifier);
      if (strongMsBefore == 0 &&
          !stt.hasOpenTurnHeldText &&
          !stt.isFinishing &&
          ref.read(sttAudioServiceProvider) &&
          ref.read(conversationCoordinatorProvider) ==
              ConversationPhase.userSpeaking) {
        _abandonEmptyUserTurn(reason: 'empty-split');
      }
    } finally {
      _smartTurnCommitInFlight = false;
    }
  }

  /// Ends a user turn whose capture holds nothing to transcribe. Running
  /// Whisper on it only invents words, and leaving the phase open waits out
  /// the coordinator's 10 s guards twice before the session closes.
  /// Whisper text only proves a turn when something else says a person spoke:
  /// held text (already passed an EOT), a SID-verified barge, a wake-opened
  /// capture, or the VAD's own voiced frames. Text alone is what Whisper
  /// invents on room tone after a noise burst armed the capture.
  @override
  bool _liveTextIsTrustedSpeech(SttAudioService stt) {
    if (stt.hasOpenTurnHeldText) {
      return true;
    }
    if (!stt.hasLiveStreamText) {
      return false;
    }
    if (_turnSeededByBarge || stt.hasWakeTurnLiveText) {
      return true;
    }
    return SmartTurnLocalEndpointing.hasSpeechEvidenceForWhisper(
      bargeSeeded: false,
      strongVoicedMs: _smartTurnVoicedMs,
      softVoicedFrames: _softVoicedFramesSinceEotReset,
      minStrongMs: PipelineConfig.sttMinStrongVoicedMsForTurn,
      minSoftFrames: PipelineConfig.sttMinSoftVoicedFramesForTurn,
    );
  }

  /// The post-response early arm opens Whisper on one VAD frame so a short
  /// reply is not clipped. When the onset never confirms, that frame was a
  /// noise burst and the capture would sit on room tone until the 15 s
  /// timeout. Drop it once the silence is unbroken; the next speech frame
  /// re-arms with the recent-mic prefill, so nothing the user says is lost.
  void _maybeDropUnconfirmedEarlyArm(double prob) {
    if (!_postResponseEarlyArmed) {
      return;
    }
    if (prob >= PipelineConfig.vadNegThreshold) {
      _postResponseEarlyArmSilenceFrames = 0;
      return;
    }
    _postResponseEarlyArmSilenceFrames++;
    if (_postResponseEarlyArmSilenceFrames * _vadFrameMs <
        PipelineConfig.postResponseEarlyArmDropMs) {
      return;
    }
    _postResponseEarlyArmed = false;
    _postResponseEarlyArmSilenceFrames = 0;
    if (!ref.read(sttAudioServiceProvider)) {
      return;
    }
    final stt = ref.read(sttAudioServiceProvider.notifier);
    if (stt.isFinishing || _liveTextIsTrustedSpeech(stt)) {
      return;
    }
    _log.info(
      '[VAS] Post-response: early-armed capture never confirmed an onset '
      '(${PipelineConfig.postResponseEarlyArmDropMs}ms silence) — dropping',
    );
    stt.cancel();
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .abandonUndispatchedTurn(reason: 'early_arm_unconfirmed');
  }

  @override
  void _abandonEmptyUserTurn({required String reason}) {
    _log.info('[VAS] Empty user turn ($reason) — skipping Whisper, re-arming');
    _resetSmartTurnEotState();
    _policyLastVoicedAt = null;
    _policySilenceStartedAt = null;
    try {
      ref.read(sttAudioServiceProvider.notifier).cancel();
    } catch (_) {}
    final phase = ref.read(conversationCoordinatorProvider);
    if (phase == ConversationPhase.userSpeaking ||
        phase == ConversationPhase.postResponse ||
        phase == ConversationPhase.awaitingUserSpeech) {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .rearmForNextUtterance();
    }
  }
}
