part of 'package:noa/services/voice_activity_service.dart';

/// Device standby + AAD wake (S3): standby audio gather, pre-wake LC3 decode, and standby-listening notifications.
mixin VasStandbyMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  void _endNoteTakingForStandby();
  bool _isStandbyActiveBlockingListening();
  void _onMicPcmChunk(Uint8List bytes);
  void _scheduleVadAndWakeWordInference();
  void resumeAfterStandby({
    bool preservePrewakeAudio = false,
    bool preserveWwRnnState = false,
  });
  void scheduleCapturingListeningGuard({required String reason});
  void suspendInference({bool isTts = false});

  // ── Device standby / AAD wake ──────────────────────────────────

  Future<void> pauseForDeviceStandby() async {
    if (_deviceStandbyActive) {
      if (!_deviceStandbyConfirmed) {
        _log.warning(
          '[VAS] Clearing stale deviceStandbyActive before re-entry',
        );
        _setDeviceStandbyActive(false);
      } else {
        return;
      }
    }
    _log.info('[VAS] Pausing LC3 pipeline for device standby');
    _endNoteTakingForStandby();
    if (state.phase == VoiceActivityPhase.conversing) {
      _endConversingListeningBubble(reason: 'device standby');
    }
    _setDeviceStandbyActive(true);
    _setSpeechOnsetConfirmed(false);
    _deviceStandbyConfirmed = false;
    _standbyPrewakeDecode = false;
    _deviceMicRestartedWhileStandby = false;
    _standbyAadWakeImminent = false;
    _standbyAadVoiceWake = false;
    _resetStandbyPrewakeBlePacketCount(reason: 'pause_for_device_standby');
    _postStandbyVadSuppressFrames = 0;
    _standbyPrewakeSetupFuture = null;
    _standbyWakeFeedChain = null;
    _postStandbyWwGraceUntil = null;
    _standbyWakePassthrough = false;
    _aadStandbyWwSilenceHoldUntil = null;
    _standbyAudioPending.clear();
    _recentAudio.clear();
    _vadBuffer.clear();
    _wwBuffer.clear();
    suspendInference();
    await _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;
    if (kMicUsesLc3) {
      ref.read(lc3DecoderNotifierProvider.notifier).clearBuffer();
    }
    // LC3 during standby is ingested via [DeviceController] →
    // [ingestDeviceLc3Payload] (same dataResponse subscription as keepalive).
    // Do not attach RxAudio here — a second dataResponse listener is unreliable.
    // Cancel-before-detach: see [_teardownBleAudioListener] — detaching first
    // leaks RxAudio's upstream subscription and floods Crashlytics with
    // "Cannot add new events after calling close" on every standby packet.
    await _teardownBleAudioListener();
    try {
      ref
          .read(visionLanguageServiceProvider.notifier)
          .flushDeferredBuffer(reason: 'device_standby');
    } catch (_) {}
  }

  /// True while device standby LC3 should be forwarded from [DeviceController].
  bool get isDeviceStandbyAudioActive => _deviceStandbyActive;

  /// Device → phone LC3 during standby (routed from [DeviceController]).
  void ingestDeviceLc3Payload(Uint8List payload) {
    if (payload.isEmpty) {
      return;
    }
    _onRawBleAudio(payload);
  }

  /// Fully restore Halo BLE + LC3 after standby wake.
  ///
  /// When [resetDecoder] is false, prewake decode already aligned the MDCT
  /// overlap with the live mic stream — resetting again mid-stream causes
  /// garbled PCM and WW scores stuck at 0.
  Future<void> _restorePostStandbyAudioPipeline(
    BrilliantDevice device, {
    bool resetDecoder = true,
  }) async {
    await _teardownBleAudioListener();

    if (kMicUsesLc3) {
      final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
      await decoder.ensureReady();
      if (resetDecoder) {
        decoder.clearBuffer();
        await decoder.resetDecoderAsync();
      }
      await _attachLc3DecoderListener();
    }

    _rxAudio = RxAudio(streaming: true);
    await _attachBleAudioListener(device);
  }

  /// Re-enable LC3 after device standby wake (same VAD → WW path as idle).
  Future<void> resumeFromDeviceStandby({
    required bool deviceMicAlreadyLive,
    BrilliantDevice? device,
  }) async {
    if (ref.read(glasslessModeNotifierProvider) ||
        isDeviceModeSwitchInProgress()) {
      _log.fine(
        '[VAS] resumeFromDeviceStandby skipped — phone mode or mode switch',
      );
      return;
    }

    final pendingCount = _standbyAudioPending.length;

    await (_standbyWakeFeedChain ?? Future<void>.value());
    if (_deviceMicRestartedWhileStandby ||
        _standbyAadWakeImminent ||
        _standbyPrewakeDecode ||
        _standbyPrewakeSetupFuture != null) {
      await _ensureStandbyPrewakeDecode();
    }
    if (!_standbyWakePassthrough) {
      _beginStandbyWakePassthrough();
    }

    final passthroughActive = _standbyWakePassthrough;
    final aadVoiceWake = _standbyAadVoiceWake;
    final recentAudioSamples = _recentAudio.length;

    final dev = device ?? ref.read(connectedBluetoothDeviceProvider);
    if (dev == null) {
      _clearDeviceStandbyCoordFlags();
      _clearStandbyWakeScoringFlags();
      _log.warning('[VAS] resumeFromDeviceStandby: no device');
      return;
    }

    _clearDeviceStandbyCoordFlags();

    await _restorePostStandbyAudioPipeline(
      dev,
      resetDecoder: !passthroughActive,
    );
    _flushStandbyPendingToDecoder(
      ref.read(lc3DecoderNotifierProvider.notifier),
    );

    if (!passthroughActive) {
      resumeAfterStandby();
    }

    _log.info(
      '[VAS] LC3 pipeline resumed after device standby '
      '(micAlreadyLive=$deviceMicAlreadyLive, passthrough=$passthroughActive, '
      'aadVoiceWake=$aadVoiceWake, '
      'recentAudio=$recentAudioSamples, flushed=$pendingCount packets, '
      'lc3Sub=${_lc3DecoderSub != null}, bleSub=${_audioSub != null})',
    );

    ref
        .read(standbyWakeRecorderProvider.notifier)
        .finalizeWake(
          pendingPacketsAtResume: pendingCount,
          prewakeRecentSamples: recentAudioSamples,
          wasPrewake: passthroughActive,
          deviceMicAlreadyLive: deviceMicAlreadyLive,
        );
    scheduleCapturingListeningGuard(reason: 'standby_wake_resume');
  }

  /// Device standby coordination only — keeps AAD WW grace/passthrough alive.
  void _clearDeviceStandbyCoordFlags() {
    _setDeviceStandbyActive(false);
    _deviceStandbyConfirmed = false;
    _standbyPrewakeDecode = false;
    _deviceMicRestartedWhileStandby = false;
    _standbyAadWakeImminent = false;
  }

  void _clearStandbyWakeScoringFlags() {
    _standbyAadVoiceWake = false;
    _standbyWakePassthrough = false;
    _aadStandbyWwSilenceHoldUntil = null;
  }

  void _resetStandbyPrewakeBlePacketCount({required String reason}) {
    if (_standbyPrewakeBlePackets > 0) {
      _log.fine(
        '[VAS] standby prewake BLE packets=$_standbyPrewakeBlePackets '
        '($reason)',
      );
    }
    _standbyPrewakeBlePackets = 0;
  }

  /// Resume inference and route wake LC3 into the idle VAD → WW pipeline.
  void _beginStandbyWakePassthrough() {
    if (_standbyWakePassthrough || !_deviceStandbyActive) {
      return;
    }
    _standbyWakePassthrough = true;
    final isAadWake = _standbyAadVoiceWake || _standbyAadWakeImminent;
    _prepareForStandbyWakeResume();

    if (isAadWake) {
      // Keep AAD capture intact — do not clip the start of "Hey Noa".
      _postStandbyVadSuppressFrames = 0;
    } else {
      _postStandbyVadSuppressFrames = _postStandbyVadSuppressFrameCount;
    }

    resumeAfterStandby(
      preservePrewakeAudio: isAadWake,
      preserveWwRnnState: isAadWake,
    );
    _seedStandbyWakeVadFromRecentAudio();
    if (isAadWake) {
      _armAadStandbyWakeWordImmediately();
    }
    ref
        .read(standbyWakeRecorderProvider.notifier)
        .noteLiveArmed(
          // Firmware snips PDM pop; app no longer discards leading samples.
          warmupDiscardSamples: 0,
          vadSuppressFrames: _postStandbyVadSuppressFrames,
        );
    _log.info(
      '[VAS] Standby wake passthrough — LC3 → VAD → WW'
      '${isAadWake ? ' (AAD WW immediate)' : ''}',
    );
  }

  /// AAD already proved speech on-device — score Hey Noa from first live PCM.
  void _armAadStandbyWakeWordImmediately() {
    if (_speechOnsetConfirmed) {
      return;
    }
    _wwConsecutiveAboveThreshold = 0;
    _wwPeakProbThisWindow = 0.0;
    _wwPrefillSamplesAtOnset = 0;
    _wwChunksScoredThisWindow = 0;
    _wwThresholdAtOnset = _standbyGraceWakeWordThreshold();
    _speechFrameCount = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
    _idleSilenceFrameCount = 0;
    _setSpeechOnsetConfirmed(true);
    // Audio gap since standby — start the streaming WW model from clean state.
    _wwNeedsReset = true;
    _wwBuffer.clear();
    final recent = _recentAudio.toList();
    if (recent.isNotEmpty) {
      _wwBuffer.addAll(recent);
      _wwPrefillSamplesAtOnset = _wwBuffer.length;
    }
    // Empty prewake: do not start the 8s WW wall-clock until PCM arrives —
    // otherwise we burn the window scoring silence and force a pause+retry.
    if (_wwBuffer.length < StandbyConfig.aadWwArmMinPcmSamples) {
      _wwStartedAt = null;
      _aadStandbyWwSilenceHoldUntil = DateTime.now().add(
        StandbyConfig.aadWwSilenceHold,
      );
      _log.info(
        '[VAS] AAD wake — WW pending PCM '
        '(buffer=${_wwBuffer.length}, need=${StandbyConfig.aadWwArmMinPcmSamples}, '
        'threshold=$_wwThresholdAtOnset)',
      );
      _scheduleAadWwArmWhenPcmReady();
      _scheduleVadAndWakeWordInference();
      return;
    }
    _wwStartedAt = DateTime.now();
    _aadStandbyWwSilenceHoldUntil = DateTime.now().add(
      StandbyConfig.aadWwSilenceHold,
    );
    _scheduleVadAndWakeWordInference();
    _log.info(
      '[VAS] AAD wake — WW armed immediately '
      '(buffer=${_wwBuffer.length}, threshold=$_wwThresholdAtOnset, '
      'silenceHold=${StandbyConfig.aadWwSilenceHold.inSeconds}s)',
    );
  }

  void _scheduleAadWwArmWhenPcmReady() {
    _aadWwArmPcmTimer?.cancel();
    final deadline = DateTime.now().add(StandbyConfig.aadWwArmPcmWait);
    _aadWwArmPcmTimer = Timer.periodic(const Duration(milliseconds: 40), (t) {
      if (!ref.mounted || !_speechOnsetConfirmed) {
        t.cancel();
        _aadWwArmPcmTimer = null;
        return;
      }
      if (_wwBuffer.length >= StandbyConfig.aadWwArmMinPcmSamples ||
          DateTime.now().isAfter(deadline)) {
        t.cancel();
        _aadWwArmPcmTimer = null;
        if (_wwStartedAt == null && _speechOnsetConfirmed) {
          _wwStartedAt = DateTime.now();
          _wwPrefillSamplesAtOnset = _wwBuffer.length;
          _log.info(
            '[VAS] AAD wake — WW wall-clock armed '
            '(buffer=${_wwBuffer.length})',
          );
          _scheduleVadAndWakeWordInference();
        }
      }
    });
  }

  /// Feed prewake PCM into VAD without dropping it — WW prefill uses [_recentAudio].
  void _seedStandbyWakeVadFromRecentAudio() {
    if (_recentAudio.isEmpty) {
      return;
    }
    _vadBuffer.addAll(_recentAudio.toList());
    _scheduleVadAndWakeWordInference();
    _log.info(
      '[VAS] Standby wake — seeded VAD with ${_recentAudio.length} prewake samples',
    );
  }

  /// Keep standby warmup/suppress frames in the ring buffer for WW prefill.
  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  void _accumulateStandbyWarmupAudio(Uint8List bytes) {
    if (!_standbyWakePassthrough) {
      return;
    }
    final samples = VoiceActivityService.pcm16ToFloat(bytes);
    if (samples.isEmpty) {
      return;
    }
    _recentAudio.addAll(samples);
    _micSamplesTotal += samples.length;
    while (_recentAudio.length > _recentAudioMax) {
      _recentAudio.removeFirst();
    }
    // This ring write bypasses the carry, so the ring would no longer be the
    // carry's tail — drop it rather than prepend misaligned audio.
    _postCommitCarry.clear();
    if (_standbyWakePassthrough ||
        (_standbyAadVoiceWake && _isStandbyAadWwGraceActive())) {
      ref.read(standbyWakeRecorderProvider.notifier).notePrewakeLc3Pcm(bytes);
    }
  }

  /// Lua confirmed device standby.
  void markDeviceStandbyConfirmed() {
    _deviceStandbyConfirmed = true;
    _vadBuffer.clear();
    _wwBuffer.clear();
    ref.read(standbyWakeRecorderProvider.notifier).beginStandbySession();
    _log.info('[VAS] Device standby confirmed — LC3 wake decode armed');
  }

  /// Lua printed "AAD wake accepted" — mic/keepalive follow; arm LC3 decode now.
  Future<void> prepareStandbyAadWakePrewake() async {
    if (!_deviceStandbyActive || !_deviceStandbyConfirmed) {
      return;
    }
    _standbyAadWakeImminent = true;
    _standbyAadVoiceWake = true;
    _log.info('[VAS] AAD wake accepted — arming LC3 passthrough');
    await _ensureStandbyPrewakeDecode();
  }

  /// Set when Lua prints mic-restarted (before keepalive).
  void markDeviceMicRestartedForStandby({int attempts = 1}) {
    _deviceMicRestartedWhileStandby = true;
    ref
        .read(standbyWakeRecorderProvider.notifier)
        .noteMicRestarted(attempts: attempts);
  }

  /// AAD / mic-driven wake: arm LC3 prewake before keepalive completes phone wake.
  Future<void> onStandbyWakeupSourceMicrophone() async {
    if (!_deviceStandbyConfirmed) {
      return;
    }
    ref
        .read(standbyWakeRecorderProvider.notifier)
        .noteWakeupSource('microphone');
    _standbyAadVoiceWake = true;
    _log.info('[VAS] Standby AAD/microphone wake — arming LC3 passthrough');
    await _ensureStandbyPrewakeDecode();
  }

  /// Arm LC3 prewake decode when Lua restarts the mic after standby.
  Future<void> onDeviceMicRestartedAfterStandby() async {
    if (!_deviceStandbyActive &&
        !_deviceMicRestartedWhileStandby &&
        !_standbyAadWakeImminent) {
      return;
    }
    _log.info(
      '[VAS] Device mic restarted after standby — arming LC3 passthrough',
    );
    await _ensureStandbyPrewakeDecode();
  }

  void _flushStandbyPendingToDecoder(Lc3DecoderNotifier decoder) {
    if (_standbyAudioPending.isEmpty) {
      return;
    }
    final pending = List<Uint8List>.from(_standbyAudioPending);
    _standbyAudioPending.clear();
    for (final bytes in pending) {
      decoder.sendBytes(bytes.toList());
    }
  }

  Future<void> _ensureStandbyPrewakeDecode() {
    if (!_deviceStandbyActive &&
        !_deviceMicRestartedWhileStandby &&
        !_deviceStandbyConfirmed &&
        !_standbyAadWakeImminent) {
      return Future<void>.value();
    }
    if (_standbyPrewakeDecode && _lc3DecoderSub != null) {
      if (kMicUsesLc3) {
        _flushStandbyPendingToDecoder(
          ref.read(lc3DecoderNotifierProvider.notifier),
        );
      }
      return Future<void>.value();
    }
    if (_standbyPrewakeSetupFuture != null) {
      return _standbyPrewakeSetupFuture!;
    }
    _standbyPrewakeDecode = true;
    _standbyPrewakeSetupFuture = _runStandbyPrewakeSetup();
    return _standbyPrewakeSetupFuture!;
  }

  Future<void> _runStandbyPrewakeSetup() async {
    _log.info('[VAS] Standby wake — LC3 decode before keepalive');
    try {
      if (!kMicUsesLc3) {
        return;
      }
      final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
      await decoder.ensureReady();
      if (_lc3DecoderSub == null) {
        decoder.clearBuffer();
        await decoder.resetDecoderAsync();
        await _attachLc3DecoderListener();
      }
      _flushStandbyPendingToDecoder(decoder);
    } finally {
      _standbyPrewakeSetupFuture = null;
      _beginStandbyWakePassthrough();
    }
  }

  Future<void> _feedStandbyWakeAudio(Uint8List bytes) async {
    if (!_deviceStandbyConfirmed &&
        !_deviceMicRestartedWhileStandby &&
        !_standbyAadWakeImminent) {
      return;
    }
    final prev = _standbyWakeFeedChain;
    final task = (prev ?? Future<void>.value()).then((_) async {
      await _ensureStandbyPrewakeDecode();
      if (kMicUsesLc3) {
        ref.read(lc3DecoderNotifierProvider.notifier).sendBytes(bytes.toList());
      } else {
        _onMicPcmChunk(bytes);
      }
    });
    _standbyWakeFeedChain = task;
    await task;
  }

  /// Drop BLE packets buffered during standby entry (stale pre-standby audio).
  void discardStandbyPendingAudio() {
    final dropped = _standbyAudioPending.length;
    _standbyAudioPending.clear();
    if (dropped > 0) {
      _log.fine('[VAS] Discarded $dropped standby pending packet(s)');
    }
  }

  bool _isStandbyAadWwGraceActive() {
    final graceUntil = _postStandbyWwGraceUntil;
    return graceUntil != null && DateTime.now().isBefore(graceUntil);
  }

  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  void _noteStandbyWwWindowResult({required bool detected}) {
    final threshold = _effectiveWakeWordThreshold();
    ref
        .read(standbyWakeRecorderProvider.notifier)
        .noteWwWindowResult(
          peakProbability: _wwPeakProbThisWindow,
          threshold: threshold,
          detected: detected,
        );
    if (!detected) {
      final route = _isGlasslessVasSession ? 'phone' : 'halo';
      _log.info(
        '[VAS] WW window closed — NOT detected '
        '(peak=${_wwPeakProbThisWindow.toStringAsFixed(3)}, '
        'threshold=${threshold.toStringAsFixed(2)}, '
        'prefill=$_wwPrefillSamplesAtOnset, '
        'chunks=$_wwChunksScoredThisWindow, '
        'route=$route, '
        'needed ${(threshold - _wwPeakProbThisWindow).clamp(0.0, 1.0).toStringAsFixed(3)} more)',
      );
      // Only a truly empty window is a false AAD trigger. A speech-like peak
      // means the user is trying to wake Noa (first phrase clipped by mic
      // start) — stay awake so the next "Hey Noa" scores on the live path
      // instead of looping AAD wake → re-standby.
      if (_standbyAadVoiceWake &&
          _isStandbyAadWwGraceActive() &&
          _wwPeakProbThisWindow < StandbyConfig.aadWwEmptyAbortMaxPeak) {
        // False AAD trigger: nothing to stay awake for. Container read —
        // no Riverpod edge onto the standby coordinator (see operations
        // mixin `_standbyCoordinator`).
        unawaited(
          ref.container
              .read(standbyCoordinatorProvider.notifier)
              .reenterStandbyAfterAadWakeWithoutWakeWord(),
        );
      }
    }
  }

  void _prepareForStandbyWakeResume() {
    _resetWakeWordThresholdState();
    _setSpeechOnsetConfirmed(false);
    _speechFrameCount = 0;
    _onsetGapFrames = 0;
    _silenceFrameCount = 0;
    _idleSilenceFrameCount = 0;
    // Same idle listening path as [start]: VAD first, then WW after onset.
    _inWakeWordPhase = true;
    _vadBuffer.clear();
    _wwBuffer.clear();
    _wwStartedAt = null;
    _wwThresholdAtOnset = null;
    if (state.phase != VoiceActivityPhase.listening) {
      state = state.copyWith(phase: VoiceActivityPhase.listening);
    }
  }

  /// Re-attach BLE/LC3 after overlay or standby if subscriptions were dropped.
  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  Future<void> _ensureListeningAudioPipeline({BrilliantDevice? device}) async {
    if (!state.isActive) {
      return;
    }
    if (_deviceStandbyActive || _deviceStandbyConfirmed) {
      return;
    }
    final dev = device ?? ref.read(connectedBluetoothDeviceProvider);
    if (dev == null) {
      return;
    }
    if (kMicUsesLc3) {
      if (_lc3DecoderSub == null) {
        final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
        await decoder.ensureReady();
        await _attachLc3DecoderListener();
        _log.info('[VAS] Re-attached LC3 decoder listener');
      }
    }
    if (_audioSub == null) {
      await _teardownBleAudioListener();
      _rxAudio = RxAudio(streaming: true);
      await _attachBleAudioListener(dev);
      _log.info('[VAS] Re-attached BLE audio listener');
    }
  }

  /// Restore LC3 pipeline if standby entry failed after [pauseForDeviceStandby].
  Future<void> cancelDeviceStandbyPause() async {
    if (!_deviceStandbyActive) {
      resumeInference();
      return;
    }
    _setDeviceStandbyActive(false);
    _deviceStandbyConfirmed = false;
    _standbyPrewakeDecode = false;
    _deviceMicRestartedWhileStandby = false;
    _standbyAadWakeImminent = false;
    _standbyWakePassthrough = false;
    _resetStandbyPrewakeBlePacketCount(reason: 'cancel_device_standby_pause');
    _standbyPrewakeSetupFuture = null;
    _standbyWakeFeedChain = null;
    _standbyAudioPending.clear();
    final dev = ref.read(connectedBluetoothDeviceProvider);
    if (dev != null) {
      if (kMicUsesLc3) {
        await _attachLc3DecoderListener();
      }
      await _teardownBleAudioListener();
      _rxAudio = RxAudio(streaming: true);
      await _attachBleAudioListener(dev);
    }
    resumeInference(force: true);
    _log.info('[VAS] Device standby pause cancelled — LC3 pipeline restored');
    ref.read(standbyWakeRecorderProvider.notifier).cancelStandbySession();
    scheduleCapturingListeningGuard(reason: 'standby_pause_cancelled');
  }

  Future<void> _attachLc3DecoderListener() async {
    if (_lc3AttachInFlight != null) {
      await _lc3AttachInFlight;
      return;
    }
    _lc3AttachInFlight = _attachLc3DecoderListenerImpl();
    try {
      await _lc3AttachInFlight;
    } finally {
      _lc3AttachInFlight = null;
    }
  }

  Future<void> _attachLc3DecoderListenerImpl() async {
    await _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;
    if (!kMicUsesLc3) {
      return;
    }
    final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
    await decoder.ensureReady();
    final stream = decoder.outputStream;
    if (stream != null) {
      _lc3DecoderSub = stream.listen(_onMicPcmChunk);
    }
  }

  /// Tears down the live BLE audio listener + [RxAudio] in the correct order.
  ///
  /// [RxAudio.detach] only closes its broadcast controller — it does NOT cancel
  /// the internal `dataResponse` subscription. That upstream BLE subscription is
  /// only cancelled by the controller's `onCancel`, which fires when we cancel
  /// our listener while the controller is still open. If `detach()` runs first,
  /// the controller closes but the upstream subscription leaks and keeps calling
  /// `controller.add()` on a closed controller for every incoming packet — the
  /// "Bad state: Cannot add new events after calling close" flood.
  ///
  /// Always cancel the listener BEFORE detaching, then drop the [RxAudio] so any
  /// re-attach path builds a fresh instance (a detached controller cannot be
  /// listened to again).
  Future<void> _teardownBleAudioListener() async {
    await _audioSub?.cancel();
    _audioSub = null;
    _rxAudio?.detach();
    _rxAudio = null;
  }

  Future<void> _attachBleAudioListener(BrilliantDevice device) async {
    _rxAudio ??= RxAudio(streaming: true);
    await _audioSub?.cancel();
    _audioSub = null;
    _audioSub = _rxAudio!
        .attach(device.dataResponse)
        .listen(
          _onRawBleAudio,
          onError: (Object e) => _log.warning('[VAS] Audio stream error: $e'),
        );
  }

  void _onRawBleAudio(Uint8List bytes) {
    if (_deviceStandbyActive) {
      if (bytes.isEmpty) {
        return;
      }
      // Mic is off during sleep — any LC3 after standby confirm is wake audio.
      if (_deviceStandbyConfirmed &&
          !_standbyAadWakeImminent &&
          !_deviceMicRestartedWhileStandby) {
        _standbyAadWakeImminent = true;
        unawaited(_ensureStandbyPrewakeDecode());
      }
      if (_deviceStandbyConfirmed ||
          _deviceMicRestartedWhileStandby ||
          _standbyAadWakeImminent) {
        _standbyPrewakeBlePackets++;
        unawaited(_feedStandbyWakeAudio(bytes));
      } else {
        _standbyAudioPending.add(bytes);
        while (_standbyAudioPending.length > _standbyAudioPendingMax) {
          _standbyAudioPending.removeAt(0);
        }
      }
      return;
    }
    if (kMicUsesLc3) {
      ref.read(lc3DecoderNotifierProvider.notifier).sendBytes(bytes.toList());
    } else {
      _onMicPcmChunk(bytes);
    }
  }

  /// Called from [LiveKitController] after overlay mic cycle so VAD/WW and
  /// BLE/LC3 are live even when overlay end skipped a full pipeline reset.
  Future<void> resumeListeningAfterOverlayExit() async {
    _ttsPlayedDuringOverlay = false;
    await ensureCapturingListening(reason: 'lk_overlay_exit');
  }

  /// Arms a one-shot 2 s watchdog after an overlay exit.
  ///
  /// If the pipeline is still deaf when it fires — `_inferSuspended` stuck
  /// without a TTS reason, or the mic gate still muted while the agent is not
  /// speaking — it force-recovers instead of leaving the user without input.
  /// Skipped when a new overlay or standby legitimately owns the pipeline.
  void armPostOverlayMicWatchdog() {
    if (!VasCapability.isSupported()) {
      return;
    }
    _postOverlayMicWatchdogTimer?.cancel();
    _postOverlayMicWatchdogTimer = Timer(_postOverlayMicWatchdogDelay, () {
      _postOverlayMicWatchdogTimer = null;
      if (!ref.mounted) {
        return;
      }
      _runPostOverlayMicWatchdog();
    });
  }

  void _runPostOverlayMicWatchdog() {
    if (ref.read(appOverlayManagerProvider)) {
      return; // A new overlay owns the pipeline — suspend is legitimate.
    }
    if (_isStandbyActiveBlockingListening()) {
      return;
    }
    final lk = ref.read(liveKitControllerProvider);
    if (lk.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (state.phase == VoiceActivityPhase.inactive ||
        state.phase == VoiceActivityPhase.loading ||
        state.phase == VoiceActivityPhase.error) {
      return;
    }

    if (_inferSuspended && !_inferSuspendedForTts) {
      _log.warning(
        '[VAS] Mic watchdog: _inferSuspended stuck after overlay exit — '
        'force-resuming inference',
      );
      resumeInference(force: true);
      unawaited(ensureCapturingListening(reason: 'mic_watchdog'));
    }

    final micMuting = ref.read(micMutingServiceProvider.notifier);
    final coordPhase = ref.read(conversationCoordinatorProvider);
    if (micMuting.isMuted && coordPhase != ConversationPhase.agentSpeaking) {
      _log.warning(
        '[VAS] Mic watchdog: mic gate stuck after overlay exit — force-opening',
      );
      micMuting.forceOpenForVoiceResume(reason: 'mic_watchdog');
    }
  }

  /// Soft reset called by LiveKit when ALL overlays end.
  ///
  /// Models stay loaded and warm; only the RNN hidden state is reset via
  /// `reset_state: true` on the next inference call.
  ///
  /// Previously this method performed a full model invalidation + reload
  /// cycle, but that left the VAD in a degraded cold-start state where
  /// mid-word frames scored p=0.39-0.45 (below the 0.5 threshold),
  /// preventing onset confirmation and WW mode from ever being entered.
}
