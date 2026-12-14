part of 'package:noa/services/voice_activity_service.dart';

/// Form-fill STT (S14): single-utterance mic capture for encounter / genesis forms.
mixin VasFormFillMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  void _notifyStandbyListeningStopped();
  SmartTurnConfig _smartTurnConfigForSession();
  void _onMicPcmChunk(Uint8List bytes);
  void _resetTurnState({bool clearHybridProtocol = true});

  /// Phone mic feeding one form-fill reply while no voice session runs
  /// ([listenForFormInputOnPhoneMic]). Ends with the reply.
  StreamSubscription<Uint8List>? _formPhoneMicSub;

  // ──────────────────────────────────────────────────────────────
  // Form-fill STT helpers
  // ──────────────────────────────────────────────────────────────

  /// Activates the mic for a single form-fill utterance.
  ///
  /// Skips the genesis/encounter guard, does not toggle LiveKit, does not use
  /// ConversationCoordinator timers. Completes [completer] with the Whisper
  /// result or null on timeout/error.
  ///
  /// VAS must be in [listening] or [conversing] for the audio pipeline to be
  /// active; otherwise completes immediately with null.
  ///
  /// [openEnded] drops the onset deadline (the mic waits for the user);
  /// [smartTurn] ends the utterance with the same [SmartTurnPolicy] as a Noa
  /// turn — VAD gates, the model decides at the pause, the silence floor
  /// caps it. Without the model it falls back to the floor, like Noa.
  void listenForFormInput(
    Completer<String?> completer, {
    bool openEnded = false,
    bool smartTurn = false,
  }) {
    if (!state.isActive) {
      _log.warning('[VAS] listenForFormInput: VAS not active (${state.phase})');
      if (!completer.isCompleted) completer.complete(null);
      return;
    }

    // Cancel any previous form-fill. Note: _cancelFormListen nulls
    // _formCompleter before we assign the new one — no risk of cancelling
    // the freshly provided completer.
    _cancelFormListen();

    // Force-clear the inference suspension gate. Form-fill is an explicit
    // request for user input — any prior suspension (e.g. from overlay startup
    // or TTS teardown overlapping with the challenge prompt) must not silently
    // drop audio chunks via _scheduleVadAndWakeWordInference(). Without this, a race between
    // the encounter TTS and the accept/move form-listen causes a 10-second deaf
    // window followed by a null completion.
    if (_inferSuspended) {
      _inferSuspended = false;
      _inferSuspendedForTts = false;
      _vadNeedsReset = true; // Silero RNN bias from TTS must be cleared.
      _log.info('[VAS] Form-fill: cleared stale inferSuspended gate');
    }

    _log.info(
      '[VAS] Form-fill mic activated'
      '${openEnded ? ' (open-ended)' : ''}${smartTurn ? ' (smart-turn)' : ''}',
    );
    _formCompleter = completer;
    _formSpeechStarted = false;
    ref.read(formReplySpeechProvider.notifier).set(false);
    _formOpenEnded = openEnded;
    _formVoicedMs = 0;
    _formSmartTurn = smartTurn ? _buildFormSmartTurn() : null;
    _inWakeWordPhase = false;
    _vadBuffer.clear();
    _wwBuffer.clear();
    _speechFrameCount = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
    _setSpeechOnsetConfirmed(false);

    // Passive only — speculative Whisper blocks VAD on the shared NPU.
    ref.read(sttAudioServiceProvider.notifier).startAccumulationPassive();
    _recentAudio.clear();

    state = state.copyWith(phase: VoiceActivityPhase.conversing);
    _notifyStandbyListeningStopped();

    // Phase 1 — onset deadline: if the user never starts speaking within
    // form-fill onset timeout of mic activation, bail out. Open-ended has no
    // deadline: the owner cancels (overlay closed, player typed instead).
    _formOnsetStartedAt = DateTime.now();
    _formOnsetRemaining = null;
    if (openEnded) {
      return;
    }
    _formOnsetTimeoutTimer = Timer(_formOnsetTimeout, () {
      if (_formSpeechStarted) {
        return; // Onset already fired — inactivity timer now owns the deadline.
      }
      _log.info('[VAS] Form-fill: onset timeout — user did not speak');
      final fc = _formCompleter;
      _formCompleter = null;
      _formSpeechStarted = false;
      _formInactivityTimer?.cancel();
      _formInactivityTimer = null;
      ref.read(sttAudioServiceProvider.notifier).cancel();
      _returnToListeningAfterForm();
      if (fc != null && !fc.isCompleted) {
        fc.complete(null);
      }
    });
  }

  /// [listenForFormInput] fed by [phoneMic] when no voice session is running
  /// (no Halo, Phone mode off): VAS goes ready → conversing for this one
  /// reply and back to ready when it ends — no wake word, no LiveKit, no
  /// glassless watchdog. The caller owns the recorder and stops it once
  /// [completer] completes.
  ///
  /// Returns false (and completes [completer] with null) when VAS is not
  /// idle-ready or another mic feed is attached.
  Future<bool> listenForFormInputOnPhoneMic(
    Completer<String?> completer,
    Stream<Uint8List> phoneMic, {
    bool openEnded = false,
    bool smartTurn = false,
  }) async {
    if (state.phase != VoiceActivityPhase.ready ||
        _rxAudio != null ||
        _audioSub != null ||
        _formPhoneMicSub != null) {
      _log.warning(
        '[VAS] Form-fill phone mic refused (${state.phase.name}, '
        'feed attached=${_rxAudio != null || _audioSub != null})',
      );
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return false;
    }
    // Phone mic: OS echo cancel, phone RMS gates (a past Halo session may
    // have left the Halo-mic flag on).
    await ref.read(aecBridgeServiceProvider.notifier).setHaloMicSession(false);
    if (state.phase != VoiceActivityPhase.ready) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return false;
    }
    _resetTurnState(clearHybridProtocol: false);
    _wwSamplesToDiscard = 0;
    // listenForFormInput needs an active VAS; it moves on to conversing.
    state = state.copyWith(phase: VoiceActivityPhase.listening);
    listenForFormInput(completer, openEnded: openEnded, smartTurn: smartTurn);
    if (completer.isCompleted) {
      _endFormPhoneMic();
      return false;
    }
    _formPhoneMicSub = phoneMic.listen(
      _onMicPcmChunk,
      onError: (Object e) => _log.warning('[VAS] Form-fill phone mic: $e'),
    );
    _log.info('[VAS] Form-fill on phone mic (no voice session)');
    return true;
  }

  /// Detach the form-fill phone mic and return VAS to idle-ready.
  void _endFormPhoneMic() {
    final sub = _formPhoneMicSub;
    _formPhoneMicSub = null;
    unawaited(sub?.cancel());
    if (state.isActive) {
      state = state.copyWith(phase: VoiceActivityPhase.ready);
    }
    _log.info('[VAS] Form-fill phone mic detached — VAS ready');
  }

  /// Cancels an in-flight form-fill STT session (e.g. preemption or overlay exit).
  ///
  /// Safe when idle. Used by [VoiceInteractionCoordinator].
  void cancelFormInputListen() {
    _cancelFormListen();
  }

  /// Noa's end-of-turn policy on the form-fill capture. Probes the same
  /// smart-turn model on the same trailing window as a Noa turn; no lexical
  /// check (form-fill accumulates passively, there is no live text).
  SmartTurnPolicy _buildFormSmartTurn() {
    final policy = SmartTurnPolicy(
      probe: (window) async {
        final ready =
            ref.read(modelRegistryProvider)[ModelId.smartTurn]?.isReady ??
            false;
        final verdict = await SmartTurnDetector.evaluateEndOfTurn(
          window,
          modelReady: ready,
        );
        final probability = verdict.probability;
        if (verdict.vadFallback || probability == null) {
          // Infer errors never commit: the silence floor ends the turn.
          throw StateError('smart-turn unavailable');
        }
        return probability;
      },
      windowProvider: _smartTurnWindowPcm,
      config: _smartTurnConfigForSession,
    );
    policy.onCommit = () {
      unawaited(
        _finishFormCapture(reason: 'smart-turn ${policy.lastCommitReason}'),
      );
    };
    return policy;
  }

  /// The utterance is over: hand the captured audio to Whisper and return
  /// VAS to listening. One place for every end rule (silence frames,
  /// inactivity guard, smart-turn commit); a no-op once the session is gone.
  Future<void> _finishFormCapture({required String reason}) async {
    final fc = _formCompleter;
    if (fc == null) {
      return;
    }
    _log.info('[VAS] Form-fill: end of utterance ($reason) → transcribing');
    _vadBuffer.clear();
    _silenceFrameCount = 0;
    _speechFrameCount = 0;
    _formCompleter = null;
    _formSpeechStarted = false;
    _formSmartTurn = null;
    _formOpenEnded = false;
    _formVoicedMs = 0;
    _formOnsetTimeoutTimer?.cancel();
    _formOnsetTimeoutTimer = null;
    _formInactivityTimer?.cancel();
    _formInactivityTimer = null;
    _returnToListeningAfterForm();
    await ref.read(sttAudioServiceProvider.notifier).transcribeForForm(fc);
  }

  void _cancelFormListen() {
    // Overlay teardown calls this always; only a real form session may reset
    // phase (else conversing → listening mid-TTS and follow-ups need Hey Noa).
    final hadFormSession =
        _formCompleter != null ||
        _formOnsetTimeoutTimer != null ||
        _formInactivityTimer != null ||
        _formSpeechStarted;
    _formOnsetTimeoutTimer?.cancel();
    _formOnsetTimeoutTimer = null;
    _formInactivityTimer?.cancel();
    _formInactivityTimer = null;
    _formOnsetStartedAt = null;
    _formOnsetRemaining = null;
    _formOpenEnded = false;
    _formSmartTurn = null;
    _formVoicedMs = 0;
    final fc = _formCompleter;
    _formCompleter = null;
    _formSpeechStarted = false;
    if (fc != null && !fc.isCompleted) {
      ref.read(sttAudioServiceProvider.notifier).cancel();
      fc.complete(null);
    }
    if (!hadFormSession) {
      _log.fine(
        '[VAS] cancelFormInputListen — no form session, phase untouched '
        '(${state.phase.name})',
      );
      return;
    }
    _returnToListeningAfterForm();
  }

  /// Return VAS to listening phase after form-fill without touching LiveKit.
  /// A phone-mic reply with no voice session goes back to ready instead.
  void _returnToListeningAfterForm() {
    if (_formPhoneMicSub != null) {
      _recentAudio.clear();
      _speechFrameCount = 0;
      _silenceFrameCount = 0;
      _setSpeechOnsetConfirmed(false);
      _endFormPhoneMic();
      return;
    }
    _inWakeWordPhase = true;
    _vadNeedsReset = true;
    _recentAudio.clear();
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _setSpeechOnsetConfirmed(false);
    if (state.phase != VoiceActivityPhase.listening) {
      state = state.copyWith(phase: VoiceActivityPhase.listening);
      _deferStandbyOnListeningStarted();
    }
  }

  /// Only show the wake-word hint while LiveKit is in [SessionPhase.capturing].
  // ignore: unused_element -- called from VasOperationsMixin via its abstract decl
  void _maybeShowCapturingListeningHint({int delay = 400}) {
    if (ref.read(liveKitControllerProvider).sessionPhase !=
        SessionPhase.capturing) {
      return;
    }
    _showListeningHint(delay: delay);
  }

  void _showListeningHint({int delay = 400}) {
    Future.delayed(Duration(milliseconds: delay), () {
      if (state.phase != VoiceActivityPhase.listening) {
        return;
      }
      if (_inferSuspended) {
        return;
      }
      if (ref.read(isSpeakerEnrollmentBlockingProvider)) {
        return;
      }
      if (ref.read(liveKitControllerProvider).sessionPhase !=
          SessionPhase.capturing) {
        return;
      }

      // Timed/coalesced — safe while backgrounded (GATT may stall).
      ref
          .read(displayControllerProvider.notifier)
          .restoreCapturingHintNonBlocking(reason: 'listening_hint');
    });
  }
}
