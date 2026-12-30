part of 'package:noa/services/voice_activity_service.dart';

/// Why a tapped Note button did not open a note.
enum NoteStartBlock {
  /// The voice pipeline is still loading or not listening yet.
  warmingUp,

  /// The voice pipeline stopped with an error.
  voiceError,

  /// A form or overlay owns the mic.
  panelOpen,

  /// The session is reconnecting (not capturing).
  reconnecting,
}

/// Longest Hybrid note on the free plan. Paid plans have no length limit, and
/// neither has a note the phone transcribes by itself.
const Duration kFreeNoteMaxLength = Duration(minutes: 10);

/// Halo button + note-taking (S13): external conversing/listening entry and button-driven memory capture.
mixin VasNoteTakingMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  void _notifyStandbyListeningStopped();
  Future<void> _prepareHybridListenTurn({required String reason});

  // ──────────────────────────────────────────────────────────────
  // Button-driven note-taking ("Capturing for memory")
  // ──────────────────────────────────────────────────────────────
  //
  // Only the Halo button (or the settings play/stop button) opens or closes a
  // note. While a note is open the wake-word model never runs (see
  // [_runWakeWordIfActive] / [_transitionToWakeWord]), so speech can never
  // move the session to conversing mid-note. Full on-device accumulates
  // Whisper clips per sentence; hybrid relies on [isNoteTakingActiveProvider]
  // alone, which arms the Narrative `user_audio` uplink in LiveKitAudioHandler.

  bool get _isNoteTakingActive => ref.read(isNoteTakingActiveProvider);

  /// Halo button while idle capturing, a button wake from device standby, or
  /// the settings play button: open a note-taking session. Returns why it did
  /// not start (null when it started or one is already open), so a button
  /// the user tapped can say so instead of doing nothing.
  Future<NoteStartBlock?> startNoteTakingFromButton({
    required String reason,
  }) async {
    if (_isNoteTakingActive) {
      _log.fine('[VAS] startNoteTakingFromButton ($reason): already active');
      return null;
    }
    if (state.phase != VoiceActivityPhase.listening) {
      _log.info(
        '[VAS] startNoteTakingFromButton ($reason) skipped — '
        'phase=${state.phase.name}',
      );
      return state.phase == VoiceActivityPhase.error
          ? NoteStartBlock.voiceError
          : NoteStartBlock.warmingUp;
    }
    if (_formCompleter != null) {
      _log.info('[VAS] startNoteTakingFromButton ($reason) skipped — form');
      return NoteStartBlock.panelOpen;
    }
    var overlay = false;
    try {
      overlay = ref.read(appOverlayManagerProvider);
    } catch (_) {
      overlay = false;
    }
    if (overlay) {
      _log.info('[VAS] startNoteTakingFromButton ($reason) skipped — overlay');
      return NoteStartBlock.panelOpen;
    }
    final lkFrame = ref.read(liveKitControllerProvider).sessionPhase;
    if (lkFrame != SessionPhase.capturing) {
      _log.info(
        '[VAS] startNoteTakingFromButton ($reason) skipped — '
        'lkFrame=${lkFrame.name}',
      );
      return NoteStartBlock.reconnecting;
    }

    _log.info('[VAS] Note-taking started from button ($reason)');
    // Standby ignores the note-taking gate — preempt so vision frees Whisper.
    ref
        .read(visionLanguageServiceProvider.notifier)
        .preemptForVoice('note_start:$reason');
    // A warm still on its settle/retry timer would start a compile under
    // the note; one already inside the SDK cannot be stopped.
    VasModelLoadSequence.cancelPendingVlmNpuWarm(reason: 'note_start');
    ref.read(isNoteTakingActiveProvider.notifier).state = true;
    _noteClipEndAbs = null;
    _noteCapturedText = false;
    if (VasCapability.isOnDeviceSpeechSupported()) {
      // The whole note streams into Nemotron when it is ready; otherwise the
      // note is captured clip by clip.
      ref.read(capturedSpeechPublisherProvider).beginLiveNote();
    } else {
      ref.read(cloudNoteLiveProvider).begin();
      _startFreeNoteTimer();
    }
    _clearChatForNoteTransition();
    // A wake-word window may be mid-flight — abandon it so the VAD onset
    // branch owns speech from here (WW scoring is gated off while active).
    if (_speechOnsetConfirmed) {
      _transitionToVAD();
    }
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _deferStandbyRecordSpeechActivity(confirmedSpeech: true);
    unawaited(
      ref.read(displayControllerProvider.notifier).showNoteTakingCapturing(),
    );
    return null;
  }

  /// Halo button (or settings stop button) while a note is open: commit the
  /// capture and return to untriggered (idle) capturing.
  Future<void> finishNoteTakingFromButton() async {
    _log.info(
      '[VAS] finishNoteTakingFromButton: button clicked to end capture',
    );
    await _commitNote();
  }

  /// Hybrid: the daily limit ran out while a note is open. The note is kept up
  /// to here; recording on would go past the limit. A note on a phone that
  /// transcribes by itself does not use the limit and stays open.
  Future<void> endNoteForDailyLimit() async {
    if (!_isNoteTakingActive || VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    _log.info('[VAS] Note-taking ended — daily limit reached');
    await _commitNote(
      savedMessage: 'Daily limit reached. Noa is saving your note.',
    );
  }

  /// The plan is read when the time is up: it may load, or be bought, while
  /// the note is open. With an own key there are no live words to limit.
  void _startFreeNoteTimer() {
    _freeNoteTimer?.cancel();
    _freeNoteTimer = Timer(kFreeNoteMaxLength, () {
      if (!ref.mounted ||
          !_isNoteTakingActive ||
          VasCapability.realtimeAgentSession ||
          ref.read(noaEntitlementNotifierProvider).value?.isFree != true) {
        return;
      }
      _log.info('[VAS] Note-taking ended — free note length reached');
      unawaited(_commitNote());
      unawaited(showFreeNoteLimitDialog(maxLength: kFreeNoteMaxLength));
    });
  }

  /// Ends the open note and keeps what it captured. [savedMessage] is shown
  /// for a Hybrid note, which the server saves later.
  Future<void> _commitNote({
    String savedMessage =
        'Note ended. Noa will save what it heard in a minute.',
  }) async {
    ref
        .read(visionLanguageServiceProvider.notifier)
        .preemptForVoice('note_end');
    ref.read(isNoteTakingActiveProvider.notifier).state = false;
    // Before the first await: a quick new note must not be closed by this one.
    _finishCloudNote(tellAgent: true);
    _silenceFrameCount = 0;
    _speechFrameCount = 0;
    // Hand the HUD back before transcribing, not after. The final Whisper pass
    // can take seconds, and for that whole window the session phase is capturing
    // with a stale note HUD — which is exactly the shape the rejoin-health
    // check treats as a lost hint, so it races us to redraw and the display
    // blinks. Releasing first also stops "Capturing for memory" the instant
    // the button is pressed.
    if (ref.mounted) {
      await ref
          .read(displayControllerProvider.notifier)
          .showUntriggeredListening();
    }
    // A live note had no clip; a clip here belongs to a note that fell
    // back (or to the next note, which must not be cut by this one).
    var hadText = true;
    final wasLive = await _finishLiveNote(background: false);
    if (!wasLive) {
      await _finishCapturingAmbientStt();
      hadText = _noteCapturedText;
    }
    _reportCaptureFinished(hadText: hadText);
    _clearChatForNoteTransition();
    // After the transcript closes, so the "+XP" is not drawn under it.
    _celebrateNoteEnd(wasLive: wasLive);
    if (ref.mounted && !VasCapability.isOnDeviceSpeechSupported()) {
      // The server writes this note, about a minute from now: say where it
      // went instead of ending in silence.
      showAppToast(savedMessage);
    }
    // Voice is idle here (capturing, no note): a failed notes model may
    // compile now instead of under the next note.
    ref.read(capturedSpeechPublisherProvider).retryNotesModelIfFailed();
  }

  /// Conversing requested (phone / home toggle) while a note is open. Without
  /// this the capture clip keeps the STT service armed, the toggle skips
  /// arming conversing, and capture Whisper, diarization and note publishes
  /// run underneath the user's turn. Waits only for the clip's Whisper text
  /// (the conversing clip shares the STT service); speaker split and publish
  /// run in the background and stay out of the new conversation's chat.
  Future<void> endNoteTakingForConversing() async {
    if (!_isNoteTakingActive) {
      return;
    }
    _log.info('[VAS] Note-taking ended — conversing requested');
    ref.read(isNoteTakingActiveProvider.notifier).state = false;
    _silenceFrameCount = 0;
    _speechFrameCount = 0;
    var hadText = true;
    final wasLive = await _finishLiveNote(background: true);
    if (!wasLive) {
      await _finishCapturingAmbientStt(publishInBackground: true);
      hadText = _noteCapturedText;
    }
    _reportCaptureFinished(hadText: hadText);
    _clearChatForNoteTransition();
    // set_attention(conversing) follows and ends it on the agent.
    _finishCloudNote(tellAgent: false);
    _celebrateNoteEnd(wasLive: wasLive);
  }

  /// Hybrid: closes the note's live words, if the agent sent any, and gives
  /// the "+XP" once it is known that someone spoke.
  void _finishCloudNote({required bool tellAgent}) {
    _freeNoteTimer?.cancel();
    final words = ref.read(cloudNoteLiveProvider).finish(tellAgent: tellAgent);
    if (words == null) {
      return;
    }
    ref
        .read(chatOverlayNotifierProvider.notifier)
        .clearForNoteTakingTransition();
    unawaited(
      words.then((heard) {
        if (!heard || !ref.mounted) {
          return;
        }
        ref
            .read(xpBurstProvider.notifier)
            .trigger(source: XpBurstSource.capture);
        ref
            .read(npcChallengeActivityReporterProvider)
            .reportFinished(NpcChallengeTrigger.capture);
      }),
    );
  }

  /// Hybrid note dropped (standby, session change): no "+XP", and the agent
  /// stops so it does not keep using the quota.
  void _dropCloudNote() {
    _freeNoteTimer?.cancel();
    final words = ref.read(cloudNoteLiveProvider).finish(tellAgent: true);
    if (words != null) {
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .clearForNoteTakingTransition();
    }
  }

  /// One "+XP" per finished note: a live note always has words (it only
  /// exists once speech streamed); a clip note only when a clip had text.
  void _celebrateNoteEnd({required bool wasLive}) {
    if (!wasLive) {
      _celebrateClipNote();
      return;
    }
    if (!ref.mounted) {
      return;
    }
    ref.read(xpBurstProvider.notifier).trigger(source: XpBurstSource.capture);
  }

  /// Clip-captured note just ended: one "+XP" when any clip had text (clips
  /// themselves never celebrate, or a note flashed it every sentence).
  void _celebrateClipNote() {
    if (!_noteCapturedText || !ref.mounted) {
      return;
    }
    _noteCapturedText = false;
    ref.read(xpBurstProvider.notifier).trigger(source: XpBurstSource.capture);
  }

  /// A note that captured words may bring the nearest NPC (~1 min later).
  /// A live note always has words; a clip note only when a clip had text.
  /// Without on-device speech [_finishCloudNote] reports it instead.
  void _reportCaptureFinished({required bool hadText}) {
    if (!hadText || !ref.mounted) {
      return;
    }
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    ref
        .read(npcChallengeActivityReporterProvider)
        .reportFinished(NpcChallengeTrigger.capture);
  }

  /// Ends a live note stream: its last utterance is transcribed and sent.
  /// [background] (conversing requested) waits a few seconds at most, keeps
  /// late turns out of the chat, and lets the rest finish behind. False when
  /// the note was not live (per-clip capture ends it instead).
  Future<bool> _finishLiveNote({required bool background}) async {
    final publisher = ref.read(capturedSpeechPublisherProvider);
    if (!publisher.isLiveNoteActive) {
      return false;
    }
    final done = publisher.finishLiveNote(mirrorToChat: !background);
    if (!background) {
      await done;
      return true;
    }
    try {
      await done.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      _log.info('[VAS] Live note still finishing — continues in background');
    }
    return true;
  }

  /// fullOnDevice: the note transcript and the Noa conversation never share
  /// the chat list — clear on every note start and end.
  void _clearChatForNoteTransition() {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    try {
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .clearForNoteTakingTransition();
    } catch (e) {
      _log.fine('[VAS] chat clear on note transition failed: $e');
    }
  }

  /// Device standby entry while a note is open (charging / manual / device
  /// initiated — voice-idle standby is blocked by the coordinator). Drop the
  /// flag so the next capturing window does not resume the uplink unasked.
  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  void _endNoteTakingForStandby() {
    if (!_isNoteTakingActive) {
      return;
    }
    _log.info('[VAS] Note-taking ended — device standby');
    ref.read(isNoteTakingActiveProvider.notifier).state = false;
    unawaited(
      ref.read(capturedSpeechPublisherProvider).cancelLiveNote('standby'),
    );
    _dropCloudNote();
    _clearChatForNoteTransition();
    try {
      final stt = ref.read(sttAudioServiceProvider.notifier);
      if (stt.isCapturedSpeechActive) {
        stt.cancel();
      }
    } catch (_) {}
  }

  /// Speech onset while a note is open. Full on-device starts a Whisper clip
  /// (prefilled with the onset audio); hybrid is already uplinking live.
  void _beginCapturingAmbientStt() {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    // A live note already has every sample; no per-clip Whisper.
    if (ref.read(capturedSpeechPublisherProvider).isLiveNoteActive) {
      return;
    }
    var prefill = _recentAudio.toList();
    // The ring ends at [_micSamplesTotal]. Keep only audio after the previous
    // clip stopped: older samples are already in that clip (and would repeat
    // its last words). Audio the previous clip did not get is still kept.
    final clipEnd = _noteClipEndAbs;
    if (clipEnd != null) {
      final fresh = _micSamplesTotal - clipEnd;
      if (fresh < prefill.length) {
        final keep = fresh < 0 ? 0 : fresh;
        _log.info(
          '[VAS] Note clip prefill ${prefill.length} → $keep samples '
          '(previous clip ended ${(keep / 16).round()} ms ago)',
        );
        prefill = prefill.sublist(prefill.length - keep);
      }
    }
    ref
        .read(sttAudioServiceProvider.notifier)
        .startCapturedSpeechAccumulation(prefill: prefill);
  }

  /// Sentence boundary (or clip rotation / button end): transcribe and
  /// publish the accumulated clip. Full on-device only. With
  /// [publishInBackground] only the transcription is awaited, and the
  /// published turns are not mirrored into the chat overlay.
  Future<void> _finishCapturingAmbientStt({
    bool publishInBackground = false,
  }) async {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    final stt = ref.read(sttAudioServiceProvider.notifier);
    if (!stt.isCapturedSpeechActive) {
      return;
    }
    // Every mic chunk up to here was fed to this clip (same handler, before
    // the ring update); it stops taking audio in finishCapturedSpeech below.
    _noteClipEndAbs = _micSamplesTotal;
    // STT reports idle before the final Whisper pass, and note-taking may
    // already be off — hold vision so a caption cannot unload Whisper
    // mid-transcription or during the speaker-split publish.
    final vision = ref.read(visionLanguageServiceProvider.notifier);
    const holdReason = 'note_final_stt';
    vision.beginVoiceHold(holdReason);
    var holdReleased = false;
    void releaseHold() {
      if (holdReleased) {
        return;
      }
      holdReleased = true;
      vision.endVoiceHold(holdReason);
    }

    try {
      final clip = await stt.finishCapturedSpeech();
      if (clip == null) {
        return;
      }
      if ((clip.text?.trim() ?? '').isNotEmpty) {
        _noteCapturedText = true;
      }
      final publish = ref
          .read(capturedSpeechPublisherProvider)
          .publishClip(
            pcm: clip.pcm,
            fullText: clip.text,
            liveId: clip.liveId,
            mirrorToChat: !publishInBackground,
          );
      if (publishInBackground) {
        holdReleased = true;
        unawaited(
          publish
              .catchError((Object e, StackTrace st) {
                _log.warning('[VAS] Captured-speech publish failed: $e', e, st);
              })
              .whenComplete(() => vision.endVoiceHold(holdReason)),
        );
        return;
      }
      await publish;
    } catch (e, st) {
      _log.warning('[VAS] Captured-speech publish failed: $e', e, st);
    } finally {
      releaseHold();
    }
  }

  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  Future<void> _rotateCapturingAmbientStt() async {
    await _finishCapturingAmbientStt();
    if (_isNoteTakingActive && state.phase == VoiceActivityPhase.listening) {
      _beginCapturingAmbientStt();
    }
  }

  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  Future<void> _cancelCapturingAmbientStt() async {
    final wasActive = _isNoteTakingActive;
    if (wasActive) {
      // Every other note end logs its reason; this one ended button-opened
      // captures silently (tester 10-07: capture stopped, nothing in the log).
      _log.warning(
        '[VAS] Note-taking ended — transition to listening '
        '(phase=${state.phase.name})\n${StackTrace.current.toString().split('\n').take(6).join('\n')}',
      );
    }
    ref.read(isNoteTakingActiveProvider.notifier).state = false;
    unawaited(
      ref
          .read(capturedSpeechPublisherProvider)
          .cancelLiveNote('note_cancelled'),
    );
    if (wasActive) {
      _dropCloudNote();
      _clearChatForNoteTransition();
    }
    try {
      final stt = ref.read(sttAudioServiceProvider.notifier);
      if (stt.isCapturedSpeechActive) {
        stt.cancel();
      }
    } catch (_) {}
    if (ref.mounted) {
      final lkFrame = ref.read(liveKitControllerProvider).sessionPhase;
      if (lkFrame == SessionPhase.capturing) {
        unawaited(
          ref
              .read(displayControllerProvider.notifier)
              .showUntriggeredListening(),
        );
      }
    }
  }

  /// Called by DeviceController after the Halo button put LK into [capturing].
  void handleButtonToListening() {
    if (state.phase == VoiceActivityPhase.listening) {
      _log.fine('[VAS] Button → WW listening skipped — already listening');
      return;
    }
    _log.info('[VAS] Button → WW listening (external)');
    ref.read(sttAudioServiceProvider.notifier).finishTranscribeAndSend();
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyConversationEnded();
    _transitionToListening(toggleLK: false);
  }

  /// Typed chat in glassless/VAS: enter conversing without STT or the 10 s
  /// no-speech coordinator guard ([ConversationCoordinator.notifyTextMessageSent]
  /// is called from [sendChatText] after the message is queued).
  void handleTextChatToConversing() {
    if (!_enterConversingFromExternal(source: 'text chat')) {
      return;
    }
    _log.info('[VAS] Text chat → conversing (no STT / no speech guard)');
  }

  /// Called by DeviceController after the Halo button put LK into [conversing].
  /// Also used by phone/glassless [toggleConversing] when STT is not armed.
  void handleButtonToConversing() {
    if (!_enterConversingFromExternal(source: 'button')) {
      return;
    }
    _log.info('[VAS] Button → conversing (external)');
    if (ref.read(voiceSessionModeProvider).usesCloudAgentSpeech) {
      ref.read(sttAudioServiceProvider.notifier).startHybridUtteranceCapture();
      // Mic restart must not leave agent manual without a local open turn.
      unawaited(_prepareHybridListenTurn(reason: 'button_conversing'));
    } else {
      ref.read(sttAudioServiceProvider.notifier).startAccumulation();
    }
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyConversationEntered();
    // Glassless phone-mic VAD often never promotes awaitingUserSpeech →
    // userSpeaking; force it so EOS / hybrid uplink can proceed (WW path
    // already does this in _transitionToConversing).
    if (_isGlasslessVasSession) {
      _logUserTurnOpened('glasslessButton');
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyUserSpeechDetected();
    }
  }

  /// Shared guard + VAS phase transition for external conversing entry.
  bool _enterConversingFromExternal({required String source}) {
    try {
      final encounterActive =
          ref.read(encounterControllerProvider).status != EncounterStatus.idle;
      final genesisActive = ref
          .read(chatOverlayNotifierProvider)
          .showingQuestionnaire;
      if (encounterActive || genesisActive) {
        _log.info('[VAS] Blocked $source conversing: overlay active.');
        return false;
      }
    } catch (_) {}

    _inWakeWordPhase = false;
    _setSpeechOnsetConfirmed(false);
    _speechFrameCount = 0;
    _vadBuffer.clear();
    _wwBuffer.clear();
    state = state.copyWith(phase: VoiceActivityPhase.conversing);
    _notifyStandbyListeningStopped();
    _openHybridManualTurnIfNeeded();

    ref
        .read(displayControllerProvider.notifier)
        .enterConversingState()
        .catchError(
          (Object e) => _log.warning('[VAS] Display update failed: $e'),
        );
    return true;
  }
}
