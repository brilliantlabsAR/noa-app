part of 'package:noa/controllers/device_controller.dart';

mixin DeviceControllerAudioOps on DeviceControllerCore {
  @override
  void onBleLinkLostForHaloSpeaker() {
    unawaited(invalidateHaloSpeakerTx(reason: 'ble_link_down'));
    _escalateStuckHaloTx();
  }

  /// iOS can wedge the native pacer's write path (one frame out, then busy
  /// forever) while the main link keeps working; only a Bluetooth off/on
  /// clears it. First strike: rebind on a fresh manager. Still stuck: tell
  /// the user once per connection how to fix it. Voice stays on the native
  /// path either way, so healthy phones see no change.
  void _escalateStuckHaloTx() {
    final strikes = HaloAudioTxBridge.stuckStrikes;
    if (strikes == 0 || _isBleLinkDown()) {
      return;
    }
    if (strikes == 1) {
      _log.warning(
        '[HALO_TX] Write path stuck — next bind uses a fresh manager',
      );
      _haloTxFreshBindNext = true;
      return;
    }
    if (_haloTxStuckNoticeShown) {
      return;
    }
    // A banner in the background is never seen; try again on a later strike.
    if (SchedulerBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _haloTxStuckNoticeShown = true;
    _log.warning(
      '[HALO_TX] Write path still stuck after fresh bind '
      '(strikes=$strikes) — asking user to reset Bluetooth',
    );
    LocalNotification.showWarning(
      "Noa's voice can't reach Halo because of a Bluetooth issue on your "
      'iPhone. Please turn Bluetooth off and on in iPhone Settings → '
      "Bluetooth. If that doesn't help, restart your iPhone.",
      duration: const Duration(seconds: 12),
    );
  }

  @override
  void _scheduleHaloVolumeUpdate(double volume0to1) {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      // Device disconnected – clear the cache so next reconnect always resends
      _lastSentHaloVolumePct = null;
      _lastSentHaloSpeakerGain = null;
      _lastSentHaloSpeakerBudget = null;
      _lastSentHudFontSize = null;
      return;
    }

    final volPct = HaloVolumeLoudnessMap.firmwareVolumePercent(volume0to1);
    if (_lastSentHaloVolumePct == volPct) {
      return;
    }

    _haloVolumeDebounce?.cancel();
    _haloVolumeDebounce = Timer(const Duration(milliseconds: 150), () {
      _sendHaloSpeakerVolumePct(volPct);
    });
  }

  Future<void> _sendHaloSpeakerVolumePct(int volPct) async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }

    final clamped = volPct.clamp(0, 100);
    if (_lastSentHaloVolumePct == clamped) {
      return;
    }

    _noteHaloSpeakerRestart('volume=$clamped');
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(
          device,
          DeviceProtocolFlags.singleDataFlag,
          TxCode(value: DeviceProtocolFlags.haloSpeakerVolumeBase + clamped)
              .pack(),
        );
    _lastSentHaloVolumePct = clamped;
  }

  /// Push HUD font cell (8–16) to Lua. Debounced while the slider is moving.
  void scheduleHaloHudFontSize(int size) {
    final clamped = HaloHudFont.clamp(size);
    _hudFontDebounce?.cancel();
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      _lastSentHudFontSize = null;
      return;
    }
    if (_lastSentHudFontSize == clamped) {
      return;
    }
    _hudFontDebounce = Timer(const Duration(milliseconds: 150), () {
      unawaited(syncHaloHudFontSize(size: clamped));
    });
  }

  /// Push HUD font cell to Lua. Lua defaults to 8 until this arrives.
  Future<void> syncHaloHudFontSize({int? size}) async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }
    final clamped = HaloHudFont.clamp(size ?? UserPrefs().haloHudFontSize);
    if (_lastSentHudFontSize == clamped) {
      return;
    }
    try {
      // One small packet: sent beside Audio TX instead of being skipped (a
      // skipped write used to be recorded as sent and never retried).
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.hudFontFlag,
            TxCode(value: clamped).pack(),
            trafficClass: BleTrafficClass.control,
          );
      if (!sent) {
        return;
      }
      _lastSentHudFontSize = clamped;
      _log.info('[HUD_FONT] cell=$clamped');
    } catch (e) {
      _log.warning('[HUD_FONT] sync failed: $e');
    }
  }

  /// Push FW speaker.start gain (3 default / 12 A/B) before playback starts.
  /// 3 (was 6) with budget 50: a hard drive made Halo vibrate audibly and
  /// the buzz reached the mic, where the AEC cannot cancel it.
  Future<void> syncHaloSpeakerGain() async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }
    final gain = UserPrefs().haloTtsGain12 ? 12 : 3;
    if (_lastSentHaloSpeakerGain == gain) {
      return;
    }
    _noteHaloSpeakerRestart('gain=$gain');
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.speakerGainFlag,
            TxCode(value: gain).pack(),
          );
      _lastSentHaloSpeakerGain = gain;
      _log.info('[TTS_GAIN] speaker.start gain=$gain (A/B)');
    } catch (e) {
      _log.warning('[TTS_GAIN] sync failed: $e');
    }
  }

  /// Dev Tools only: push a Halo mic gain (-10..10, default 4) for testing.
  /// Lua restarts the live AI mic so the change is audible on the next chunk.
  Future<void> setHaloMicGain(int gain) async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }
    final clamped = gain.clamp(HaloMicGain.min, HaloMicGain.max);
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.micGainFlag,
            TxCode(value: HaloMicGain.wireByte(clamped)).pack(),
          );
      _log.info('[MIC_GAIN] microphone.start gain=$clamped (dev test)');
    } catch (e) {
      _log.warning('[MIC_GAIN] send failed: $e');
    }
  }

  /// Dev Tools only: switch the firmware AEC between its defaults and 0.8.17
  /// behaviour (FW >= 0.8.18; older firmware logs "AEC tune unsupported").
  Future<void> setHaloAecTune(HaloAecTune tune) async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.aecTuneFlag,
            TxCode(value: tune.index).pack(),
          );
      _log.info('[AEC_TUNE] ${tune.label} (dev test)');
    } catch (e) {
      _log.warning('[AEC_TUNE] send failed: $e');
    }
  }

  /// Push FW speaker.start budget: 90 with display-off A/B, else 50 (was
  /// 100, then 75; lowered with the gain until Halo no longer vibrates).
  ///
  /// Display off frees ~20mA, so budget=90 ≈ ~110 effective without
  /// the crash risk of budget=100 + display off.
  Future<void> syncHaloSpeakerBudget() async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }
    final budget =
        _haloSpeakerBudgetOverride ??
        (UserPrefs().haloTtsDisplayOff ? 90 : HaloSpeakerBudget.defaultBudget);
    if (_lastSentHaloSpeakerBudget == budget) {
      return;
    }
    _noteHaloSpeakerRestart('budget=$budget');
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.speakerBudgetFlag,
            TxCode(value: budget).pack(),
          );
      _lastSentHaloSpeakerBudget = budget;
      _log.info('[TTS_BUDGET] speaker.start budget=${budget}mA (A/B)');
    } catch (e) {
      _log.warning('[TTS_BUDGET] sync failed: $e');
    }
  }

  /// Dev Tools: use [budget] (null = normal value) for every following
  /// speaker start and send it now. Lua re-runs speaker.start when it is on.
  Future<void> setHaloSpeakerBudgetOverride(int? budget) async {
    _haloSpeakerBudgetOverride = budget?.clamp(
      HaloSpeakerBudget.min,
      HaloSpeakerBudget.max,
    );
    await syncHaloSpeakerBudget();
  }

  /// Gain + budget before Halo playback (loudness A/B).
  Future<void> syncHaloSpeakerLoudnessParams() async {
    await syncHaloSpeakerGain();
    await syncHaloSpeakerBudget();
  }

  /// `[SPK_RESTART]`: startPlayback / volume / gain / budget make Lua re-run
  /// `frame.speaker.start` while the speaker is on — a full stop + restart
  /// that drops audio queued on Halo. WARNING when speech is still in flight
  /// (first-word loss suspect, 2026-09-23).
  void _noteHaloSpeakerRestart(String reason) {
    final queued = HaloAudioTxBridge.speechFramesQueued;
    final inFlight = HaloAudioTxBridge.isSpeechTransmitting;
    _lastHaloSpeakerRestartAt = DateTime.now();
    _lastHaloSpeakerRestartReason = reason;
    final msg =
        '[SPK_RESTART] $reason armed=$_haloSpeakerPlaybackArmed '
        'speechInFlight=$inFlight queuedFrames=$queued';
    if (inFlight) {
      _log.warning('$msg — Halo drops audio already queued');
    } else {
      _log.info(msg);
    }
  }

  /// For `[SPK_FIRST_AUDIO]`: how long ago the last speaker restart was sent.
  String haloSpeakerRestartAge() {
    final at = _lastHaloSpeakerRestartAt;
    if (at == null) {
      return 'none';
    }
    return '${DateTime.now().difference(at).inMilliseconds}ms '
        '(${_lastHaloSpeakerRestartReason ?? '?'})';
  }

  /// Drop cached conditioner so the next chunk picks up Dev Tools makeup dB.
  void invalidateHaloTtsPcmConditioner() {
    _ttsPcmConditioner?.reset();
    _ttsPcmConditioner = null;
  }

  /// Conditioner makeup from Dev Tools (Boost / override); +15 dB default.
  /// Settings volume is firmware-side only.
  TtsPcmConditioner _haloTtsPcmConditioner() {
    final makeup = UserPrefs().haloTtsMakeupGainDb;
    final current = _ttsPcmConditioner;
    if (current == null || (current.makeupGainDb - makeup).abs() > 0.01) {
      _ttsPcmConditioner = TtsPcmConditioner(makeupGainDb: makeup);
    }
    return _ttsPcmConditioner!;
  }

  /// UI mic tap (home input / settings): plain capturing ↔ conversing toggle.
  /// An open note is committed first so the tap always ends in conversing.
  Future<void> toggleAssistantAudioFromUi() =>
      _toggleAssistantAudio(fromUi: true);

  /// Physical Halo click. Idle capturing opens a note; a note or a
  /// conversation ends back to idle capturing. Wake word owns conversing.
  Future<void> _toggleAssistantAudio({bool fromUi = false}) async {
    final device = state.device;
    if (device == null) {
      _log.warning('No device connected for assistant audio toggle');
      return;
    }

    // ── Standby guard ─────────────────────────────────────────────────────────
    // A button press that wakes Halo from device standby also delivers CLICK to
    // the app. The keepalive path owns wake (mic + LC3 + display). Toggling
    // capturing↔conversing here races _finishDeviceWake and breaks the second
    // voice-idle → standby cycle.
    final standby = ref.read(standbyCoordinatorProvider);
    if (standby.isInStandby ||
        standby.phase == StandbyCoordinatorPhase.waking ||
        standby.phase == StandbyCoordinatorPhase.entering) {
      _log.info(
        '[AUDIO_TOGGLE] Ignored — device standby lifecycle active '
        '(phase=${standby.phase.name}); wake handled via keepalive',
      );
      return;
    }

    // ── Overlay guard ─────────────────────────────────────────────────────────
    // When an encounter, Genesis questionnaire, or miniApp program is active,
    // the Halo button is a deliberate no-op in BOTH directions:
    //
    //   capturing → conversing : already blocked inside LK.toggleConversing()
    //                            but the VAS sync below would still call
    //                            handleButtonToListening() → spurious
    //                            finishTranscribeAndSend() + notifyConversationEnded().
    //
    //   conversing → capturing : no guard exists in LK for this direction (the
    //                            overlay interrupt normally moves LK to capturing
    //                            first, but there is a race window where LK could
    //                            still be in conversing when the button fires).
    //
    // One guard here covers both directions and all three overlay types.
    try {
      final encounterActive =
          ref.read(encounterControllerProvider).status != EncounterStatus.idle;
      final genesisActive = ref
          .read(chatOverlayNotifierProvider)
          .showingQuestionnaire;
      final programActive = ref
          .read(simpleExecutionStateNotifierProvider)
          .isRunning;
      if (encounterActive || genesisActive || programActive) {
        _log.info(
          '[AUDIO_TOGGLE] Button ignored — overlay active '
          '(encounter=$encounterActive genesis=$genesisActive program=$programActive)',
        );
        return;
      }
    } catch (_) {
      // Providers not ready yet — allow the toggle to proceed rather than
      // silently block a legitimate button press on startup.
    }

    // Voice intent: free the NPU before any await below (note start/end or
    // conversing toggle) so vision never delays the voice pipeline.
    if (VasCapability.isSupported(device)) {
      ref
          .read(visionLanguageServiceProvider.notifier)
          .preemptForVoice(fromUi ? 'ui_tap' : 'halo_button');
    }

    // ── Note-taking ("Capturing for memory") ─────────────────────────────────
    // The Halo click is the only way in or out of a note on VAS devices. Cloud
    // only has no wake word (and no notes), so its click stays the capturing ↔
    // conversing toggle below. A UI tap commits the note and continues into
    // conversing.
    final vasSupported = VasCapability.isSupported(device);
    if (vasSupported && ref.read(isNoteTakingActiveProvider)) {
      _log.info(
        '[AUDIO_TOGGLE] Ends note taking → ${fromUi ? "conversing" : "idle"}',
      );
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .finishNoteTakingFromButton();
      if (!fromUi) {
        return;
      }
    }

    try {
      final liveKitController = ref.read(liveKitControllerProvider.notifier);
      final liveKitState = ref.read(liveKitControllerProvider);

      // A reply can still be playing after its conversation ended (a turn
      // that was sent is owed its answer). A Halo click then means "stop
      // talking": it only stops the voice. It must not open a note, which
      // would record Noa's own voice as a memory. With nothing playing, the
      // click starts a note as always.
      if (vasSupported &&
          !fromUi &&
          liveKitState.sessionPhase == SessionPhase.capturing &&
          ref.read(ttsAudioServiceProvider)) {
        _log.info('[AUDIO_TOGGLE] Reply playing while idle — click stops it');
        try {
          await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
        } catch (e) {
          _log.fine('[AUDIO_TOGGLE] stopSpeaking failed: $e');
        }
        return;
      }

      if (liveKitState.isCaptureSessionActive) {
        if (liveKitState.sessionPhase == SessionPhase.conversing) {
          // Ends the conversation → idle capturing (never a note).
          _log.info('[AUDIO_TOGGLE] Ends conversation — stopping TTS first');
          try {
            await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
          } catch (e) {
            _log.fine('[AUDIO_TOGGLE] stopSpeaking failed: $e');
          }
        }
        await _toggleSessionPhaseForTap(
          liveKitController,
          vasSupported: vasSupported,
          fromUi: fromUi,
        );
      } else {
        final roomLive =
            liveKitState.roomStatus == RoomConnectionStatus.connected;
        if (roomLive) {
          if (liveKitState.sessionPhase == SessionPhase.capturing ||
              liveKitState.sessionPhase == SessionPhase.conversing) {
            _log.info(
              'LiveKit room live but streaming flag stale — toggling capture mode',
            );
            await _toggleSessionPhaseForTap(
              liveKitController,
              vasSupported: vasSupported,
              fromUi: fromUi,
            );
          } else {
            _log.info(
              'LiveKit streaming inactive — recovering via startVoiceSession',
            );
            await liveKitController.startVoiceSession(device, isManual: true);
          }
        } else {
          _log.info(
            'LiveKit streaming not active - ignoring assistant audio toggle',
          );
        }
      }
    } catch (e) {
      _log.warning('Error toggling assistant audio: $e');
    }
  }

  /// Session-phase routing shared by the Halo click and the UI tap:
  ///   VAS idle capturing + click → open a note (wake word owns conversing).
  ///   VAS idle capturing + UI tap → conversing (LK toggle + VAS sync).
  ///   conversing → capturing (LK toggle + VAS sync).
  ///   no voice pipeline (unsupported platform) → plain capturing ↔ conversing
  ///   toggle.
  Future<void> _toggleSessionPhaseForTap(
    LiveKitController liveKitController, {
    required bool vasSupported,
    required bool fromUi,
  }) async {
    final sessionPhase = ref.read(liveKitControllerProvider).sessionPhase;
    if (vasSupported && !fromUi && sessionPhase == SessionPhase.capturing) {
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .startNoteTakingFromButton(reason: 'halo_click_idle_capturing');
      return;
    }

    // TODO if liveKitState.isAssistantAudioEnabled
    // and liveKitController.setAssistantAudioEnabled(true/false)
    // rather than a toggle so we can have more explicit control?
    _log.info("Toggling assistant audio");
    await liveKitController.toggleConversing();

    // Sync VAS state to the new LK sessionPhase so timers/WW are correct.
    // Only if VAS is supported on this device (Halo + iOS currently).
    if (vasSupported) {
      final newSessionPhase = ref.read(liveKitControllerProvider).sessionPhase;
      final vas = ref.read(voiceActivityServiceProvider.notifier);
      if (newSessionPhase == SessionPhase.capturing) {
        vas.handleButtonToListening();
      } else if (newSessionPhase == SessionPhase.conversing) {
        vas.handleButtonToConversing();
      }
    }
  }

  Future<void> startHaloSpeakerOutput() async {
    final device = state.device;
    if (device == null) {
      _log.warning("No device connected for Halo speaker output");
      return;
    }

    if (device.type != BrilliantDeviceType.halo) {
      _log.warning("Device is not Halo - cannot start Halo speaker output");
      return;
    }

    // Belt-and-suspenders: TTS may start before BluetoothController syncs the
    // explicit link flag (e.g. system-connected auto-reconnect paths).
    if (!_bleLinkConnected) {
      _bleLinkConnected = true;
    }

    // Armed but native TX unbound — full restart before accepting PCM.
    if (_haloSpeakerPlaybackArmed && !_haloSpeakerTxTransportLive) {
      _log.warning(
        '[Halo speaker] Armed but TX transport dead — forcing full restart',
      );
      await invalidateHaloSpeakerTx(reason: 'stale_armed_unbound');
    }

    // Already armed — skip rebind/warmup on every PCM frame.
    if (_haloSpeakerTxReady) {
      return;
    }

    final inFlight = _haloSpeakerStartInFlight;
    if (inFlight != null) {
      try {
        // Never await a stuck start forever — hybrid attach uses a 5s budget
        // and Dart Future.timeout does not cancel the underlying future.
        await inFlight.timeout(const Duration(milliseconds: 3500));
      } on TimeoutException {
        _log.warning(
          '[Halo speaker] Prior start stuck — abandoning for fresh start',
        );
        _abandonHaloSpeakerStartInFlight();
      }
      if (_haloSpeakerTxReady) {
        return;
      }
      // Previous start failed before arming — fall through and retry.
    }

    final startGeneration = _haloSpeakerStartGeneration;
    final done = Completer<void>();
    _haloSpeakerStartInFlight = done.future;
    try {
      await _startHaloSpeakerOutputBody(
        device,
        startGeneration: startGeneration,
      ).timeout(const Duration(seconds: 4));
    } on TimeoutException {
      _log.warning('[Halo speaker] start body timed out after 4s');
      if (_haloSpeakerStartGeneration == startGeneration) {
        _haloSpeakerStartGeneration++;
        _haloSpeakerPlaybackArmed = false;
      }
      // Propagate so hybrid attach can recover — do not pretend start succeeded.
      rethrow;
    } finally {
      if (!done.isCompleted) {
        done.complete();
      }
      if (identical(_haloSpeakerStartInFlight, done.future)) {
        _haloSpeakerStartInFlight = null;
      }
    }
  }

  void _abandonHaloSpeakerStartInFlight() {
    _haloSpeakerStartGeneration++;
    _haloSpeakerStartInFlight = null;
    _haloSpeakerPlaybackArmed = false;
  }

  Future<void> _startHaloSpeakerOutputBody(
    BrilliantDevice device, {
    required int startGeneration,
  }) async {
    bool stillCurrent() => _haloSpeakerStartGeneration == startGeneration;
    if (_lc3Encoder != null &&
        _lc3EncoderSampleRateHz !=
            DeviceController.haloSpeakerLc3SampleRateHz) {
      _log.info(
        'Halo speaker LC3 rate changed '
        '($_lc3EncoderSampleRateHz → ${DeviceController.haloSpeakerLc3SampleRateHz} Hz) — reinit encoder',
      );
      try {
        _lc3Sub?.cancel();
      } catch (_) {}
      _lc3Sub = null;
      if (_useNativeHaloAudioTx) {
        try {
          await HaloAudioTxBridge.stop();
        } catch (_) {}
        _useNativeHaloAudioTx = false;
      }
      try {
        _lc3PacketPacer?.dispose();
      } catch (_) {}
      _lc3PacketPacer = null;
      try {
        _lc3Encoder?.dispose();
      } catch (_) {}
      _lc3Encoder = null;
      _lc3EncoderSampleRateHz = null;
    }

    if (_lc3Encoder == null) {
      _lc3Encoder = Lc3EncoderService();
      await _lc3Encoder!.init(
        sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
        channels: 1,
        frameDurationUs: DeviceController.haloSpeakerLc3FrameDurationUs,
        targetBitrate: DeviceController.haloSpeakerLc3Bitrate,
      );
      _lc3EncoderSampleRateHz = DeviceController.haloSpeakerLc3SampleRateHz;
    }

    if (!_useNativeHaloAudioTx && HaloAudioTxBridge.isSupportedPlatform) {
      final fresh = _haloTxFreshBindNext;
      _haloTxFreshBindNext = false;
      final bound = await HaloAudioTxBridge.bind(
        remoteId: device.uuid,
        fresh: fresh,
      );
      _useNativeHaloAudioTx = bound;
    } else if (_useNativeHaloAudioTx) {
      final bound = await HaloAudioTxBridge.bind(remoteId: device.uuid);
      _useNativeHaloAudioTx = bound;
    }

    if (!_useNativeHaloAudioTx) {
      _lc3PacketPacer ??= Lc3PacketPacer(
        intervalMs: 10,
        maxBufferDelayFrames:
            6000, // 60 seconds buffer to handle long responses
        sendAudio: (data) async {
          if (!_assumeBleLinkUpForLc3()) {
            return;
          }
          try {
            await device.sendAudio(data);
          } catch (e) {
            // BLE timeout can happen briefly when switching audio routes (e.g. speaker→Halo).
            // Log at fine level to avoid noise; the pacer will retry on the next packet.
            _log.fine(
              'Halo sendAudio error (likely transient during route switch): $e',
            );
          }
        },
        isConnected: _assumeBleLinkUpForLc3,
      );
    } else {
      try {
        _lc3PacketPacer?.dispose();
      } catch (_) {}
      _lc3PacketPacer = null;
      _log.info('[HALO_TX] Using native Audio TX pacer');
    }

    // listen for encoded LC3 frames
    _lc3Sub?.cancel();
    _lc3Sub = _lc3Encoder?.outputStream.listen((lc3Frame) {
      try {
        if (_useNativeHaloAudioTx) {
          if (!HaloAudioTxBridge.isBound) {
            // Native TX went away mid-stream (link_lost / event-channel drop).
            // enqueue() would silently discard every frame from here on and
            // the speaker would stay dead until the app restarts, so tear the
            // TX down — the next PCM chunk rearms and rebinds.
            //
            // Clear the flag synchronously first: invalidate is async and
            // frames keep arriving every 10 ms, so without this each one would
            // log and schedule another teardown while the first is still in
            // flight. Later frames now fall through to the (null) Dart pacer
            // and are dropped quietly until invalidate cancels this listener.
            _useNativeHaloAudioTx = false;
            _log.warning(
              '[HALO_TX] Native TX unbound mid-stream — invalidating for rebind',
            );
            unawaited(invalidateHaloSpeakerTx(reason: 'tx_unbound_mid_stream'));
            return;
          }
          // Fire-and-forget + coalesced enqueueBatch inside the bridge.
          HaloAudioTxBridge.enqueue(lc3Frame);
        } else {
          _lc3PacketPacer?.onNewPacketReceived(lc3Frame);
        }
      } catch (e) {
        _log.severe("BLE Write Error: $e");
      }
    }, onDone: stopHaloSpeakerOutput);

    try {
      const sampleRateHz = DeviceController.haloSpeakerLc3SampleRateHz;
      const frameDurationUs = DeviceController.haloSpeakerLc3FrameDurationUs;
      const targetBitrate = DeviceController.haloSpeakerLc3Bitrate;

      // Expected LC3 frame size = (bitrate / 8) * (duration_sec)
      const expectedFrameSize =
          (targetBitrate ~/ 8) * frameDurationUs ~/ 1000000;

      _log.info("Starting Halo speaker audio output");
      _log.info(
        "LC3 Config: ${sampleRateHz}Hz, ${frameDurationUs ~/ 1000}ms frames, ${targetBitrate ~/ 1000}kbps",
      );
      _log.info("Expected LC3 frame size: $expectedFrameSize bytes");
      _log.info(
        "⚠️  IMPORTANT: Sample rate must match app.lua speaker config (currently ${sampleRateHz}Hz)",
      );

      // Fresh loudness state per speaker session (no envelope bleed).
      _haloTtsPcmConditioner().reset();

      if (!stillCurrent()) {
        return;
      }

      try {
        final vol = ref.read(haloVolumeProvider);
        final volPct = HaloVolumeLoudnessMap.firmwareVolumePercent(vol);
        await _sendHaloSpeakerVolumePct(volPct);
      } catch (_) {}

      if (!stillCurrent()) {
        return;
      }

      // Bound loudness BLE (gain+budget) so a slow GATT write cannot burn the
      // whole start budget and leave hybrid WebRTC with an unarmed speaker.
      try {
        await syncHaloSpeakerLoudnessParams().timeout(
          const Duration(seconds: 2),
        );
      } catch (e) {
        _log.warning('[Halo speaker] loudness sync skipped during start: $e');
      }

      if (!stillCurrent()) {
        return;
      }

      _noteHaloSpeakerRestart('startPlayback(start)');
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.startPlaybackFlag);

      if (!stillCurrent()) {
        return;
      }

      // Warm-up silence uses [_haloSpeakerCanEncode] (encoder+TX live) without
      // marking armed yet — so a mid-start stopPlayback / abandon cannot leave
      // "armed" true with a dead Lua speaker path.
      _log.info("Injecting silence to warm up Halo speaker...");
      const silenceBytes = sampleRateHz * 200 ~/ 1000 * 2; // 200ms mono 16-bit
      final silence = Uint8List(silenceBytes);
      await enqueueHaloSpeakerAudio(
        silence,
        inputSampleRate: sampleRateHz,
      ).timeout(const Duration(seconds: 1));

      if (!stillCurrent()) {
        return;
      }

      // Wait for silence to fully process through LC3 encoder and packet pacer
      await Future.delayed(const Duration(milliseconds: 300));

      if (!stillCurrent()) {
        return;
      }

      _haloSpeakerPlaybackArmed = true;
      _lastHaloPlaybackRearmAt = DateTime.now();
      _haloSpeakerNeedsPlaybackRearm = false;
      _log.info("✅ Halo speaker started successfully");
    } catch (e) {
      if (stillCurrent()) {
        _haloSpeakerPlaybackArmed = false;
      }
      _log.severe("❌ Error starting Halo speaker output: $e");
      rethrow;
    }
  }

  /// Keep Halo speaker live for cloud/hybrid TTS.
  ///
  /// When already armed, this is a no-op unless [forcePlaybackRearm] or a prior
  /// [clearHaloSpeakerQueue] marked rearm needed (barge/standby underrun comfort).
  /// Soft mid-stream attach must not poke startPlayback — BLE contends with LC3.
  Future<void> ensureHaloSpeakerPlayback({
    bool forcePlaybackRearm = false,
  }) async {
    final existing = _haloSpeakerEnsureInFlight;
    if (existing != null) {
      await existing;
      // After the in-flight ensure, only continue if still marked.
      if (!forcePlaybackRearm && !_haloSpeakerNeedsPlaybackRearm) {
        return;
      }
    }

    final future = _ensureHaloSpeakerPlaybackBody(
      forcePlaybackRearm: forcePlaybackRearm,
    );
    _haloSpeakerEnsureInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_haloSpeakerEnsureInFlight, future)) {
        _haloSpeakerEnsureInFlight = null;
      }
    }
  }

  Future<void> _ensureHaloSpeakerPlaybackBody({
    required bool forcePlaybackRearm,
  }) async {
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }

    // Do not Lua-only re-arm when TX transport is dead.
    if (!_haloSpeakerTxReady || !_haloSpeakerTxTransportLive) {
      if (_haloSpeakerPlaybackArmed && !_haloSpeakerTxTransportLive) {
        await invalidateHaloSpeakerTx(reason: 'ensure_unbound');
      }
      await startHaloSpeakerOutput();
      return;
    }

    if (!_assumeBleLinkUpForLc3()) {
      return;
    }

    final needsRearm = forcePlaybackRearm || _haloSpeakerNeedsPlaybackRearm;
    if (!needsRearm) {
      return;
    }

    final last = _lastHaloPlaybackRearmAt;
    if (last != null &&
        DateTime.now().difference(last) <
            DeviceControllerCore._haloPlaybackRearmMinInterval) {
      // Keep [_haloSpeakerNeedsPlaybackRearm] so a later enqueue can retry —
      // hammering startPlayback during LC3 comfort TX causes GATT_WRITE_BUSY.
      return;
    }

    try {
      _noteHaloSpeakerRestart('startPlayback(rearm)');
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.startPlaybackFlag);
      _lastHaloPlaybackRearmAt = DateTime.now();
      _haloSpeakerNeedsPlaybackRearm = false;
      _log.info('Halo speaker playback re-armed (startPlayback)');
    } catch (e) {
      // Keep the flag so the next enqueue/ensure retries — silent TX otherwise.
      // Stamp the clock so GATT_BUSY does not retry in a tight loop.
      _haloSpeakerNeedsPlaybackRearm = true;
      _lastHaloPlaybackRearmAt = DateTime.now();
      _log.warning('Halo speaker playback re-arm failed: $e');
    }
  }

  /// Agent returned to listening — stop LC3 comfort underrun without scheduling
  /// another startPlayback (that loop floods GATT on Android hybrid Halo).
  ///
  /// Halo plays ~500 ms or more behind the agent, so a reply that ended
  /// normally is played out first. [interrupted] drops what is left at once.
  void releaseHaloSpeakerAfterAgentTurn({required bool interrupted}) {
    if (interrupted) {
      if (_useNativeHaloAudioTx) {
        unawaited(HaloAudioTxBridge.clear(reason: 'agentTurnEnd'));
      }
      _lc3PacketPacer?.clear();
    } else if (_useNativeHaloAudioTx) {
      // The Dart pacer needs nothing here: it stops when its buffer is empty.
      unawaited(HaloAudioTxBridge.finish(reason: 'agentTurnEnd'));
    }
    _haloSpeakerNeedsPlaybackRearm = false;
  }

  Future<void> enqueueHaloSpeakerAudio(
    Uint8List pcmData, {
    int inputSampleRate = DeviceController.haloSpeakerLc3SampleRateHz,
    bool conditionLoudness = false,
  }) async {
    // Mid-start warm-up silence must encode without requiring armed — otherwise
    // enqueue → startHaloSpeakerOutput awaits the same in-flight future (deadlock).
    final midStartEncode =
        _haloSpeakerStartInFlight != null && _haloSpeakerCanEncode;

    // Safety net for local TTS + cloud RTC + cues: after barge/standby clear,
    // Dart can stay "armed" while firmware TX is underrun-comfort (silent).
    // Skip while a full start is already in flight (warmup silence enqueues).
    if (_haloSpeakerNeedsPlaybackRearm && _haloSpeakerStartInFlight == null) {
      try {
        await ensureHaloSpeakerPlayback(forcePlaybackRearm: true);
      } catch (e) {
        _log.warning('[Halo speaker] pre-enqueue rearm failed: $e');
      }
    }

    if (!_haloSpeakerTxReady && !midStartEncode) {
      final device = state.device;
      if (device != null && device.type == BrilliantDeviceType.halo) {
        _log.fine(
          '[Halo speaker] LC3 not ready — starting output for incoming PCM',
        );
        await startHaloSpeakerOutput();
      }
    }
    if (!_haloSpeakerCanEncode) {
      _log.warning(
        "LC3 encoder or packet pacer not initialized for Halo speaker",
      );
      return;
    }

    try {
      const targetRateHz = DeviceController.haloSpeakerLc3SampleRateHz;

      // Callers must already supply 16 kHz int16 LE PCM (TTS resamples on Android;
      // LiveKit renderer is tapped at [LiveKitConfig.rtcRendererSampleRate]).
      if (inputSampleRate != targetRateHz) {
        _log.warning(
          '[Halo speaker] PCM rate mismatch: $inputSampleRate Hz '
          '(expected $targetRateHz Hz) — dropping frame',
        );
        return;
      }

      var dataToEncode = pcmData;
      if (conditionLoudness) {
        dataToEncode = _haloTtsPcmConditioner().process(pcmData);
      }

      // Calculate PCM chunk size for 10ms at target rate
      const processingRateHz = DeviceController.haloSpeakerLc3SampleRateHz;
      const frameDurationMs = 10;
      const bytesPerSample = 2; // 16-bit PCM
      const channels = 1;

      const pcm10msSize =
          processingRateHz ~/
          1000 *
          frameDurationMs *
          bytesPerSample *
          channels;

      // Throttle encode vs 10ms BLE drain so the native queue cannot hit
      // maxFrames / drop-oldest at utterance start (garbled first sentence).
      var framesSinceYield = 0;
      for (
        int offset = 0;
        offset < dataToEncode.length;
        offset += pcm10msSize
      ) {
        if (_useNativeHaloAudioTx && framesSinceYield >= 20) {
          await HaloAudioTxBridge.awaitSpaceIfNeeded();
          framesSinceYield = 0;
        }
        final end = (offset + pcm10msSize <= dataToEncode.length)
            ? offset + pcm10msSize
            : dataToEncode.length;
        var chunk = dataToEncode.sublist(offset, end);

        // Pad incomplete chunk with silence
        if (chunk.length < pcm10msSize) {
          final paddedChunk = Uint8List(pcm10msSize);
          paddedChunk.setRange(0, chunk.length, chunk);
          chunk = paddedChunk;
        }

        // A link-loss teardown during the back-pressure await disposes the
        // encoder; the rest of this PCM has nowhere to go.
        final encoder = _lc3Encoder;
        if (encoder == null) {
          _log.fine('Halo speaker TX torn down mid-chunk — dropping rest');
          return;
        }
        encoder.sendPcmChunk(chunk);
        framesSinceYield++;
      }
      if (_useNativeHaloAudioTx) {
        await HaloAudioTxBridge.awaitSpaceIfNeeded();
      }
    } catch (e) {
      _log.warning("Error encoding/enqueuing Halo speaker audio: $e");
    }
  }

  void clearHaloSpeakerQueue({required String reason}) {
    if (_useNativeHaloAudioTx) {
      unawaited(HaloAudioTxBridge.clear(reason: reason));
    }
    _lc3PacketPacer?.clear();
    // After clear, firmware often keeps transmitting comfort silence. Mark so
    // the next ensureHaloSpeakerPlayback sends startPlayback again.
    _haloSpeakerNeedsPlaybackRearm = true;
    _lastHaloPlaybackRearmAt = null;
  }

  /// Native bridge bound (or Dart pacer live) — required for real LC3 TX.
  bool get _haloSpeakerTxTransportLive {
    if (_useNativeHaloAudioTx) {
      return HaloAudioTxBridge.isBound;
    }
    return _lc3PacketPacer != null;
  }

  /// Encoder + TX transport live (may be mid warm-up before armed).
  bool get _haloSpeakerCanEncode =>
      _lc3Encoder != null && _haloSpeakerTxTransportLive;

  /// Fully armed for public PCM (startPlayback + warm-up silence done).
  bool get _haloSpeakerTxReady =>
      _haloSpeakerPlaybackArmed && _haloSpeakerCanEncode;

  Future<void> waitForLuaWakeLayoutReady(Duration timeout) {
    final completer = Completer<void>();
    _wakeLayoutReadyCompleter = completer;
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        if (_wakeLayoutReadyCompleter == completer) {
          _wakeLayoutReadyCompleter = null;
        }
      },
    );
  }

  /// stopPlayback was sent elsewhere — clear armed so next ensure restarts.
  void markHaloSpeakerStoppedExternally() {
    // Abandon any in-flight start so a late body cannot re-arm after stopPlayback.
    _haloSpeakerStartGeneration++;
    _haloSpeakerPlaybackArmed = false;
    _lastHaloPlaybackRearmAt = null;
    _haloSpeakerNeedsPlaybackRearm = true;
  }

  /// Tear down encoder/native TX without a GATT stopPlayback write.
  ///
  /// Used on BLE link-down and when Dart discovers the native pacer is unbound
  /// while still "armed" — so the next ensure does a full bind + startPlayback.
  Future<void> invalidateHaloSpeakerTx({required String reason}) async {
    final hadTx =
        _haloSpeakerPlaybackArmed ||
        _lc3Encoder != null ||
        _useNativeHaloAudioTx ||
        _lc3PacketPacer != null ||
        _haloSpeakerStartInFlight != null;
    if (!hadTx) {
      return;
    }
    _log.info('[Halo speaker] Invalidating TX (reason=$reason)');
    _haloSpeakerStartGeneration++;
    _haloSpeakerStartInFlight = null;
    _lastHaloPlaybackRearmAt = null;
    _haloSpeakerPlaybackArmed = false;
    _haloSpeakerNeedsPlaybackRearm = true;

    try {
      _lc3Sub?.cancel();
    } catch (_) {}
    _lc3Sub = null;
    if (_useNativeHaloAudioTx || HaloAudioTxBridge.isBound) {
      try {
        await HaloAudioTxBridge.stop();
      } catch (_) {}
      _useNativeHaloAudioTx = false;
    }
    try {
      _lc3PacketPacer?.dispose();
    } catch (_) {}
    _lc3PacketPacer = null;
    try {
      _lc3Encoder?.dispose();
    } catch (_) {}
    _lc3Encoder = null;
    _lc3EncoderSampleRateHz = null;
    _ttsPcmConditioner?.reset();
  }

  Future<void> stopHaloSpeakerOutput() async {
    final device = state.device;
    if (device == null) {
      _log.warning("No device connected for Halo speaker output");
      await invalidateHaloSpeakerTx(reason: 'stop_no_device');
      return;
    }

    if (device.type != BrilliantDeviceType.halo) {
      _log.warning("Device is not Halo - cannot stop Halo speaker output");
      return;
    }

    // Only send BLE command if session link is still up.
    if (!_assumeBleLinkUpForLc3()) {
      _log.info(
        "Skipping stopPlayback BLE command - device already disconnected",
      );
      await invalidateHaloSpeakerTx(reason: 'stop_link_down');
      return;
    }

    try {
      _log.info("Stopping Halo speaker audio output");
      clearHaloSpeakerQueue(reason: 'stopHaloSpeakerOutput');
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.stopPlaybackFlag);
    } catch (e) {
      _log.warning("Error stopping Halo speaker output: $e");
    }

    await invalidateHaloSpeakerTx(reason: 'stop_halo_speaker_output');
  }

  Future<void> sendStandby(
    BrilliantDevice device, {
    bool listenOnWake = false,
  }) async {
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(
          device,
          DeviceProtocolFlags.standbyFlag,
          TxCode(value: listenOnWake ? 1 : 0).pack(),
        );
  }

  Future<void> _toggleLiveKitStreaming() async {
    _log.info("Toggling LiveKit streaming");

    final device = state.device;
    if (device == null) {
      _log.warning("No device connected for LiveKit toggle");
      return;
    }

    try {
      final liveKitController = ref.read(liveKitControllerProvider.notifier);
      final liveKitState = ref.read(liveKitControllerProvider);

      if (liveKitState.isCaptureSessionActive) {
        await liveKitController.leaveVoiceSession(device, isManual: true);
        _log.info("LiveKit streaming stopped");
      } else {
        await liveKitController.startVoiceSession(device, isManual: true);
        _log.info("LiveKit streaming started");
      }
    } catch (e) {
      _log.warning("Error toggling LiveKit streaming: $e");
    }
  }
}
