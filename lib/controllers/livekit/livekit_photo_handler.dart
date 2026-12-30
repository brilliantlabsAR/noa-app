part of '../livekit_controller.dart';

// =============================================================================
// Photo Handler — periodic image capture, sending, in-memory dev preview.
// =============================================================================

mixin _LiveKitPhotoHandler on _$LiveKitController {
  // ── Fields owned by this mixin ─────────────────────────────────────────────
  RxPhoto? _rxPhoto;
  // ignore: unused_field
  RxAudio? _rxAudio;
  StreamSubscription? _photoSubscription;
  Timer? _photoTimer;

  /// One-shot first capture after a start; cancelled by a stop so a quick
  /// stop + start does not fire it for the earlier start.
  Timer? _photoFirstCaptureTimer;
  int? _photoTimerIntervalSeconds;
  bool _photoCaptureInFlight = false;
  DateTime? _photoCaptureStartedAt;

  /// Post-agent-speech hold so LC3 TX can drain before the next capture.
  DateTime? _photoSkipAfterSpeechUntil;

  /// Pending capture while voice/TX is hot (coalesce; do not drop).
  bool _pendingPhotoDue = false;
  bool _pendingPhotoForce = false;

  /// Last block reason for Dev Tools (even when not pending).
  String? _lastPhotoDeferReason;
  DateTime? _lastPhotoRequestAt;

  /// When the last JPEG arrived from the device; tells the `request_photo`
  /// RPC whether its capture really produced an image.
  DateTime? _lastJpegReceivedAt;
  DateTime? _lastPhotoBlockLogAt;
  String? _lastPhotoBlockLogged;

  final StreamController<Uint8List> _lastPhotoBytesController =
      StreamController<Uint8List>.broadcast();

  Stream<Uint8List> get lastPhotoBytes => _lastPhotoBytesController.stream;

  /// Latest JPEG for Dev Tools (stream alone misses late subscribers).
  Uint8List? _lastPhotoBytesSnapshot;
  Uint8List? get lastPhotoBytesSnapshot => _lastPhotoBytesSnapshot;

  /// Dev Tools: real capture pipeline status (not "Queued…").
  String get photoCaptureDebugLabel {
    if (!state.photosEnabled) {
      return 'Off';
    }
    if (!state.isPhotoTimerRunning) {
      return 'Timer not running';
    }
    if (_photoCaptureInFlight) {
      return 'Capturing…';
    }
    final live = _currentPhotoDeferReason();
    if (live != null) {
      if (_pendingPhotoDue || _pendingPhotoForce) {
        return 'Pending · $live';
      }
      return 'Blocked · $live';
    }
    if (_pendingPhotoDue || _pendingPhotoForce) {
      return 'Pending · retrying';
    }
    if (_lastPhotoRequestAt != null) {
      final ago = DateTime.now().difference(_lastPhotoRequestAt!).inSeconds;
      return 'Armed · last shot ${ago}s ago · every ${activePhotoIntervalSeconds}s';
    }
    return 'Armed · capturing/conversing + wake-from-standby for interval '
        '(every ${activePhotoIntervalSeconds}s)';
  }

  /// True while a BLE JPEG capture is in progress (standby waits for this).
  ///
  /// Stale-aware: a capture whose JPEG never arrives used to hold the flag
  /// until the next shot, which blocked standby entry for minutes in the field.
  /// Every other reader already applies this timeout.
  bool get isPhotoCaptureInFlight => _isPhotoCaptureInFlightFresh;

  /// [_photoCaptureInFlight] that has not outlived
  /// [LiveKitConfig.photoCaptureInFlightTimeout].
  bool get _isPhotoCaptureInFlightFresh {
    if (!_photoCaptureInFlight) {
      return false;
    }
    final startedAt = _photoCaptureStartedAt;
    if (startedAt == null) {
      return false;
    }
    return DateTime.now().difference(startedAt) <
        LiveKitConfig.photoCaptureInFlightTimeout;
  }

  /// Live periodic interval for the current session phase (all devices).
  int get activePhotoIntervalSeconds {
    return LiveKitConfig.photoIntervalSecondsFor(state.sessionPhase);
  }

  bool get _isPhotoSessionFrame {
    return state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing;
  }

  bool get _isPhotoQuotaOrPlanBlocked {
    return isClientQuotaBlocked(quota: ref.read(quotaNotifierProvider));
  }

  // ── Abstract cross-mixin dependencies ─────────────────────────────────────
  Room? get _room;
  bool get _captureStopped;
  UserPrefs get _userPrefs;

  // ===========================================================================
  // Photo setup helpers
  // ===========================================================================

  // Called from other mixins through their abstract stubs.
  // ignore: unused_element
  RxPhoto _buildRxPhoto(BrilliantDevice device) {
    if (device.type == BrilliantDeviceType.frame) {
      return RxPhoto(
        quality: LiveKitConfig.frameQualityLevel,
        resolution: LiveKitConfig.frameResolution,
      );
    }
    return RxPhoto(
      quality: LiveKitConfig.haloQualityLevel,
      resolution: LiveKitConfig.haloResolution,
      upright: false,
    );
  }

  // ===========================================================================
  // Image capture lifecycle
  // ===========================================================================

  Future<void> _startPeriodicPhotoCapture(BrilliantDevice device) async {
    _log.info('[PHOTO] Starting image capture');

    _photoFirstCaptureTimer?.cancel();
    _photoFirstCaptureTimer = Timer(
      LiveKitConfig.photoFirstCaptureDelay,
      () async {
        _photoFirstCaptureTimer = null;
        if (!_captureStopped &&
            state.roomStatus == RoomConnectionStatus.connected &&
            (state.sessionPhase == SessionPhase.capturing ||
                state.sessionPhase == SessionPhase.conversing)) {
          if (_isPhotoQuotaOrPlanBlocked) {
            _notePhotoBlock('quota/plan blocked', forceLog: false);
            return;
          }
          if (_shouldDeferPhotoCapture()) {
            _pendingPhotoDue = true;
            _notePhotoBlock(
              _lastPhotoDeferReason ?? 'deferred on first capture',
              forceLog: true,
            );
            return;
          }
          await _captureAndDeliverPhoto(device);
        }
      },
    );

    _reschedulePhotoTimer();
    state = state.copyWith(isPhotoTimerRunning: true);

    if (ImageSceneGateCapability.isSupported &&
        VisionPipelineConfig.captionEnabled &&
        _userPrefs.sceneGateModelsWarmOnCapture) {
      // A note is open (rejoin mid-note): the scene gate loads CLIP/Gemma
      // lazily on the first frame after the note ends instead.
      if (ref.read(isNoteTakingActiveProvider)) {
        _log.info('[PHOTO] Scene-gate warm skipped — note open');
        return;
      }
      // The session load is still bringing a resident model up (the notes
      // model after TTS): let it go first, the SDK compiles one model at a
      // time. CLIP/Gemma load lazily on the first frame instead.
      // CLIP only: connect parked Gemma; the idle embed drain unparks it.
      if (VasModelLoadSequence.isResidentBackgroundStartActive) {
        _log.info('[PHOTO] Scene-gate warm skipped — resident model start');
        return;
      }
      unawaited(
        ref
            .read(imageSceneGateServiceProvider.notifier)
            .ensureModelsLoaded(includeGemma: false),
      );
    }
  }

  void _reschedulePhotoTimer() {
    _photoTimer?.cancel();
    final seconds = activePhotoIntervalSeconds;
    _photoTimerIntervalSeconds = seconds;
    _photoTimer = Timer.periodic(Duration(seconds: seconds), (timer) async {
      if (_captureStopped ||
          state.roomStatus != RoomConnectionStatus.connected) {
        timer.cancel();
        return;
      }
      if (state.device == null) {
        _notePhotoBlock('no device', forceLog: true);
        return;
      }
      try {
        if (ref
            .read(standbyCoordinatorProvider.notifier)
            .isPhotoStandbyCycleActive) {
          _notePhotoBlock('wake→capture→standby cycle', forceLog: false);
          return;
        }
      } catch (_) {}
      if (_pendingPhotoDue || _pendingPhotoForce) {
        await _flushPendingPhotoIfReady(reason: 'periodic_timer');
        return;
      }
      await _shootPhotoRespectingStandby(state.device!);
    });
  }

  /// Capturing 60s ↔ conversing 30s — restart the timer when the cadence changes.
  void _syncPhotoTimerToSessionPhase() {
    if (state.sessionPhase != SessionPhase.conversing &&
        _heldRawPhotos.isNotEmpty) {
      unawaited(_sendHeldRawPhotos());
    }
    if (!state.photosEnabled || !state.isPhotoTimerRunning) {
      return;
    }
    if (!_isPhotoSessionFrame) {
      return;
    }
    final seconds = activePhotoIntervalSeconds;
    if (_photoTimer != null && _photoTimerIntervalSeconds == seconds) {
      return;
    }
    _log.info('[PHOTO] Interval → ${seconds}s (${state.sessionPhase.name})');
    _reschedulePhotoTimer();
  }

  /// Interval / flush shoot: if Halo is in standby, briefly wake → capture →
  /// return to standby (unless the user starts a conversation).
  Future<void> _shootPhotoRespectingStandby(
    BrilliantDevice device, {
    bool force = false,
    bool allowDuringVoiceHold = false,
  }) async {
    if (_isPhotoQuotaOrPlanBlocked) {
      _notePhotoBlock('quota/plan blocked', forceLog: false);
      return;
    }

    if (shouldSkipPhotoCaptureForChargingHold(
      glassless: ref.read(glasslessModeNotifierProvider),
      isCharging: ref.read(deviceControllerProvider).isCharging,
      chargingSleepAsleep: ref.read(haloChargingSleepProvider).isAsleep,
    )) {
      _notePhotoBlock('halo charging hold', forceLog: false);
      return;
    }

    final standby = ref.read(standbyCoordinatorProvider.notifier);
    final wasStandby = standby.isInStandby;
    if (wasStandby) {
      _notePhotoBlock('waking from standby for capture', forceLog: true);
      final woke = await standby.wakeForPhotoCapture();
      if (!woke) {
        _pendingPhotoDue = true;
        _notePhotoBlock('standby wake busy', forceLog: true);
        return;
      }
    }

    try {
      if (!_isPhotoSessionFrame) {
        _notePhotoBlock(
          'session not active (${state.sessionPhase.name})',
          forceLog: true,
        );
        return;
      }
      if (!allowDuringVoiceHold && _shouldDeferPhotoCapture()) {
        _pendingPhotoDue = true;
        if (force) {
          _pendingPhotoForce = true;
        }
        _notePhotoBlock(
          _lastPhotoDeferReason ?? 'voice/TX hot',
          forceLog: false,
        );
        return;
      }
      await _captureAndDeliverPhoto(
        device,
        force: force,
        allowDuringVoiceHold: allowDuringVoiceHold,
      );
      await _waitForPhotoCaptureIdle();
    } finally {
      if (wasStandby) {
        await standby.reenterStandbyAfterPhotoCapture();
      }
    }
  }

  Future<void> _waitForPhotoCaptureIdle() async {
    final deadline = DateTime.now().add(
      LiveKitConfig.photoCaptureInFlightTimeout,
    );
    while (_photoCaptureInFlight && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    // Settle for JPEG callback / scene-gate handoff before re-standby.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  /// Human-readable why capture cannot fire now; null = clear to shoot.
  String? _currentPhotoDeferReason() {
    // Do not treat an in-progress wake→capture cycle as a shoot block —
    // that is the shoot itself. The periodic timer skips overlapping cycles.
    // Standby is not a hard block — interval / flush wakes briefly to shoot.
    if (!_isPhotoSessionFrame) {
      return 'session not active (${state.sessionPhase.name})';
    }
    if (_isPhotoQuotaOrPlanBlocked) {
      return 'quota/plan blocked';
    }
    // Camera will not leave power save until the glasses restart; every
    // request would only add another LOOP_ERROR.
    if (ref.read(haloWakeFaultProvider)) {
      return 'Halo wake fault (restart needed)';
    }
    // Hold capture while real LC3 speech frames are on the air — not during
    // thinking-arm or post-TTS underrun comfort pad, which are safe windows.
    if (HaloAudioTxBridge.isSpeechTransmitting) {
      return 'TTS TX active';
    }
    if (state.sessionPhase == SessionPhase.conversing) {
      if (ref.read(agentSpeakingProvider)) {
        return 'TTS playing';
      }
      final skipUntil = _photoSkipAfterSpeechUntil;
      if (skipUntil != null && DateTime.now().isBefore(skipUntil)) {
        return 'post-TTS drain';
      }
    }

    if (_isPhotoCaptureInFlightFresh) {
      return 'capture in flight';
    }

    if (!VisionPipelineConfig.captionEnabled || !VlmCapability.isSupported()) {
      return null;
    }

    // Never block capture for VLM warm/Ready — LiveKit still needs raw JPEGs.
    // Caption enqueue alone waits on VLM Ready (see capture listener).

    // A full deferred buffer never blocks capture — the buffer drops its
    // oldest frame and keeps the newest (CLIP already deduped the scene).
    final vlm = ref.read(visionLanguageServiceProvider.notifier);
    if (state.sessionPhase == SessionPhase.conversing &&
        ref.read(visionLanguageServiceProvider).status ==
            VisionLanguageStatus.captioning &&
        vlm.queueDepth >= 1) {
      return 'VLM captioning (queue ${vlm.queueDepth})';
    }

    return null;
  }

  void _notePhotoBlock(String reason, {required bool forceLog}) {
    _lastPhotoDeferReason = reason;
    final now = DateTime.now();
    final shouldLog =
        forceLog ||
        reason != _lastPhotoBlockLogged ||
        _lastPhotoBlockLogAt == null ||
        now.difference(_lastPhotoBlockLogAt!) >= const Duration(seconds: 8);
    if (!shouldLog) {
      return;
    }
    _lastPhotoBlockLogged = reason;
    _lastPhotoBlockLogAt = now;
    _log.info('[PHOTO] Skip — $reason');
  }

  /// Hold capture while TTS is playing (and briefly after, for BLE TX drain).
  /// User speech does not defer — interval shots still fire while talking.
  bool _shouldDeferPhotoCapture() {
    // Stale in-flight past timeout must not block forever.
    if (_photoCaptureInFlight) {
      final startedAt = _photoCaptureStartedAt;
      if (startedAt == null ||
          DateTime.now().difference(startedAt) >=
              LiveKitConfig.photoCaptureInFlightTimeout) {
        _clearPhotoCaptureInFlight();
      }
    }
    if (state.sessionPhase == SessionPhase.conversing &&
        ref.read(agentSpeakingProvider)) {
      _photoSkipAfterSpeechUntil = DateTime.now().add(
        const Duration(milliseconds: 500),
      );
      _notePhotoBlock('TTS playing', forceLog: false);
      return true;
    }
    final reason = _currentPhotoDeferReason();
    if (reason != null) {
      _notePhotoBlock(reason, forceLog: false);
      return true;
    }
    return false;
  }

  /// Runs a coalesced pending capture when voice/TX is clear.
  Future<void> _flushPendingPhotoIfReady({required String reason}) async {
    if (!_pendingPhotoDue && !_pendingPhotoForce) {
      return;
    }
    if (_captureStopped || state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    final device = state.device;
    if (device == null) {
      return;
    }
    final inStandby = ref.read(standbyCoordinatorProvider).isInStandby;
    // Standby is handled by wake→capture→standby — do not treat as a hard block.
    if (!inStandby && _shouldDeferPhotoCapture()) {
      _notePhotoBlock(
        _lastPhotoDeferReason ?? 'flush still blocked ($reason)',
        forceLog: false,
      );
      return;
    }
    final force = _pendingPhotoForce;
    _pendingPhotoDue = false;
    _pendingPhotoForce = false;
    _log.info('[PHOTO] Flushing pending capture ($reason) force=$force');
    await _shootPhotoRespectingStandby(
      device,
      force: force,
      allowDuringVoiceHold: false,
    );
  }

  /// Preempt in-flight capture when TTS starts; retry after playback/TX drain.
  void _holdPhotoForTts({required String reason}) {
    if (!_photoCaptureInFlight && !_pendingPhotoDue && !_pendingPhotoForce) {
      return;
    }
    _log.info('[PHOTO] Hold for TTS ($reason) — pending retry');
    _photoSubscription?.cancel();
    _photoSubscription = null;
    _clearPhotoCaptureInFlight();
    _pendingPhotoDue = true;
  }

  /// [keepVisionWarm]: capture should resume soon (LiveKit auto-rejoin), so
  /// CLIP stays loaded and Gemma parks instead of a full stop
  /// (see [ImageSceneGateService.unloadModels]).
  void _stopPeriodicPhotoCapture({bool keepVisionWarm = false}) {
    _photoSubscription?.cancel();
    _photoSubscription = null;
    _photoTimer?.cancel();
    _photoFirstCaptureTimer?.cancel();
    _photoFirstCaptureTimer = null;
    _photoTimerIntervalSeconds = null;
    _pendingPhotoDue = false;
    _pendingPhotoForce = false;
    _clearPhotoCaptureInFlight();
    // A real stop (session end, logout) must not carry held shots into the
    // next session; an auto-rejoin keeps them for after the conversation.
    if (!keepVisionWarm) {
      _heldRawPhotos.clear();
    }
    state = state.copyWith(isPhotoTimerRunning: false);

    if (VisionPipelineConfig.captionEnabled && VlmCapability.isSupported()) {
      final vlmNotifier = ref.read(visionLanguageServiceProvider.notifier);
      vlmNotifier.flushDeferredBuffer(force: true, reason: 'capture_stop');
      final queueEmpty = vlmNotifier.queueDepth == 0;
      unawaited(
        ref
            .read(modelRegistryProvider.notifier)
            .parkVlmIfIdle(captionQueueEmpty: queueEmpty),
      );
    }

    if (ImageSceneGateCapability.isSupported &&
        VisionPipelineConfig.captionEnabled &&
        _userPrefs.sceneGateModelsWarmOnCapture) {
      final gate = ref.read(imageSceneGateServiceProvider.notifier);
      unawaited(gate.unloadModels(keepWarm: keepVisionWarm));
      gate.resetSceneGateAndPublishHeldCaptions();
    }
  }

  void _clearPhotoCaptureInFlight() {
    _photoCaptureInFlight = false;
    _photoCaptureStartedAt = null;
  }

  void _markPhotoCaptureInFlight() {
    _photoCaptureInFlight = true;
    _photoCaptureStartedAt = DateTime.now();
  }

  Future<void> _captureAndDeliverPhoto(
    BrilliantDevice device, {
    bool force = false,
    bool allowDuringVoiceHold = false,
  }) async {
    if (state.roomStatus != RoomConnectionStatus.connected) {
      _log.fine('[PHOTO] Skipping capture — room not connected');
      return;
    }

    if (_isPhotoQuotaOrPlanBlocked) {
      _notePhotoBlock('quota/plan blocked', forceLog: false);
      return;
    }

    if (!allowDuringVoiceHold && _shouldDeferPhotoCapture()) {
      _pendingPhotoDue = true;
      if (force) {
        _pendingPhotoForce = true;
      }
      _notePhotoBlock(_lastPhotoDeferReason ?? 'voice/TX', forceLog: true);
      _log.info(
        '[PHOTO] Capture deferred — pending=true force=$force '
        'reason=${_lastPhotoDeferReason ?? "unknown"}',
      );
      return;
    }

    if (!force && _photoCaptureInFlight) {
      final startedAt = _photoCaptureStartedAt;
      if (startedAt != null &&
          DateTime.now().difference(startedAt) <
              LiveKitConfig.photoCaptureInFlightTimeout) {
        _log.info('[PHOTO] Skipping — capture in progress');
        return;
      }
      _clearPhotoCaptureInFlight();
    }

    _log.info('[PHOTO] Requesting capture');
    _markPhotoCaptureInFlight();
    _lastPhotoRequestAt = DateTime.now();
    _lastPhotoDeferReason = null;

    final isFrame = device.type == BrilliantDeviceType.frame;
    final resolution = isFrame
        ? LiveKitConfig.frameResolution
        : LiveKitConfig.haloResolution;
    final quality = isFrame
        ? LiveKitConfig.frameQualityLevel
        : LiveKitConfig.haloQualityLevel;
    final qualityIndex = isFrame
        ? LiveKitConfig.frameQualityIndex
        : LiveKitConfig.haloQualityIndex;

    _rxPhoto = RxPhoto(
      quality: quality,
      resolution: resolution,
      upright: isFrame,
      isRaw: false,
    );

    // Cancel old subscription before starting new one to avoid leaking
    _photoSubscription?.cancel();
    _photoSubscription = null;

    final captureTimestamp = DateTime.now();
    final deviceLabel = _deviceLabelFor(device);

    _photoSubscription = _rxPhoto!.attach(device.dataResponse).listen((
      jpegBytes,
    ) async {
      _clearPhotoCaptureInFlight();
      _lastJpegReceivedAt = DateTime.now();
      _publishLastCapture(jpegBytes);

      ref
          .read(vlmFrameLatencyTrackerProvider.notifier)
          .startFrame(
            captureAt: captureTimestamp,
            device: deviceLabel,
            jpegBytes: jpegBytes.length,
          );

      if (_isPhotoQuotaOrPlanBlocked) {
        _log.info('[PHOTO] Skipping send/caption — quota/plan blocked');
        ref
            .read(vlmFrameLatencyTrackerProvider.notifier)
            .recordOutcome(
              captureAt: captureTimestamp,
              outcome: VlmFrameOutcome.dropped,
              note: 'daily limit reached or not in the plan',
            );
        return;
      }

      final useOnDeviceVlm =
          (state.voiceSessionMode == VoiceSessionMode.fullOnDevice ||
              VlmCapability.runsWithOwnKey) &&
          VlmCapability.isSupported(device) &&
          VisionPipelineConfig.captionEnabled;

      // Raw JPEG (`user_image`) answers the agent's `request_photo` (force).
      // A periodic shot on a phone that captions on device stays here once
      // the agent confirmed captioning — the caption + embedding are sent.
      final keepRawOnPhone = ImageCaptioningRpcPolicy.keepRawOnPhone(
        agentRequested: force,
        captionsOnDevice: useOnDeviceVlm,
        agentConfirmedCaptioning: ref
            .read(agentRpcClientProvider.notifier)
            .isImageCaptioningConfirmed,
      );
      if (keepRawOnPhone) {
        _log.fine('[PHOTO] Periodic shot kept on phone — caption only');
      } else if (!force && state.sessionPhase == SessionPhase.conversing) {
        // Noa sees a photo mid-conversation only when it asks (request_photo),
        // on every phone. A periodic raw shot (hybrid, or before the agent
        // confirms captioning) waits here and goes up once the talk ends.
        _holdRawPhotoUntilConversationEnds(jpegBytes, captureTimestamp);
      } else {
        await _uploadRawJpeg(jpegBytes, captureTimestamp: captureTimestamp);
        ref
            .read(vlmFrameLatencyTrackerProvider.notifier)
            .recordRawSent(captureTimestamp);
      }

      if (!useOnDeviceVlm) {
        return;
      }

      final vlmReady =
          ref.read(modelRegistryProvider)[ModelId.vlm]?.isReady ?? false;
      if (!vlmReady || VasModelLoadSequence.isVlmNpuWarmPending) {
        _log.info(
          '[PHOTO] Caption deferred '
          '(warmPending=${VasModelLoadSequence.isVlmNpuWarmPending} '
          'vlmReady=$vlmReady)',
        );
        return;
      }

      final vlmService = ref.read(visionLanguageServiceProvider.notifier);

      final sceneGate = ref.read(imageSceneGateServiceProvider.notifier);
      final voiceTurnActive = vlmService.isCaptionBlockedByVoice();

      // MobileCLIP runs on EVERY shot — including mid-conversation. It is a
      // small resident model (never touches Whisper), so duplicate scenes
      // are dropped before they can fill the buffer. Not loaded yet: its
      // start is a 7–12 s load under a live turn or note, so hold the frame
      // (unscored) and let CLIP start at the next idle frame instead.
      if (VisionPipelineConfig.sceneGateEnabled &&
          voiceTurnActive &&
          !sceneGate.isClipLoaded) {
        _log.info('[PHOTO] CLIP not loaded during voice turn — frame held');
        vlmService.bufferFrame(
          jpegBytes,
          captureTimestamp,
          deviceLabel: deviceLabel,
        );
        return;
      }

      if (VisionPipelineConfig.sceneGateEnabled) {
        final gateResult = await sceneGate.runClipSceneGate(
          jpegBytes,
          captureTimestamp: captureTimestamp,
          vlmQueueDepth: vlmService.queueDepth,
        );
        if (!gateResult.trigger) {
          return;
        }
      }

      if (vlmService.isCaptionBlockedByVoice()) {
        // Conversation / TTS / STT owns the NPU — CLIP already decided this
        // scene should caption. Hold until capturing idle (Say Hey Noa).
        vlmService.bufferFrame(
          jpegBytes,
          captureTimestamp,
          deviceLabel: deviceLabel,
        );
        return;
      }

      vlmService.enqueue(jpegBytes, captureTimestamp, deviceLabel: deviceLabel);
    });

    try {
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .triggerCapture(
            device,
            resolution: resolution,
            qualityIndex: qualityIndex,
            force: force || allowDuringVoiceHold,
          );
      if (!sent) {
        // Interval capture yielded to Halo Audio TX: no JPEG is coming, so
        // free the slot now and take the shot once voice ends (flushed on
        // agent-speaking end / phase change) instead of losing it.
        _log.info('[PHOTO] Capture skipped by bus (Audio TX) — retry after');
        _clearPhotoCaptureInFlight();
        _pendingPhotoDue = true;
      }
    } catch (e) {
      _clearPhotoCaptureInFlight();
      rethrow;
    }
  }

  bool _isValidJpeg(Uint8List jpegBytes) {
    if (jpegBytes.length < 1024) {
      return false;
    }
    if (jpegBytes.length < 3) {
      return false;
    }
    return jpegBytes[0] == 0xFF && jpegBytes[1] == 0xD8 && jpegBytes[2] == 0xFF;
  }

  /// Periodic raw shots taken during a conversation, oldest first.
  final List<({Uint8List jpeg, DateTime capturedAt})> _heldRawPhotos = [];

  /// Same cap as the on-device caption buffer; oldest dropped first.
  static const int _maxHeldRawPhotos = 40;

  void _holdRawPhotoUntilConversationEnds(
    Uint8List jpegBytes,
    DateTime capturedAt,
  ) {
    if (_heldRawPhotos.length >= _maxHeldRawPhotos) {
      _heldRawPhotos.removeAt(0);
    }
    _heldRawPhotos.add((jpeg: jpegBytes, capturedAt: capturedAt));
    _log.fine(
      '[PHOTO] Periodic raw shot held until the conversation ends '
      '(${_heldRawPhotos.length} held)',
    );
  }

  /// Sends the shots held during a conversation, each with its own capture
  /// time. Photos switched off meanwhile: they are dropped, never sent.
  Future<void> _sendHeldRawPhotos() async {
    final held = List.of(_heldRawPhotos);
    _heldRawPhotos.clear();
    if (!state.photosEnabled) {
      _log.info('[PHOTO] Photos off — dropped ${held.length} held shot(s)');
      return;
    }
    _log.info(
      '[PHOTO] Conversation ended — sending ${held.length} held shot(s)',
    );
    for (final shot in held) {
      await _uploadRawJpeg(shot.jpeg, captureTimestamp: shot.capturedAt);
      ref
          .read(vlmFrameLatencyTrackerProvider.notifier)
          .recordRawSent(shot.capturedAt);
    }
  }

  Future<void> _uploadRawJpeg(
    Uint8List jpegBytes, {
    DateTime? captureTimestamp,
  }) async {
    if (state.sessionPhase != SessionPhase.capturing &&
        state.sessionPhase != SessionPhase.conversing) {
      return;
    }

    if (state.roomStatus != RoomConnectionStatus.connected) {
      _log.fine('[PHOTO] Skipping send — room not connected');
      return;
    }

    if (!_isValidJpeg(jpegBytes)) {
      _log.warning('[PHOTO] Skipping invalid JPEG (${jpegBytes.length} bytes)');
      return;
    }

    // Only the agent receives the user's photos, never another participant.
    final room = _room;
    final agents = room == null
        ? const <String>[]
        : liveKitAgentIdentities(room);
    if (agents.isEmpty) {
      _log.fine('[PHOTO] Skipping send — no agent in the room');
      return;
    }

    final capturedAt = captureTimestamp ?? DateTime.now();
    _log.info('[PHOTO] Sending image (${jpegBytes.length} bytes)');
    try {
      final writer = await room?.localParticipant?.streamBytes(
        StreamBytesOptions(
          topic: LiveKitConfig.imageTopic,
          destinationIdentities: agents,
          totalSize: jpegBytes.length,
          mimeType: 'image/jpeg',
          attributes: {
            LiveKitAgentConstants.userImageCaptureTsMsAttr: capturedAt
                .millisecondsSinceEpoch
                .toString(),
          },
        ),
      );
      if (writer != null) {
        await writer.write(jpegBytes);
        await writer.close();
        state = state.copyWith(
          imageBytesSent: state.imageBytesSent + jpegBytes.length,
        );
      }
    } catch (error) {
      _log.warning('[PHOTO] Send error: $error');
    }
  }

  String _deviceLabelFor(BrilliantDevice device) {
    switch (device.type) {
      case BrilliantDeviceType.halo:
        return 'halo';
      case BrilliantDeviceType.frame:
        return 'frame';
      default:
        return 'phone';
    }
  }

  // ===========================================================================
  // In-memory preview (Developer Tools — last capture only)
  // ===========================================================================

  void _publishLastCapture(Uint8List jpegBytes) {
    _lastPhotoBytesSnapshot = jpegBytes;
    try {
      _lastPhotoBytesController.add(jpegBytes);
    } catch (_) {
      _log.warning('[PHOTO] Failed to publish last capture to stream');
    }
    _log.fine('[PHOTO] Last capture updated (${jpegBytes.length} bytes)');
  }
}
