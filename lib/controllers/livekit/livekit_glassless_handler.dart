part of '../livekit_controller.dart';

// =============================================================================
// Phone-mode handler — LiveKit sessions using the phone microphone.
//
//   • initializeGlassless()  — joins LiveKit with device: null
//   • _phoneMicService        — PhoneMicService instance
//   • _phoneMicSub            — StreamSubscription for phone mic PCM
//   • _startPhoneMicStreaming / _stopPhoneMicStreaming
// =============================================================================

mixin _LiveKitGlasslessHandler on _$LiveKitController {
  // ── Fields ──────────────────────────────────────────────────────────────────
  final PhoneMicService _phoneMicService = PhoneMicService();
  StreamSubscription<Uint8List>? _phoneMicSub;

  /// Fan-out of the live phone mic, so other readers can share it.
  Stream<Uint8List>? _phoneMicBroadcast;

  /// The phone mic PCM (16 kHz / 16-bit / mono) while Phone mode is streaming
  /// it, else null. A mini-app Record Audio step listens here instead of
  /// opening a second recorder on the same mic.
  Stream<Uint8List>? get livePhoneMicPcm =>
      _phoneMicSub != null && _phoneMicService.isActive
      ? _phoneMicBroadcast
      : null;

  /// Serializes start/stop so VAS_LOAD + enroll resume cannot thrash the mic.
  Future<void> _phoneMicOpTail = Future<void>.value();

  /// Bumped on every start/stop so stale stream onDone handlers cannot restart.
  int _phoneMicGeneration = 0;

  /// True while [AudioFocusRecovery] is suppressed for active phone-mic capture.
  /// LiveKit recover/yield must not steal AudioRecord focus (pause death spiral).
  bool _phoneMicFocusSuppressHeld = false;

  // ── Abstract cross-mixin dependencies ───────────────────────────────────────
  // Session strategy (owned by LiveKitController).
  set _boundSessionBehavior(VoiceSessionBehavior? v);

  // Methods owned by _LiveKitChatHandler
  Future<void> _resendPendingChatIfAny({required String reason});

  // Fields and methods from _LiveKitRoomManager
  _JoinPhase get _joinPhase;
  set _joinPhase(_JoinPhase v);
  Future<void> _fullSessionReset({
    // ignore: unused_element_parameter
    bool unloadModels = true,
  });
  Room? get _room;
  set _room(Room? v);
  Room _buildFreshRoom();
  Future<ConnectionDetails> _getConnectionDetailsWithRetry();
  Future<void> _joinRoom(
    ConnectionDetails details, {
    bool phaseAlreadyClaimed = false,
  });
  Future<void> _handleConnectionError(
    String ctx,
    Object error,
    BrilliantDevice? device, {
    // ignore: unused_element_parameter
    bool isRecoverable = false,
  });

  // Fields and methods from _LiveKitRoomManager (state helpers)
  Future<void> _forceConnectivityCheck();
  void _loadPersistedPhotoPrefs();
  bool _isSessionGenCurrent(int gen);
  void _drainPendingGlasslessInit();
  Future<void> recoverOrphanedJoinState();
  int get _sessionGeneration;
  set _pendingGlasslessInit(bool v);
  bool get _askingBeforeVoice;
  set _askingBeforeVoice(bool v);
  int? get _joinClaimGen;
  set _joinClaimGen(int? v);
  set _joinClaimedAt(DateTime? v);

  // Fields from _LiveKitErrorHandler
  set _consecutiveApiErrors(int v);
  set _lastApiError(DateTime? v);

  // Fields from _LiveKitAudioHandler
  bool get _captureSessionStarted;
  set _captureSessionStarted(bool value);

  // Methods from _LiveKitAudioHandler
  void _uplinkMicPcm(Uint8List data);
  Future<void> _attachAgentAudioDownlink();
  void _scheduleVasListeningAgentConfig({
    BrilliantDevice? device,
    Duration initialDelay = const Duration(milliseconds: 500),
  });

  // Methods from VoiceActivityService (accessed via ref in implementation)
  @override
  Ref get ref;

  // ===========================================================================
  // Public API
  // ===========================================================================

  /// Initializes a LiveKit session without any connected glasses device.
  ///
  /// The phone's built-in microphone is captured and published on the
  /// `user_audio` LiveKit data channel — identical byte format to Halo BLE
  /// audio after LC3 decoding. The backend cannot tell the difference.
  ///
  /// All BLE/display calls remain no-ops because [state.device] stays null.
  Future<void> initializeGlassless() async {
    if (_askingBeforeVoice) {
      // The start in flight is waiting for the user's answer; it goes on
      // by itself (a replay later would restart the session it joins).
      _log.info('[GLASSLESS] initializeGlassless() skipped: waiting for user');
      // Trying again after "Turn off" checks power saving and asks again.
      LowPowerVoiceHold.nudge();
      return;
    }
    // Clear orphaned joining/leaving left by aborted inits (Start haptic-only bug).
    await recoverOrphanedJoinState();

    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      _pendingGlasslessInit = true;
      _log.info(
        '[GLASSLESS] initializeGlassless() deferred: join/leave in progress',
      );
      return;
    }

    _pendingGlasslessInit = false;
    await _fullSessionReset();
    final myGen = _sessionGeneration;

    // Claim join phase before any await so concurrent inits cannot race.
    _joinPhase = _JoinPhase.joining;
    _joinClaimGen = myGen;
    _joinClaimedAt = DateTime.now();

    // device: null — all VasCapability + BLE guards skip automatically.
    // Phone mode still resolves a session mode (hybrid keeps local wake word).
    // Await the startup probe so Android resolves hybrid vs full from real
    // speech-tier results (the probe often finishes after join otherwise).
    try {
      await OnDeviceAiCapability.startupProbe().timeout(
        const Duration(seconds: 6),
      );
    } catch (e) {
      _log.warning('[GLASSLESS] startup capability probe: $e');
    }
    // The saved key decides realtime; wait for its read (it is quick and
    // cached) so a first session does not start as text-only by mistake.
    var realtime = false;
    try {
      final kind = await ref
          .read(savedRealtimeVoiceKeyKindProvider.future)
          .timeout(const Duration(seconds: 2));
      realtime =
          kind == RealtimeVoiceProviderKeyKind.openAi ||
          kind == RealtimeVoiceProviderKeyKind.gemini;
    } catch (e) {
      _log.fine('[GLASSLESS] BYOK key kind read: $e');
    }
    // Every capability gate (uplink, playback, output mode, models) follows.
    VasCapability.setRealtimeAgentSession(realtime);
    // No room for the on-device voice models: ask, then cloud voice this
    // session. Power saving on with on-device voice: ask before starting.
    // Either may wait for the user; the join claimed above is not orphaned.
    _askingBeforeVoice = true;
    try {
      await VoiceModelsStorageGate.refresh(sessionStart: true);
      await LowPowerVoiceHold.beforeVoiceStart();
    } finally {
      _askingBeforeVoice = false;
    }
    if (!_isSessionGenCurrent(myGen)) {
      _log.info('[GLASSLESS] session changed while asking — abort');
      // Release only this start's own claim, never a newer start's.
      if (_joinClaimGen == myGen) {
        _joinClaimGen = null;
        _joinClaimedAt = null;
        if (_joinPhase == _JoinPhase.joining) {
          _joinPhase = _JoinPhase.idle;
        }
      }
      return;
    }
    // The 30 s live-join window counts from now: the user may have taken a
    // while to answer, and the token fetch and room prepare are still ahead.
    _joinClaimedAt = DateTime.now();

    // Everything from here runs inside the try, so this start's claim is
    // always released by the finally below, even if setup throws.
    try {
      final glasslessMode = VoiceSessionMode.resolve(realtimeAgent: realtime);
      _log.info(
        '[GLASSLESS] VoiceSessionMode resolved → ${glasslessMode.name}'
        '${realtime ? ' (BYOK realtime: audio both ways)' : ''}',
      );
      LiveKitNativeAudioSession.setHaloCompanionSession(false);
      state = state.copyWith(
        device: null,
        sessionPhase: SessionPhase.initializing,
        lastError: null,
        manuallyDisconnected: false,
        voiceSessionMode: glasslessMode,
      );
      _boundSessionBehavior = VoiceSessionBehavior.forMode(ref, glasslessMode);
      ref
          .read(conversationCoordinatorProvider.notifier)
          .bindVoiceSessionMode(glasslessMode);
      ref
          .read(sttAudioServiceProvider.notifier)
          .bindVoiceSessionMode(glasslessMode);

      _loadPersistedPhotoPrefs();

      final appState = ref.read(appStateManagerProvider);
      if (!appState.isLoggedIn) {
        throw Exception('User not logged in');
      }

      await _forceConnectivityCheck();
      if (!_isSessionGenCurrent(myGen) || !ref.mounted) {
        return;
      }

      _room = _buildFreshRoom();

      final connectionDetails = await _getConnectionDetailsWithRetry();
      if (!_isSessionGenCurrent(myGen) || !ref.mounted) {
        return;
      }
      ref
          .read(quotaNotifierProvider.notifier)
          .configureSession(agentName: connectionDetails.agentName);
      state = state.copyWith(connectionDetails: connectionDetails);

      await _room!.prepareConnection(
        connectionDetails.serverUrl,
        connectionDetails.participantToken,
      );
      if (!_isSessionGenCurrent(myGen) || !ref.mounted) {
        return;
      }

      state = state.copyWith(roomStatus: RoomConnectionStatus.preparing);

      // No _rxPhoto / _rxAudio — no Halo hardware streams.
      // No _setupDeviceConnectionListener — no BLE socket to watch.

      if (state.connectionDetails != null) {
        await _joinRoom(state.connectionDetails!, phaseAlreadyClaimed: true);
      } else {
        _log.warning('[GLASSLESS] No connection details — aborting');
        state = state.copyWith(
          sessionPhase: SessionPhase.disconnected,
          roomStatus: RoomConnectionStatus.disconnected,
        );
        return;
      }

      if (!_isSessionGenCurrent(myGen) || !ref.mounted) {
        return;
      }

      if (state.roomStatus != RoomConnectionStatus.connected) {
        _log.warning(
          '[GLASSLESS] Join finished without connected room (${state.roomStatus.name})',
        );
        state = state.copyWith(
          sessionPhase: SessionPhase.disconnected,
          roomStatus: RoomConnectionStatus.disconnected,
        );
        return;
      }

      await _finalizeGlasslessSessionAfterJoin();
      unawaited(_resendPendingChatIfAny(reason: 'glassless_join'));

      _consecutiveApiErrors = 0;
      _lastApiError = null;
    } catch (error) {
      await _handleConnectionError('Glassless initialization', error, null);
      if (shouldRethrowLiveKitInitError(error)) {
        rethrow;
      }
    } finally {
      // Never leave _joinPhase stuck joining after abort/stale-gen returns.
      // Only this start's own claim: a newer start that replaced it owns the
      // join now, and releasing (or replaying a pending start) here would
      // tear that newer join down.
      if (_joinClaimGen == myGen) {
        _joinClaimGen = null;
        _joinClaimedAt = null;
        if (_joinPhase == _JoinPhase.joining) {
          _joinPhase = _JoinPhase.idle;
          _drainPendingGlasslessInit();
        }
      }
    }
  }

  /// Completes glassless setup after [_joinRoom]: native WebRTC downlink + phone mic.
  ///
  /// iOS + VAS: mic starts in [_awaitVasModelLoading] when models finish.
  /// Hybrid / non-VAS: configure cloud agent + phone mic here.
  Future<void> _finalizeGlasslessSessionAfterJoin() async {
    await _attachAgentAudioDownlink();

    if (state.voiceSessionMode == VoiceSessionMode.hybridListening) {
      _captureSessionStarted = true;
      state = state.copyWith(
        sessionPhase: SessionPhase.capturing,
        streamStartTime: DateTime.now(),
      );
      _scheduleVasListeningAgentConfig(initialDelay: Duration.zero);
      await _startPhoneMicStreaming();
      _log.info(
        '[GLASSLESS] Hybrid session — local WW + cloud STT/TTS (${Platform.operatingSystem})',
      );
      return;
    }

    // Full on-device VAS (iOS phone): [_awaitVasModelLoading] should have started the mic; recover if not.
    if (_phoneMicSub == null &&
        state.roomStatus == RoomConnectionStatus.connected) {
      _log.info(
        '[GLASSLESS] VAS models done but mic not started — starting phone mic',
      );
      state = state.copyWith(sessionPhase: SessionPhase.capturing);
      await _startPhoneMicStreaming();
      _scheduleVasListeningAgentConfig(initialDelay: Duration.zero);
    }
    _log.info('[GLASSLESS] Session ready — on-device VAS pipeline');
  }

  // ===========================================================================
  // Phone mic streaming
  // ===========================================================================

  Future<void> _runPhoneMicOp(Future<void> Function() body) {
    final done = Completer<void>();
    _phoneMicOpTail = _phoneMicOpTail
        .catchError((Object _) {})
        .then((_) => body())
        .then(
          (_) {
            if (!done.isCompleted) {
              done.complete();
            }
          },
          onError: (Object e, StackTrace st) {
            if (!done.isCompleted) {
              done.completeError(e, st);
            }
          },
        );
    return done.future;
  }

  /// Starts phone mic capture → pipes 16kHz PCM into [_uplinkMicPcm].
  /// Exact same path as Halo LC3-decoded audio. Reuses existing gates:
  ///   • session phase (capturing / conversing)
  ///   • mic muting when agent is speaking
  ///   • buffering until room is ready
  ///   • downsample 16kHz → 8kHz before publishData()

  void _holdPhoneMicFocusSuppress() {
    if (_phoneMicFocusSuppressHeld) {
      return;
    }
    _phoneMicFocusSuppressHeld = true;
    AudioFocusRecovery.pushSuppressRecover(reason: 'phone_mic_capture');
  }

  void _releasePhoneMicFocusSuppress() {
    if (!_phoneMicFocusSuppressHeld) {
      return;
    }
    _phoneMicFocusSuppressHeld = false;
    AudioFocusRecovery.popSuppressRecover(reason: 'phone_mic_capture');
  }

  Future<void> _startPhoneMicStreaming({bool? resumeConversing}) {
    return _runPhoneMicOp(() async {
      if (!ref.read(glasslessModeNotifierProvider)) {
        _log.fine('[GLASSLESS] Phone mic start skipped — not in Phone mode');
        return;
      }
      // Stale Halo bind after BLE-drop / mode-switch race — never skip Phone mic.
      if (state.device != null) {
        _log.info(
          '[GLASSLESS] Clearing stale Halo device before phone mic start',
        );
        state = state.copyWith(
          device: null,
          isCaptureSessionActive: false,
          isMicUplinkActive: false,
          isPhotoTimerRunning: false,
        );
      }

      // Idempotent: VAS_LOAD + enroll resume often race the same start.
      if (_phoneMicSub != null && _phoneMicService.isActive) {
        _log.info('[GLASSLESS] Phone mic already streaming — skip restart');
        return;
      }

      _log.info('[GLASSLESS] Starting phone mic streaming');
      await _stopPhoneMicStreamingUnlocked(
        releaseFocusSuppress: !_phoneMicFocusSuppressHeld,
      );

      final micGen = ++_phoneMicGeneration;

      // Focus loss (incoming call) pauses the recorder silently — flag for the
      // VAS mic-liveness watchdog to restart when the call ends.
      _phoneMicService.onUnexpectedInterruption = (reason) {
        if (!ref.mounted || micGen != _phoneMicGeneration) {
          return;
        }
        if (VasCapability.isOnDeviceListeningSupported()) {
          ref
              .read(voiceActivityServiceProvider.notifier)
              .markGlasslessMicInterrupted(reason: reason);
        }
      };
      _phoneMicService.onInterruptionEnded = () {
        if (!ref.mounted || micGen != _phoneMicGeneration) {
          return;
        }
        if (VasCapability.isOnDeviceListeningSupported()) {
          ref
              .read(voiceActivityServiceProvider.notifier)
              .onGlasslessMicInterruptionEnded();
        }
      };

      final conversing =
          resumeConversing ?? state.sessionPhase == SessionPhase.conversing;
      // Before AudioRecord acquires focus — otherwise AudioFocusRecovery
      // yields/recovers and immediately pauses the new recorder.
      _holdPhoneMicFocusSuppress();
      final result = await _phoneMicService.startStreaming();
      if (micGen != _phoneMicGeneration) {
        await _phoneMicService.stop();
        _releasePhoneMicFocusSuppress();
        return;
      }
      if (result.permanentlyDenied) {
        _log.warning(
          '[GLASSLESS] Mic permission permanently denied — opening Settings',
        );
        _releasePhoneMicFocusSuppress();
        await openAppSettings();
        return;
      }
      if (result.stream == null) {
        _log.warning('[GLASSLESS] Phone mic start failed — permission denied?');
        _releasePhoneMicFocusSuppress();
        return;
      }

      // Broadcast so both the data-channel subscriber and VAS can listen.
      // The record package emits a single-subscription stream; asBroadcastStream
      // fans it out to N subscribers without extra buffering.
      final broadcast = result.stream!.asBroadcastStream();
      _phoneMicBroadcast = broadcast;

      // 1. Data channel: downsampled PCM → LiveKit user_audio topic (backend STT)
      _phoneMicSub = broadcast.listen(
        _uplinkMicPcm,
        onError: (Object e) {
          if (micGen != _phoneMicGeneration) {
            return;
          }
          _log.warning('[GLASSLESS] Mic stream error: $e');
          unawaited(
            _restartGlasslessMicIfNeeded(
              reason: 'stream error',
              micGen: micGen,
            ),
          );
        },
        onDone: () {
          if (micGen != _phoneMicGeneration) {
            return;
          }
          _log.info('[GLASSLESS] Mic stream done');
          _phoneMicSub = null;
          unawaited(
            _restartGlasslessMicIfNeeded(
              reason: 'stream ended',
              micGen: micGen,
            ),
          );
        },
      );

      // 2. VAS pipeline: PCM → VAD → wake word (full + hybrid phone mode).
      // Hybrid Android also publishes user_audio during conversing for cloud STT.
      if (VasCapability.isOnDeviceListeningSupported()) {
        try {
          await ref
              .read(modelRegistryProvider.notifier)
              .restartAudioModels(reason: 'phone_mic_session');
        } catch (e) {
          _log.warning('[GLASSLESS] VAD/WW restart failed (non-fatal): $e');
        }
        if (micGen != _phoneMicGeneration) {
          return;
        }
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .startGlassless(broadcast, resumeConversing: conversing);
      }

      if (micGen != _phoneMicGeneration) {
        return;
      }
      _holdPhoneMicFocusSuppress();
      state = state.copyWith(
        isCaptureSessionActive: true,
        isMicUplinkActive: true,
      );
      _log.info('[GLASSLESS] Phone mic → user_audio + VAD pipeline');
    });
  }

  /// Stops the phone mic stream. Safe to call when not active.
  Future<void> _stopPhoneMicStreaming() {
    return _runPhoneMicOp(_stopPhoneMicStreamingUnlocked);
  }

  Future<void> _stopPhoneMicStreamingUnlocked({
    bool releaseFocusSuppress = true,
  }) async {
    _phoneMicGeneration++;
    if (releaseFocusSuppress) {
      _releasePhoneMicFocusSuppress();
    }
    await _phoneMicSub?.cancel();
    _phoneMicSub = null;
    _phoneMicBroadcast = null;
    await _phoneMicService.stop();
    _captureSessionStarted = false;
    if (ref.mounted) {
      state = state.copyWith(
        isCaptureSessionActive: false,
        isMicUplinkActive: false,
      );
    }
    await ref.read(voiceActivityServiceProvider.notifier).stopGlassless();
  }

  /// Full phone-mic restart after a phone-call / audio-focus interruption.
  ///
  /// A call can leave the `record` stream attached but dead — force stop → start.
  Future<void> restartPhoneMicAfterInterruption({
    required String reason,
  }) async {
    if (isDeviceModeSwitchInProgress()) {
      return;
    }
    if (!ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (state.device != null) {
      return; // Halo (BLE) mode — its audio path has its own recovery
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      return;
    }

    _log.warning(
      '[GLASSLESS] Interruption recovery — full phone mic restart ($reason)',
    );
    try {
      // Suppress before tear-down so interruption_end recover cannot fight
      // the upcoming AudioRecord start.
      _holdPhoneMicFocusSuppress();
      final resumeConversing = state.sessionPhase == SessionPhase.conversing;
      await _runPhoneMicOp(
        () => _stopPhoneMicStreamingUnlocked(releaseFocusSuppress: false),
      );
      if (state.sessionPhase != SessionPhase.capturing &&
          state.sessionPhase != SessionPhase.conversing) {
        state = state.copyWith(sessionPhase: SessionPhase.capturing);
      }
      await _startPhoneMicStreaming(resumeConversing: resumeConversing);
    } catch (e) {
      _log.warning('[GLASSLESS] Interruption recovery restart failed: $e');
    }
  }

  /// Restarts phone mic + VAS when the record stream ends unexpectedly.
  Future<void> _restartGlasslessMicIfNeeded({
    required String reason,
    required int micGen,
  }) async {
    if (micGen != _phoneMicGeneration) {
      return;
    }
    if (isDeviceModeSwitchInProgress()) {
      return;
    }
    if (!ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (state.device != null) {
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      return;
    }
    if (_phoneMicSub != null || _phoneMicService.isActive) {
      return;
    }

    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!ref.mounted || micGen != _phoneMicGeneration) {
      return;
    }
    if (_phoneMicSub != null || _phoneMicService.isActive) {
      return;
    }

    _log.warning('[GLASSLESS] Restarting mic ($reason)');
    try {
      await _startPhoneMicStreaming();
    } catch (e) {
      _log.warning('[GLASSLESS] Mic restart failed: $e');
    }
  }
}
