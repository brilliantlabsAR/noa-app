part of '../livekit_controller.dart';

// =============================================================================
// Audio Handler — mic streaming, LC3 decoding, PCM speaker output,
// audio route changes, RPC helpers, and agent output-mode sync.
// =============================================================================

mixin _LiveKitAudioHandler on _$LiveKitController {
  // ── Fields owned by this mixin ─────────────────────────────────────────────
  StreamSubscription? _audioSubscription;
  StreamSubscription<Uint8List>? _lc3DecoderSub;
  final List<Uint8List> _audioBuffer = <Uint8List>[];

  final CloudRmsBargeGate _cloudRmsBargeGate = CloudRmsBargeGate();
  bool _cloudBargeInFlight = false;

  DateTime? _cloudBargeInBlockedUntil;
  bool _haloPlaybackNeedsRearm = false;

  int _pcmPacketCount = 0;
  bool _rtcRendererFirstFrameLogged = false;

  /// Wall clock of last Halo-forwarded RTC PCM frame (silent-tap recovery).
  DateTime? _pcmLastFrameAt;

  /// Consecutive sub-audible frames while lk.agent.state == 'speaking'
  /// (dead-track watchdog — see [_onRtcAudioFrame]).
  int _speakingZeroSignalFrames = 0;

  /// Keep feeding quiet mid-turn frames so Halo audio stays smooth.
  bool _haloRtcStreamLatched = false;

  /// Prevents stacked attach/mute/startPlayback calls.
  Future<void>? _attachRtcInFlight;
  bool _haloTapSilentRetryUsed = false;
  RemoteAudioTrack? _rtcRendererTrack;

  /// Drop stale cloud TTS after local barge-in until the turn ends.
  bool _bargeInPcmSuppressed = false;
  DateTime? _bargeInPcmSuppressedAt;

  /// Throttle post-barge `set_attention` nudges while cloud stays on `speaking`.
  DateTime? _hybridBargeListenNudgeAt;
  int _hybridBargeListenNudgeCount = 0;

  /// Last `lk.agent.state` — gates residual PCM and barge-in suppress hold.
  String? _lastCloudAgentState;

  /// True while agent text is streaming but `lk.agent.state` may lag behind TTS.
  bool _agentTranscriptAudioLatch = false;

  /// Consecutive sub-audible RTC frames while only the transcript latch keeps
  /// the downlink open — safety valve if a `listening` attr event is missed.
  int _latchSilentFrames = 0;

  /// True once this latch heard audible PCM (post-speech silence can end it).
  bool _latchHeardAudible = false;

  /// Soft-speak armed from agent text (Halo); clearable if no audio arrives.
  bool _softSpeakArmedByTranscript = false;

  /// Phone/glassless: race-safe playout/speaker prime after transcript latch.
  final PendingReplyAudioPrimer _pendingReplyAudioPrimer =
      PendingReplyAudioPrimer();

  /// Hybrid: buffer mic until conversing so early words reach cloud STT.
  final List<Uint8List> _hybridUplinkPrefill = <Uint8List>[];
  int _hybridUplinkPrefillBytes = 0;

  /// Drop mic→Soniox while the conversing cue plays on Halo (speaker→mic echo).
  DateTime? _hybridUplinkCueMuteUntil;

  /// Inject ≤1s of local STT PCM once after cue mute (Halo first-words gap).
  bool _hybridUplinkCatchupPending = false;

  /// Delay speech-wave OFF until LC3 TX drains (avoids GATT contention).
  Timer? _haloSpeechWaveOffTimer;

  /// Runs while the last audio of a finished cloud reply is still arriving.
  Timer? _haloReplyTailTimer;
  DateTime? _haloReplyTailUntil;
  int _haloSpeechWaveOffAttempts = 0;

  /// Halo downlink: tap decoded PCM from the agent WebRTC track.
  CancelListenFunc? _rtcRendererCancel;

  /// Returns the agent's [RemoteAudioTrack] once the media object is bound.
  ///
  /// The authoritative source is the **live room** participant list — the same
  /// tracks the native ADM playout uses (which is why the phone speaker can
  /// play while a stale captured reference reads null). `state.agent` holds
  /// references captured at ParticipantConnected/subscribe time that can go
  /// stale across a reconnect, so we scan the live room first and fall back to
  /// the captured publication only if needed.
  RemoteAudioTrack? _findAgentRemoteAudioTrack() {
    final tracks = _allAgentRemoteAudioTracks();
    if (tracks.isEmpty) {
      final track = state.agent?.audioPublication?.track;
      return track is RemoteAudioTrack ? track : null;
    }
    // Prefer last active publication — TTS restart leaves a stale first track.
    for (var i = tracks.length - 1; i >= 0; i--) {
      if (tracks[i].isActive) {
        return tracks[i];
      }
    }
    return tracks.last;
  }

  /// Every bound agent audio track, live room first then captured agent.
  List<RemoteAudioTrack> _allAgentRemoteAudioTracks() {
    final out = <RemoteAudioTrack>[];
    void collect(RemoteParticipant p) {
      for (final pub in p.audioTrackPublications) {
        final track = pub.track;
        if (track is RemoteAudioTrack && !out.any((t) => identical(t, track))) {
          out.add(track);
        }
      }
    }

    final room = _room;
    if (room != null) {
      for (final p in room.remoteParticipants.values) {
        if (_isAgentParticipant(p)) {
          collect(p);
        }
      }
    }
    final agent = state.agent?.participant;
    if (agent != null) {
      collect(agent);
    }
    return out;
  }

  bool _isAgentParticipant(RemoteParticipant p) =>
      p.kind == ParticipantKind.AGENT || p.identity.startsWith('agent-');

  /// Ensures every agent audio publication is actually subscribed so a
  /// `TrackSubscribed` can bind `publication.track`. Returns true if a
  /// subscribe was issued. Idempotent — skips already-subscribed/bound pubs.
  bool _ensureAgentAudioSubscribed() {
    final room = _room;
    if (room == null) {
      return false;
    }
    var issued = false;
    for (final p in room.remoteParticipants.values) {
      if (!_isAgentParticipant(p)) {
        continue;
      }
      for (final pub in p.audioTrackPublications) {
        if (pub.track == null && !pub.subscribed) {
          unawaited(
            pub.subscribe().catchError((Object e) {
              _log.fine('[AUDIO_DOWNLINK] agent audio subscribe retry: $e');
            }),
          );
          issued = true;
        }
      }
    }
    return issued;
  }

  /// Waits for the agent audio track media object after [subscribe] completes.
  /// With `autoSubscribe: false`, subscribe resolves before `publication.track`
  /// is populated (TrackSubscribed arrives later). Re-issues subscribe roughly
  /// once per second while waiting in case the bind was missed.
  Future<RemoteAudioTrack?> _awaitAgentRemoteAudioTrack({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    var i = 0;
    while (DateTime.now().isBefore(deadline)) {
      if (!ref.mounted) {
        return null;
      }
      final track = _findAgentRemoteAudioTrack();
      if (track != null) {
        return track;
      }
      // Nudge subscription on entry and ~every 1s thereafter.
      if (i % 20 == 0) {
        _ensureAgentAudioSubscribed();
      }
      i++;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return null;
  }

  /// Called when the agent's WebRTC audio track finishes subscribing. Retries
  /// renderer attach if the first attempt ran before `publication.track` existed.
  // ignore: unused_element — invoked via _LiveKitRoomManager stub
  void _onAgentAudioTrackSubscribed() {
    if (_liveKitPausedForCharging) {
      return;
    }
    // A new remote track plays at full volume. On Mute, silence it at once,
    // even while the room is still joining (route changes only apply later).
    if (LiveKitConfig.isMutedAudioRoute(ref.read(audioOutputProvider))) {
      _log.info('[AUDIO_DOWNLINK] Agent track subscribed on Mute — silenced');
      unawaited(_setAgentRemoteNativePlayout(false));
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }
    final route = ref.read(audioOutputProvider);
    final hasDevice = state.device != null;
    if (LiveKitConfig.isHaloBleAudioRoute(route) && hasDevice) {
      final track = _findAgentRemoteAudioTrack();
      if (_rtcRendererCancel != null &&
          track != null &&
          identical(track, _rtcRendererTrack)) {
        unawaited(_setAgentRemoteNativePlayout(false));
        return;
      }
      if (_rtcRendererCancel != null) {
        // Agent republished track — move Halo tap off the stale publication.
        _log.info(
          '[AUDIO_DOWNLINK] Agent republished audio track — moving Halo tap',
        );
        unawaited(_ensureHaloCloudDownlink(forceReattach: true));
        return;
      }
      _log.info('[AUDIO_DOWNLINK] Agent track subscribed — attaching Halo tap');
      // Attach before mute — Android mute can zero renderer PCM.
      unawaited(_attachAgentAudioDownlink());
      return;
    }
    if (LiveKitConfig.usesNativeAgentWebRtcPlayout(
      route: route,
      hasConnectedDevice: hasDevice,
    )) {
      _log.info(
        '[AUDIO_DOWNLINK] Agent track subscribed — enabling native playout',
      );
      unawaited(_enableNativeAgentWebRtcPlayout());
    }
  }

  /// Guards against re-entrant calls to [_startCaptureSession].
  ///
  /// [_handleTrackPublished] can fire multiple times in quick succession
  /// (once per already-present publication + once per TrackPublishedEvent
  /// + once from a duplicate ParticipantConnectedEvent). Without this
  /// flag each call races through the stopListeningFlag → startListeningFlag
  /// sequence, leaving Lua's mic in an unknown state and causing Noa to
  /// silently stop sending audio.
  ///
  /// Reset to false in [_tearDownCaptureSession] / [_tearDownRoomResources] so the
  /// guard is fresh for the next session.
  bool _captureSessionStarted = false;

  // ── Abstract cross-mixin dependencies ─────────────────────────────────────
  // Session strategy (owned by LiveKitController).
  VoiceSessionBehavior get _sessionBehavior;

  // Fields owned by RoomManager
  Room? get _room;
  bool get _roomFullyConnected;
  bool get _transcriptionReady;
  bool get _leavingDueToBle;

  // Fields owned by PhotoHandler
  // ignore: unused_element
  RxAudio? get _rxAudio;
  // ignore: unused_element
  set _rxAudio(RxAudio? v);

  // Fields owned by main controller
  // ignore: unused_element
  bool get _captureStopped;
  // ignore: unused_element
  set _captureStopped(bool v);
  bool get _liveKitPausedForCharging;

  // Methods implemented in other mixins
  void _stopPeriodicPhotoCapture({bool keepVisionWarm = false});
  Future<bool> _waitUntilRoomReady({Duration timeout});
  Future<void> enterConversingPhase({bool forTypedText = false});

  // ===========================================================================
  // Capturing & streaming entry point
  // ===========================================================================

  AgentOutputMode _sessionAgentOutputMode() {
    return LiveKitConfig.startupOutputMode(state.voiceSessionMode);
  }

  bool _vasListeningConfigCancelled() {
    if (!ref.mounted) {
      return true;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return true;
    }
    final listening =
        state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing ||
        _captureSessionStarted ||
        state.isCaptureSessionActive ||
        state.isMicUplinkActive;
    return !listening;
  }

  /// Manual turns only when hybrid + Smart Turn DNN is resident.
  AgentTurnDetection? _hybridManualTurnDetectionOrNull() {
    // Realtime agents keep their provider's own turn detection.
    if (VasCapability.realtimeAgentSession) {
      return null;
    }
    final modelReady =
        ref.read(modelRegistryProvider)[ModelId.smartTurn]?.isReady ?? false;
    final smartTurnReady = SmartTurnDetector.isReadyForManualEndpointing(
      modelReady: modelReady,
    );
    if (!HybridManualTurnAuthority.mayConfigureManual(
      mode: state.voiceSessionMode,
      smartTurnReady: smartTurnReady,
    )) {
      return null;
    }
    return AgentTurnDetection.manual;
  }

  /// Hybrid/full: schedule `set_attention` + `set_output_mode` with retries.
  void _scheduleVasListeningAgentConfig({
    BrilliantDevice? device,
    Duration initialDelay = const Duration(milliseconds: 500),
  }) {
    final resolved = device ?? state.device;
    if (resolved != null && !VasCapability.isSupported(resolved)) {
      return;
    }
    final attention = state.sessionPhase == SessionPhase.conversing
        ? AgentAttentionState.conversing
        : AgentAttentionState.capturing;
    final turnDetection = _hybridManualTurnDetectionOrNull();
    unawaited(() async {
      final applied = await ref
          .read(agentRpcClientProvider.notifier)
          .configureVasListeningAgent(
            outputMode: _sessionAgentOutputMode(),
            attention: attention,
            isCancelled: _vasListeningConfigCancelled,
            initialDelay: initialDelay,
            turnDetection: turnDetection,
          );
      if (applied == AgentTurnDetection.manual) {
        try {
          ref
              .read(voiceActivityServiceProvider.notifier)
              .markHybridManualTurnsConfigured(reason: 'livekit_join_config');
        } catch (e) {
          _log.warning('[AUDIO] markHybridManualTurnsConfigured: $e');
        }
      }
    }());
  }

  Future<void> _startCaptureSession(BrilliantDevice device) async {
    if (_liveKitPausedForCharging) {
      _log.info(
        '[STATE] Charging pause — skip capturing (Halo still in standby)',
      );
      return;
    }
    if (_captureSessionStarted) {
      _log.warning(
        '[STATE] _startCaptureSession called while already active — skipping (duplicate track event)',
      );
      _scheduleVasListeningAgentConfig(
        device: device,
        initialDelay: Duration.zero,
      );
      return;
    }
    _captureSessionStarted = true;

    try {
      // Both modes idle in capturing ("Say Hey NOA"); the wake word, the Halo
      // button or typed text enter conversing.
      final sessionMode = state.voiceSessionMode;
      final initialSessionPhase = SessionPhase.capturing;

      _log.info(
        '[STATE] → ${initialSessionPhase.name}  (${device.type.name} / '
        '${sessionMode.name} / ${Platform.operatingSystem})',
      );

      state = state.copyWith(
        sessionPhase: initialSessionPhase,
        streamStartTime: DateTime.now(),
        audioBytesSent: 0,
        imageBytesSent: 0,
      );

      _captureStopped = false;

      // ── Audio subscription + Halo mic-session init ──────────────────────────
      // _startAudioStreaming wires up the Dart-side stream subscriptions AND
      // (for Halo) sends the one-time BLE mic-reset sequence
      // (stopPlaybackFlag → stopListeningFlag → startListeningFlag).
      // It must NOT update the display — display ownership lives here so we can
      // branch on platform after the state is settled.
      await _startAudioStreaming(device);

      if (state.photosEnabled) {
        await _startPeriodicPhotoCapture(device);
      }

      state = state.copyWith(isCaptureSessionActive: true);

      // ── Agent RPCs ──────────────────────────────────────────────────────────
      final turnDetection = _hybridManualTurnDetectionOrNull();
      unawaited(() async {
        final applied = await ref
            .read(agentRpcClientProvider.notifier)
            .configureVasListeningAgent(
              outputMode: _sessionAgentOutputMode(),
              attention: AgentAttentionState.capturing,
              isCancelled: _vasListeningConfigCancelled,
              turnDetection: turnDetection,
            );
        if (applied == AgentTurnDetection.manual) {
          try {
            ref
                .read(voiceActivityServiceProvider.notifier)
                .markHybridManualTurnsConfigured(
                  reason: 'livekit_enter_capturing',
                );
          } catch (e) {
            _log.warning('[AUDIO] markHybridManualTurnsConfigured: $e');
          }
        }
      }());

      // ── Halo display update ─────────────────────────────────────────────────
      // This is the ONLY place that owns the initial session display update.
      // toggleConversing / enterCapturingPhase / enterConversingPhase own
      // subsequent transitions — they never call _startAudioStreaming again.
      if (device.type == BrilliantDeviceType.halo) {
        try {
          await ref
              .read(displayControllerProvider.notifier)
              .enterCapturingState(showListeningHint: true, capturingDot: true);
        } catch (e) {
          _log.warning('[AUDIO] Initial display update failed (non-fatal): $e');
        }
      }

      // ── Session logging ─────────────────────────────────────────────────────
      try {
        if (await _userPrefs.getLkLoggingEnabled()) {
          _sessionStart = DateTime.now();
          _sessionId = await _userPrefs.startLkSession(
            agentId: state.agent?.identity,
            deviceId: device.device.advName,
          );
        } else if ((await _userPrefs.getLkSessionIds()).isNotEmpty) {
          // Logging off: drop transcripts saved while it was on, so no
          // conversation text stays on disk.
          await _userPrefs.clearLkSessions();
        }
      } catch (_) {
        _log.warning('[AUDIO] Failed to start transcription session');
      }
    } catch (e, st) {
      _log.warning('[STATE] _startCaptureSession failed: $e', e, st);
      rethrow;
    } finally {
      if (!state.isCaptureSessionActive) {
        _captureSessionStarted = false;
      }
    }
  }

  // ===========================================================================
  // Audio streaming
  // ===========================================================================

  Future<void> _attachHaloMicForLiveKit(BrilliantDevice device) async {
    await ref
        .read(voiceActivityServiceProvider.notifier)
        .reattachMicForLiveKit(device);
  }

  Future<void> _startAudioStreaming(BrilliantDevice device) async {
    _log.info('[AUDIO] Starting audio streaming');
    _audioSubscription?.cancel();
    _audioSubscription = null;

    final useSharedDecoder = kMicUsesLc3 && VasCapability.isSupported(device);

    if (useSharedDecoder) {
      await _lc3DecoderSub?.cancel();
      _lc3DecoderSub = null;

      final vas = ref.read(voiceActivityServiceProvider.notifier);
      if (vas.state.isActive) {
        _log.info('[AUDIO] VAS already active — re-attaching Halo mic only');
        await _attachHaloMicForLiveKit(device);
      } else {
        await vas.start(device);
      }

      final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
      await decoder.ensureReady();
      final pcmStream = decoder.outputStream;
      if (pcmStream != null) {
        _lc3DecoderSub = pcmStream.listen(_uplinkMicPcm);
        _log.info('[AUDIO] Subscribed to shared LC3 decoder stream');
      } else {
        _log.warning(
          '[AUDIO] lc3DecoderProvider.outputStream is null — no STT audio',
        );
      }
    } else if (kMicUsesLc3) {
      await _lc3DecoderSub?.cancel();
      _lc3DecoderSub = null;

      final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
      await decoder.ensureReady();
      _lc3DecoderSub = decoder.outputStream!.listen(_uplinkMicPcm);

      _audioSubscription = _rxAudio!
          .attach(device.dataResponse)
          .listen(
            (data) => ref
                .read(lc3DecoderNotifierProvider.notifier)
                .sendBytes(data.toList()),
          );
    } else {
      _audioSubscription = _rxAudio!
          .attach(device.dataResponse)
          .listen(_uplinkMicPcm);
    }

    await _waitUntilRoomReady(timeout: LiveKitConfig.roomReadyDefaultTimeout);

    // ── Halo BLE mic-session init ─────────────────────────────────────────────
    // This is a ONE-TIME sequence per LiveKit session. It:
    //   1. Stops any prior Lua speaker playback (prevent audio bleed)
    //   2. Stops the Lua mic (drain + reset Lua's listening flag)
    //   3. Starts the Lua mic fresh
    //
    // WHY stop before start: If the phone was re-installed or BLE dropped and
    // reconnected, Lua's disconnect handler sets listening=false and calls
    // microphone.stop(). microphone.start() can silently fail (pcall) if the
    // hardware hasn't settled. stopListening first guarantees a clean restart.
    //
    // This does NOT run on subsequent state-machine cycles (conversing →
    // capturing → conversing…). Those transitions leave the Lua mic running
    // continuously — VAS keeps the mic live always; non-VAS uses
    // _pauseHaloMicForOverlay / _resumeHaloMicAfterOverlay for overlays.
    if (device.type == BrilliantDeviceType.halo) {
      await _armHaloMicSession(device);
    }
    // NOTE: Display update is intentionally NOT here.
    // _startCaptureSession owns the display after _startAudioStreaming returns,
    // so the wake-word hint is drawn once the mic is live.

    if (!useSharedDecoder && VasCapability.isSupported(device)) {
      ref.read(voiceActivityServiceProvider.notifier).start(device);
    }
  }

  /// Stop comfort TX, wait for GATT, then mic reset + start with busy retries.
  Future<void> _armHaloMicSession(BrilliantDevice device) async {
    final bus = ref.read(haloDeviceBusProvider.notifier);
    try {
      await bus.sendCommand(device, DeviceProtocolFlags.stopPlaybackFlag);
      ref
          .read(deviceControllerProvider.notifier)
          .markHaloSpeakerStoppedExternally();
      _log.info('[AUDIO] Sent stopPlaybackFlag to Halo');
    } catch (e) {
      _log.warning('[AUDIO] stopPlaybackFlag failed (non-fatal): $e');
    }

    // Hybrid downlink may have started comfort LC3 TX before capturing —
    // drain so startListening is not starved (GATT 201 / 2s timeout).
    if (HaloAudioTxBridge.isBound) {
      try {
        await HaloAudioTxBridge.clear(reason: 'armHaloMicSession');
        final drained = await HaloAudioTxBridge.waitUntilEmpty(
          timeout: HaloMicSessionArm.txDrainTimeout,
        );
        if (drained) {
          _log.info('[AUDIO] Halo TX drained before mic arm');
        } else {
          // Only rebind on evidence of stuck frames — a bare timeout can just
          // be underrun-comfort grace on a healthy pacer.
          await HaloAudioTxBridge.reportStallIfQueueStuck('mic_arm_drain');
        }
      } catch (e) {
        _log.warning('[AUDIO] Halo TX drain before mic arm (non-fatal): $e');
      }
    }

    try {
      await bus.stopListening(device);
      _log.info('[AUDIO] Sent stopListeningFlag (mic reset + drain)');
    } catch (e) {
      _log.warning('[AUDIO] stopListeningFlag (reset) failed (non-fatal): $e');
    }

    var started = false;
    for (
      var attempt = 0;
      attempt < HaloMicSessionArm.startListeningMaxAttempts;
      attempt++
    ) {
      try {
        if (attempt > 0) {
          await Future<void>.delayed(
            HaloMicSessionArm.startListeningRetryDelay,
          );
          if (HaloAudioTxBridge.isBound) {
            await HaloAudioTxBridge.yieldForAudioTxIfNeeded();
          }
          _log.info(
            '[AUDIO] startListening retry ${attempt + 1}/'
            '${HaloMicSessionArm.startListeningMaxAttempts}',
          );
        }
        await bus.startListening(device);
        ref.read(displayControllerProvider.notifier).setHaloMicStreaming(true);
        _log.info('[AUDIO] Sent startListeningFlag — Lua mic live');
        started = true;
        break;
      } catch (e) {
        final retry = HaloMicSessionArm.shouldRetryStartListening(
          attemptIndex: attempt,
          error: e,
        );
        _log.warning(
          '[AUDIO] startListening failed'
          '${retry ? ' — will retry' : ''}: $e',
        );
        if (!retry) {
          break;
        }
      }
    }
    if (!started) {
      _log.warning(
        '[AUDIO] Halo mic not armed after '
        '${HaloMicSessionArm.startListeningMaxAttempts} attempts',
      );
    }
  }

  /// Cloud-only barge-in from mic AC-RMS (no local VAD).
  ///
  /// Sends `interrupt` so Classic can stop TTS; keeps uplink open for the
  /// barge utterance. VAS hybrid uses WW/VAD confirm instead.
  Future<void> _maybeCloudRmsBargeIn(Uint8List pcm16Le) async {
    if (_cloudBargeInFlight) {
      return;
    }
    // VAS hybrid/full own barge-in via local VAD/WW — skip RMS path.
    if (VasCapability.isSupported(state.device)) {
      final phase = ref.read(voiceActivityServiceProvider).phase;
      if (phase == VoiceActivityPhase.listening ||
          phase == VoiceActivityPhase.conversing) {
        _cloudRmsBargeGate.reset();
        return;
      }
    }
    final mic = ref.read(micMutingServiceProvider.notifier);
    if (!mic.realtimeInterruptionEnabled) {
      _cloudRmsBargeGate.reset();
      return;
    }
    final agentSpeaking = ref.read(agentSpeakingProvider);
    final localTts = ref.read(ttsAudioServiceProvider);
    if (!agentSpeaking && !localTts) {
      _cloudRmsBargeGate.reset();
      _cloudBargeInBlockedUntil = null;
      return;
    }
    final blockedUntil = _cloudBargeInBlockedUntil;
    if (blockedUntil == null) {
      _cloudBargeInBlockedUntil = DateTime.now().add(
        const Duration(milliseconds: PipelineConfig.interruptionTtsGuardMs),
      );
      _cloudRmsBargeGate.reset();
      return;
    }
    if (DateTime.now().isBefore(blockedUntil)) {
      // Keep leak EMA warm; only drop partial speech progress.
      _cloudRmsBargeGate.clearSpeechProgress();
      return;
    }
    final confirmed = _cloudRmsBargeGate.observePcm16Le(
      pcm16Le,
      threshold: PipelineConfig.interruptionRmsEnergyThreshold,
    );
    final monitor = ref.read(vasMicPipelineMonitorProvider.notifier);
    if (monitor.isEnabled) {
      monitor.noteAdaptiveRmsGate(
        baseline: _cloudRmsBargeGate.lastBaseline,
        gate: _cloudRmsBargeGate.lastGate,
      );
    }
    if (!confirmed) {
      return;
    }
    _cloudBargeInFlight = true;
    try {
      _log.info('[AUDIO] Cloud RMS barge-in — interrupt + suppress downlink');
      suppressAgentPcmForBargeIn();
      final rpc = ref.read(agentRpcClientProvider.notifier);
      try {
        final interruptResult = await rpc.interruptAgent();
        _log.info('[AUDIO] Cloud barge interrupt: $interruptResult');
      } catch (e) {
        _log.warning('[AUDIO] Cloud barge interrupt: $e');
      }
      try {
        await flushUserAudioReliable(reason: 'cloud_barge');
        await rpc.setAttention(
          AgentAttentionState.conversing,
          speakOnFailure: false,
        );
      } catch (e) {
        _log.warning('[AUDIO] Cloud barge set_attention: $e');
      }
      await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
      if (ref.read(agentSpeakingProvider)) {
        ref.read(agentSpeakingProvider.notifier).reset();
      }
      try {
        ref
            .read(deviceControllerProvider.notifier)
            .clearHaloSpeakerQueue(reason: 'cloudRmsBargeIn');
      } catch (e) {
        _log.warning('[AUDIO] clearHaloSpeakerQueue on cloud barge-in: $e');
      }
      try {
        mic.forceOpenForVoiceResume(reason: 'cloud_rms_barge');
      } catch (_) {}
      _haloPlaybackNeedsRearm = true;
      _cloudBargeInBlockedUntil = null;
    } finally {
      _cloudBargeInFlight = false;
    }
  }

  /// Dev Tools Level when VAS is not driving the mic monitor.
  void _pushUplinkMicPipelineLevel(Uint8List pcm16Le) {
    final monitor = ref.read(vasMicPipelineMonitorProvider.notifier);
    if (!monitor.isEnabled) {
      return;
    }
    if (VasCapability.isOnDeviceListeningSupported()) {
      final phase = ref.read(voiceActivityServiceProvider).phase;
      if (phase != VoiceActivityPhase.inactive &&
          phase != VoiceActivityPhase.ready &&
          phase != VoiceActivityPhase.loading &&
          phase != VoiceActivityPhase.error) {
        return;
      }
    }
    final agentSpeaking = ref.read(agentSpeakingProvider);
    final localTts = ref.read(ttsAudioServiceProvider);
    final aec = ref.read(aecBridgeServiceProvider.notifier);
    final String aecLabel;
    if (aec.isHaloMicSession) {
      aecLabel = 'firmware AEC (Halo)';
    } else {
      aecLabel = switch (aec.mode) {
        AecMode.builtin => 'platform builtin AEC',
        AecMode.off => 'AEC off (raw mic)',
      };
    }
    monitor.onMicChunk(
      pcm16Le,
      VasMicPipelineFrameContext(
        micPathLabel: 'Halo uplink (LiveKit / cloud)',
        ttsActive: agentSpeaking || localTts,
        aecPathLabel: aecLabel,
      ),
    );
  }

  void _uplinkMicPcm(Uint8List data) {
    // Full on-device VAS routes all mic PCM through VoiceActivityService.
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }

    // Hybrid: capturing uplinks Narrative `user_audio`; conversing is cloud STT.
    if (VasCapability.isHybridVasSupported(state.device)) {
      if (state.sessionPhase != SessionPhase.conversing) {
        var overlayActive = false;
        try {
          overlayActive = ref.read(appOverlayManagerProvider);
        } catch (_) {
          overlayActive = false;
        }
        final micMuted = ref.read(micMutingServiceProvider.notifier).isMuted;
        final noteTakingActive = ref.read(isNoteTakingActiveProvider);
        if (!CapturingAudioUplinkPolicy.shouldPublish(
          mode: state.voiceSessionMode,
          sessionPhase: state.sessionPhase,
          overlayActive: overlayActive,
          micMuted: micMuted,
          chargingPaused: _liveKitPausedForCharging,
          noteTakingActive: noteTakingActive,
        )) {
          return;
        }
        // Capturing audio is Narrative — never keep it as WW-era STT prefill.
        if (_hybridUplinkPrefill.isNotEmpty) {
          _clearHybridUplinkPrefill();
        }
      } else {
        // Never flush WW/cue-era prefill into Soniox on wake — clear instead.
        // (clearHybridUplinkPrefillForWake already emptied; mic may re-buffer
        // between clear and sessionPhase=conversing.)
        if (_hybridUplinkPrefill.isNotEmpty) {
          _clearHybridUplinkPrefill();
        }

        final cueMuteUntil = _hybridUplinkCueMuteUntil;
        if (cueMuteUntil != null && DateTime.now().isBefore(cueMuteUntil)) {
          return;
        }
        if (_hybridUplinkCatchupPending) {
          _hybridUplinkCatchupPending = false;
          _hybridUplinkCueMuteUntil = null;
          _injectHybridUplinkCatchup();
        }

        // Mute uplink during agent TTS/echo unless barge accepted; deaf after commit/postResponse.
        final agentSpeaking = ref.read(agentSpeakingProvider);
        final coord = ref.read(conversationCoordinatorProvider);
        final bargeListening = _bargeInPcmSuppressed;
        if (coord == ConversationPhase.awaitingAgent && !bargeListening) {
          return;
        }
        if (coord == ConversationPhase.postResponse && !bargeListening) {
          return;
        }
        if (shouldMuteHybridCloudInputDuringAgentTts(
          agentSpeaking: agentSpeaking,
          bargeInAccepted: bargeListening,
        )) {
          return;
        }
      }
    } else if (state.sessionPhase != SessionPhase.capturing &&
        state.sessionPhase != SessionPhase.conversing) {
      return;
    } else if (state.sessionPhase == SessionPhase.capturing) {
      var overlayActive = false;
      try {
        overlayActive = ref.read(appOverlayManagerProvider);
      } catch (_) {
        overlayActive = false;
      }
      final noteTakingActive = ref.read(isNoteTakingActiveProvider);
      if (!CapturingAudioUplinkPolicy.shouldPublish(
        mode: state.voiceSessionMode,
        sessionPhase: state.sessionPhase,
        overlayActive: overlayActive,
        micMuted: ref.read(micMutingServiceProvider.notifier).isMuted,
        chargingPaused: _liveKitPausedForCharging,
        noteTakingActive: noteTakingActive,
      )) {
        return;
      }
    }

    _pushUplinkMicPipelineLevel(data);
    // Cloud-only (non-VAS) barge-in: interrupt RPC + local suppress.
    // VAS hybrid uses WW/VAD barge instead; RMS path no-ops while VAS active.
    if (!VasCapability.isSupported(state.device)) {
      unawaited(_maybeCloudRmsBargeIn(data));
    }

    if (ref.read(micMutingServiceProvider.notifier).isMuted) {
      return;
    }

    final roomConnected =
        _room != null && _room!.connectionState == ConnectionState.connected;
    if (!roomConnected || !_roomFullyConnected || !_transcriptionReady) {
      _audioBuffer.add(data);
      if (_audioBuffer.length > LiveKitConfig.audioBufferMaxChunks) {
        _audioBuffer.removeAt(0);
      }
      return;
    }

    if (_audioBuffer.isNotEmpty) {
      if (ref.read(micMutingServiceProvider.notifier).isMuted) {
        // Gate is raised — discard buffered chunks rather than leaking them
        // to LiveKit. This covers the window between overlay start and the
        // first packet drop (before the gate check above fired).
        _log.info(
          '[AUDIO_GATE] Discarding ${_audioBuffer.length} buffered chunks — muted',
        );
        _audioBuffer.clear();
        return;
      }
      _log.info('[AUDIO] Flushing ${_audioBuffer.length} buffered chunks');
      for (final buffered in _audioBuffer) {
        _publishAudioData(buffered);
      }
      _audioBuffer.clear();
    }

    _publishAudioData(data);
    state = state.copyWith(
      audioBytesSent: state.audioBytesSent + data.length,
      isMicUplinkActive: true,
    );
  }

  void _flushHybridUplinkPrefill() {
    if (_hybridUplinkPrefill.isEmpty) {
      return;
    }
    _audioBuffer.insertAll(0, _hybridUplinkPrefill);
    _log.info(
      '[AUDIO] Hybrid uplink prefill queued '
      '(${_hybridUplinkPrefill.length} chunks, '
      '$_hybridUplinkPrefillBytes bytes)',
    );
    _hybridUplinkPrefill.clear();
    _hybridUplinkPrefillBytes = 0;
  }

  void _clearHybridUplinkPrefill() {
    _hybridUplinkPrefill.clear();
    _hybridUplinkPrefillBytes = 0;
  }

  /// Mute hybrid mic→Soniox while the conversing ping plays on Halo.
  void muteHybridUplinkForListeningCue({
    int muteMs = PipelineConfig.hybridListeningCueUplinkMuteMs,
  }) {
    if (!VasCapability.isHybridVasSupported(state.device)) {
      return;
    }
    _hybridUplinkCueMuteUntil = DateTime.now().add(
      Duration(milliseconds: muteMs),
    );
    _hybridUplinkCatchupPending = true;
    _clearHybridUplinkPrefill();
    _log.info('[AUDIO] Hybrid uplink muted ${muteMs}ms for listening cue');
  }

  /// Drop WW / cue / idle noise so it is not submitted as the first cloud STT.
  /// (Keeping a tail reintroduced ghost phrases like "They were—".)
  void clearHybridUplinkPrefillForWake() {
    if (_hybridUplinkPrefill.isNotEmpty) {
      _log.info(
        '[AUDIO] Cleared hybrid uplink prefill on wake '
        '(${_hybridUplinkPrefill.length} chunks, '
        '$_hybridUplinkPrefillBytes bytes)',
      );
      _clearHybridUplinkPrefill();
    }
    // Always clear transcript merge state so a prior turn cannot paint into
    // the new conversing session (stale agent finals / ghost user STT).
    _resetCloudTranscriptOnWake();
    _hybridUplinkCatchupPending = false;
  }

  /// After cue mute, push at most 1s of local capture so Soniox hears the
  /// first words without a full-clip dump.
  void _injectHybridUplinkCatchup() {
    try {
      final coord = ref.read(conversationCoordinatorProvider);
      if (coord == ConversationPhase.awaitingAgent ||
          coord == ConversationPhase.agentSpeaking) {
        return;
      }
      // Only the catch-up tail is used — do not copy the whole clip.
      final snap = ref
          .read(sttAudioServiceProvider.notifier)
          .accumulationTailSnapshot(
            PipelineConfig.hybridUplinkCatchupMaxSamples,
          );
      final slice = HybridUplinkCatchup.tail(
        snap,
        PipelineConfig.hybridUplinkCatchupMaxSamples,
      );
      if (slice.isEmpty) {
        return;
      }
      injectHybridBargeInUplink(slice);
      _log.info(
        '[AUDIO] Hybrid cue-mute catch-up injected ${slice.length} samples',
      );
    } catch (e) {
      _log.warning('[AUDIO] Hybrid cue-mute catch-up failed: $e');
    }
  }

  /// Push barge-in float PCM (16 kHz) into the LiveKit user_audio uplink.
  /// Hybrid/cloud only — full on-device feeds local Whisper instead.
  void injectHybridBargeInUplink(List<double> floatSamples) {
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }
    if (floatSamples.isEmpty) {
      return;
    }
    if (state.sessionPhase != SessionPhase.conversing) {
      _log.fine(
        '[AUDIO] Skip barge uplink inject — sessionPhase=${state.sessionPhase}',
      );
      return;
    }
    if (_room == null ||
        _room!.connectionState != ConnectionState.connected ||
        !_roomFullyConnected) {
      _log.warning('[AUDIO] Skip barge uplink inject — room not ready');
      return;
    }
    final pcm = _floatSamplesToPcm16Le(floatSamples);
    if (pcm.isEmpty) {
      return;
    }
    // Chunk ~20 ms @ 16 kHz mono s16le to match live mic cadence.
    const chunkBytes = 640;
    var injected = 0;
    for (var i = 0; i < pcm.length; i += chunkBytes) {
      final end = (i + chunkBytes < pcm.length) ? i + chunkBytes : pcm.length;
      final chunk = pcm.sublist(i, end);
      if (chunk.isEmpty) {
        continue;
      }
      _publishAudioData(Uint8List.fromList(chunk));
      injected++;
    }
    state = state.copyWith(
      audioBytesSent: state.audioBytesSent + pcm.length,
      isMicUplinkActive: true,
    );
    _log.info(
      '[AUDIO] Injected barge-in uplink '
      '(${floatSamples.length} samples, $injected chunks)',
    );
  }

  /// Flush any in-flight live `user_audio` before `commit_turn`.
  ///
  /// Do **not** dump the full utterance here — LiveKit's 1000-packet buffer
  /// drops the start and Soniox only hears the tail.
  Future<void> flushHybridCommitAudio({
    required List<double> pcm16k,
    String reason = 'smart_turn_commit',
  }) async {
    _log.info(
      '[AUDIO] Hybrid commit pending flush only '
      '(pcm=${pcm16k.length}, no full-clip dump)',
    );
    await flushUserAudioReliable(reason: reason);
  }

  Uint8List _floatSamplesToPcm16Le(List<double> samples) {
    final out = ByteData(samples.length * 2);
    for (var i = 0; i < samples.length; i++) {
      final clipped = samples[i].clamp(-1.0, 1.0);
      out.setInt16(i * 2, (clipped * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  void _publishAudioData(Uint8List data, {bool reliable = false}) {
    final audioToPublish = AudioResampler.downsample16to8(data);

    if (audioToPublish.isNotEmpty &&
        audioToPublish.every((b) => b == 128) &&
        DateTime.now().second % 5 == 0) {
      _log.warning('[AUDIO_PUBLISH] Sending SILENCE — check microphone!');
    }

    final future = _room!.localParticipant?.publishData(
      audioToPublish,
      reliable: reliable,
      topic: LiveKitConfig.audioTopic,
    );
    if (future == null) {
      return;
    }
    if (reliable) {
      // Caller awaits [flushUserAudioReliable]; ignore here for fire-and-forget.
      unawaited(
        future.catchError((Object e) {
          _log.warning('[AUDIO_PUBLISH] Reliable error: $e');
        }),
      );
      return;
    }
    future.catchError((Object e) {
      _log.warning('[AUDIO_PUBLISH] Error: $e');
    });
  }

  /// Publishes buffered / hybrid-prefill `user_audio` as reliable packets
  /// before a genuine `set_attention` change.
  ///
  /// Steady-state uplink stays unreliable via [_publishAudioData].
  Future<void> flushUserAudioReliable({String reason = 'attention'}) async {
    // Hybrid prefill is capturing/idle/WW mic — dumping it into Soniox creates
    // ghost phrases ("Know.", "No,"). Live uplink starts after conversing.
    if (VasCapability.isHybridVasSupported(state.device)) {
      _clearHybridUplinkPrefill();
    } else {
      _flushHybridUplinkPrefill();
    }
    final participant = _room?.localParticipant;
    final connected =
        _room != null &&
        _room!.connectionState == ConnectionState.connected &&
        participant != null;
    if (!connected) {
      if (_audioBuffer.isNotEmpty) {
        _log.info(
          '[AUDIO] Dropping ${_audioBuffer.length} chunks on flush '
          '($reason) — room not ready',
        );
        _audioBuffer.clear();
      }
      return;
    }

    var chunks = List<Uint8List>.from(_audioBuffer);
    _audioBuffer.clear();
    if (chunks.isEmpty) {
      _log.fine('[AUDIO] Reliable flush empty ($reason)');
      return;
    }

    if (chunks.length > LiveKitConfig.reliableFlushMaxChunks) {
      final skip = chunks.length - LiveKitConfig.reliableFlushMaxChunks;
      _log.warning(
        '[AUDIO] Truncating reliable flush by $skip chunks '
        '($reason) — LiveKit packet cap',
      );
      chunks = chunks.sublist(skip);
    }

    _log.info('[AUDIO] Reliable flush ${chunks.length} chunks before $reason');
    for (final buffered in chunks) {
      final audioToPublish = AudioResampler.downsample16to8(buffered);
      try {
        await participant.publishData(
          audioToPublish,
          reliable: true,
          topic: LiveKitConfig.audioTopic,
        );
      } catch (e) {
        _log.warning('[AUDIO] Reliable flush publish error: $e');
      }
    }
  }

  // ignore: unused_element
  Future<void> _tearDownCaptureSession(
    BrilliantDevice device, {
    bool? unloadModels,
    bool preserveDisplay = false,

    /// Soft auto-rejoin: keep Halo mic + VAS listening so WW stays live while
    /// LiveKit reconnects (do not call [stopListening] / VAS.stop).
    bool preserveMicListening = false,
  }) async {
    _captureStopped = true;

    _audioSubscription?.cancel();
    _audioSubscription = null;

    _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;

    _clearHybridUplinkPrefill();
    clearAgentPcmBargeInSuppression('stream stop');
    _pendingReplyAudioPrimer.cancel();
    _agentTranscriptAudioLatch = false;
    _latchSilentFrames = 0;
    _latchHeardAudible = false;
    _softSpeakArmedByTranscript = false;
    _cancelHaloSpeechWaveOff();
    _cancelHaloReplyTail();

    // Dispose decoder only on non-VAS path (VAS stops its own decoder).
    // Soft auto-rejoin keeps VAS + LC3 RX alive for wake-word.
    if (!preserveMicListening &&
        !VasCapability.isSupported(device) &&
        kMicUsesLc3) {
      ref.read(lc3DecoderNotifierProvider.notifier).disposeDecoder();
    }

    _stopPeriodicPhotoCapture(keepVisionWarm: preserveMicListening);

    // Reset coordinator / speaking before VAS teardown. Skip Halo display wipe
    // when auto-rejoining after a brief drop (avoids "Say Hey Noa" spam).
    // Lock-screen LiveKit ping drops must not kill in-flight Halo TTS.
    final localTtsPlaying = ref.read(ttsAudioServiceProvider);
    final preserveLocalTts = preserveMicListening && localTtsPlaying;
    if (preserveLocalTts) {
      _log.info(
        '[STREAM_STOP] Soft stop — preserving local TTS across LiveKit rejoin',
      );
    } else {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyConversationEnded();
      ref.read(agentSpeakingProvider.notifier).reset();
    }
    if (!preserveDisplay) {
      ref.read(displayControllerProvider.notifier).resetForNewSession();
    } else {
      _log.info(
        '[STREAM_STOP] Soft stop — preserving Halo display for auto-rejoin',
      );
    }

    if (VasCapability.isSupported(device)) {
      if (preserveMicListening) {
        _log.info(
          '[STREAM_STOP] Soft stop — keeping Halo mic + VAS listening '
          'for auto-rejoin WW',
        );
        // The coordinator just went idle; a VAS still conversing would
        // refuse every note button until the next wake.
        if (!preserveLocalTts) {
          unawaited(
            ref
                .read(voiceActivityServiceProvider.notifier)
                .endConversingForRoomDrop(),
          );
        }
      } else {
        ref
            .read(voiceActivityServiceProvider.notifier)
            .cancelCapturingListeningGuard();
        final switchingMode = isDeviceModeSwitchInProgress();
        // Default per mode (see VoiceSessionBehavior.unloadsListeningModelsOnStop)
        // unless the caller opts into soft stop (unexpected LiveKit drop with
        // BLE still connected → auto-rejoin).
        final shouldUnload =
            unloadModels ??
            _sessionBehavior.unloadsListeningModelsOnStop(
              switchingMode: switchingMode,
            );
        if (!shouldUnload) {
          _log.info(
            '[STREAM_STOP] Soft stop — keeping VAD/WW resident for reconnect',
          );
        }
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .stop(unloadModels: shouldUnload);
      }
    }

    await _detachAgentAudioDownlink();

    if (preserveMicListening) {
      // Leave Halo mic streaming + VAS LC3 RX intact for pocket WW.
      state = state.copyWith(
        isCaptureSessionActive: false,
        isMicUplinkActive: false,
        isPhotoTimerRunning: false,
      );
      // Allow re-enter capturing after LiveKit reconnects.
      _captureSessionStarted = false;
      return;
    }

    try {
      if (!_leavingDueToBle) {
        await ref.read(haloDeviceBusProvider.notifier).stopListening(device);
        ref.read(displayControllerProvider.notifier).setHaloMicStreaming(false);
        ref
            .read(deviceControllerProvider.notifier)
            .clearHaloSpeakerQueue(reason: 'leaveVoiceSession');
      }
    } catch (e) {
      _log.fine('[STREAM_STOP] Ignoring stopListening send error: $e');
    }
    ref.read(displayControllerProvider.notifier).setHaloMicStreaming(false);

    state = state.copyWith(
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      isPhotoTimerRunning: false,
    );
    // Reset the re-entrancy guard so the next session can enter capturing state.
    _captureSessionStarted = false;
  }

  /// After soft auto-rejoin / app resume: ensure Halo mic + VAS listening and
  /// restore the capturing idle hint when the UI is stuck on non-hint content.
  Future<void> _ensurePostRejoinMicAndHint(
    BrilliantDevice device, {
    required String reason,
  }) async {
    if (!ref.mounted || device.type != BrilliantDeviceType.halo) {
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (state.sessionPhase != SessionPhase.capturing &&
        state.sessionPhase != SessionPhase.conversing) {
      return;
    }
    // An overlay owns the glass (opponent portrait, story card, …): that is
    // content, not a stuck hint. Resuming the app mid-quiz used to swap the
    // opponent for "Listening" here (10-11).
    if (ref.read(appOverlayManagerProvider)) {
      _log.fine('[REJOIN_HEALTH] overlay active — hint restore skipped');
      return;
    }

    final display = ref.read(displayControllerProvider.notifier);
    final vas = ref.read(voiceActivityServiceProvider);
    final micStreaming = display.isHaloMicStreaming;
    final listeningOk =
        vas.phase == VoiceActivityPhase.listening ||
        vas.phase == VoiceActivityPhase.conversing;

    if (state.sessionPhase == SessionPhase.capturing &&
        !display.isShowingCapturingIdleHint()) {
      _log.info('[REJOIN_HEALTH] Restoring capturing idle hint ($reason)');
      try {
        // Coalesced + timed — avoid resetForNewSession thrash on resume.
        display.restoreCapturingHintNonBlocking(reason: reason);
      } catch (e) {
        _log.fine('[REJOIN_HEALTH] capturing hint restore non-fatal: $e');
      }
    }

    if (micStreaming && listeningOk) {
      return;
    }

    _log.info(
      '[REJOIN_HEALTH] Mic/VAS unhealthy ($reason) '
      'micStreaming=$micStreaming phase=${vas.phase.name} — repairing',
    );

    try {
      await ref.read(haloDeviceBusProvider.notifier).startListening(device);
      display.setHaloMicStreaming(true);
    } catch (e) {
      _log.warning('[REJOIN_HEALTH] startListening failed: $e');
    }

    if (VasCapability.isSupported(device) &&
        state.sessionPhase == SessionPhase.capturing) {
      try {
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .ensureCapturingListening(reason: 'rejoin_health_$reason');
      } catch (e) {
        _log.fine('[REJOIN_HEALTH] ensureCapturingListening non-fatal: $e');
      }
    }

    // Second chance after 2s if still not listening (hint up, mic deaf).
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!ref.mounted ||
        state.roomStatus != RoomConnectionStatus.connected ||
        state.device?.uuid != device.uuid) {
      return;
    }
    final phaseAfter = ref.read(voiceActivityServiceProvider).phase;
    final micAfter = display.isHaloMicStreaming;
    if (micAfter &&
        (phaseAfter == VoiceActivityPhase.listening ||
            phaseAfter == VoiceActivityPhase.conversing)) {
      return;
    }
    _log.warning(
      '[REJOIN_HEALTH] Still unhealthy after 2s ($reason) '
      'micStreaming=$micAfter phase=${phaseAfter.name} — force mic restart',
    );
    try {
      await ref.read(haloDeviceBusProvider.notifier).stopListening(device);
      await ref.read(haloDeviceBusProvider.notifier).startListening(device);
      display.setHaloMicStreaming(true);
    } catch (e) {
      _log.warning('[REJOIN_HEALTH] force mic restart failed: $e');
    }
    if (VasCapability.isSupported(device) &&
        state.sessionPhase == SessionPhase.capturing) {
      unawaited(
        ref
            .read(voiceActivityServiceProvider.notifier)
            .ensureCapturingListening(reason: 'rejoin_health_retry_$reason'),
      );
    }
  }

  // ===========================================================================
  // Agent audio downlink (WebRTC track)
  // ===========================================================================

  Future<void> _attachAgentAudioDownlink() async {
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      _log.info('[AUDIO_DOWNLINK] Full VAS — skipping cloud agent audio');
      return;
    }

    final route = ref.read(audioOutputProvider);
    final hasDevice = state.device != null;

    if (LiveKitConfig.isHaloBleAudioRoute(route) && hasDevice) {
      await _attachRtcAudioRenderer();
      return;
    }

    if (LiveKitConfig.usesNativeAgentWebRtcPlayout(
      route: route,
      hasConnectedDevice: hasDevice,
    )) {
      await _enableNativeAgentWebRtcPlayout();
    }
  }

  Future<void> _detachAgentAudioDownlink() async {
    _log.info('[AUDIO_DOWNLINK] Disabling agent audio downlink');

    if (_rtcRendererCancel != null) {
      await _detachRtcAudioRenderer();
    }

    ref.read(agentSpeakingProvider.notifier).reset();
  }

  /// Native WebRTC playout for phone speaker / headphones / glassless.
  Future<void> _enableNativeAgentWebRtcPlayout() async {
    final route = ref.read(audioOutputProvider);
    // Halo route: attach tap; never unmute phone without it.
    if (LiveKitConfig.isHaloBleAudioRoute(route)) {
      _log.info(
        '[AUDIO_DOWNLINK] Skip native playout — Halo BLE route (attach tap)',
      );
      await _ensureHaloCloudDownlink();
      return;
    }

    _log.info('[AUDIO_DOWNLINK] Enabling native WebRTC agent playout');
    final track = await _awaitAgentRemoteAudioTrack();
    if (track == null) {
      _log.warning(
        '[AUDIO_DOWNLINK] Agent RemoteAudioTrack not ready — '
        'will retry on TrackSubscribed',
      );
      return;
    }
    await _setAgentRemoteNativePlayout(true);
  }

  /// Mute or unmute the agent's native WebRTC playout on the phone.
  ///
  /// Halo routing taps PCM via [addAudioRenderer]; the phone speaker must not
  /// also play (dual audio). On iOS, [Helper.setVolume] sets the remote
  /// [RTCAudioSource.volume], which scales what reaches the phone speaker (ADM
  /// playout) while the [addAudioRenderer] sink still receives full-amplitude
  /// decoded PCM. So `volume=0` => phone silent, Halo tap still fed.
  ///
  /// Attach the Halo tap **before** calling this with [enabled]=false so the
  /// renderer is already subscribed when volume goes to 0 (Android used to
  /// drop tap PCM when muted first).
  ///
  /// Do NOT call [Room.setSpeakerOn] here — it reconfigures the iOS audio
  /// session to PlayAndRecord/VoiceChat, which routes through the voice
  /// processing unit and zeroes the renderer callback (observed `peak=0`).
  ///
  /// On the Mute route (`AudioConstants.none`) playout is never turned on:
  /// agent-speaking, pending-reply priming and Halo-tap detach all ask for
  /// [enabled]=true, and Mute only silences Noa's own audio, not the phone's
  /// system volume.
  Future<void> _setAgentRemoteNativePlayout(bool enabled) async {
    final track = _findAgentRemoteAudioTrack();
    if (track == null) {
      return;
    }
    final playout =
        enabled &&
        !LiveKitConfig.isMutedAudioRoute(ref.read(audioOutputProvider));
    if (!track.isActive) {
      await track.start();
    } else {
      await track.enable();
    }

    // Full mute on both platforms once the Halo renderer is attached.
    // Near-mute (0.02) was still audible on the phone speaker.
    final volume = playout ? 1.0 : 0.0;
    // Mute every bound agent track — untapped republish must not leak to phone.
    for (final t in _allAgentRemoteAudioTracks()) {
      try {
        await Helper.setVolume(volume, t.mediaStreamTrack);
      } catch (e) {
        _log.warning('[AUDIO_ROUTE] setVolume($volume) failed: $e');
      }
    }

    if (playout) {
      _log.info('[AUDIO_ROUTE] Native WebRTC playout enabled');
    } else if (enabled) {
      _log.info('[AUDIO_ROUTE] Phone playout kept muted — Mute route');
    } else {
      _log.info(
        '[AUDIO_ROUTE] Phone playout muted (source volume=0, Halo tap fed)',
      );
    }
  }

  /// WebRTC/LiveKit enters MODE_IN_COMMUNICATION and often resets to earpiece.
  /// Re-force loudspeaker when the user chose phone speaker (glassless / phone).
  Future<void> _reassertAndroidPhoneSpeakerIfNeeded() async {
    if (!Platform.isAndroid) {
      return;
    }
    final route = ref.read(audioOutputProvider);
    if (route != AudioConstants.speaker) {
      return;
    }
    if (LiveKitConfig.isHaloBleAudioRoute(route)) {
      return;
    }
    try {
      await AudioManagementService.instance.setAudioDevice(
        AudioConstants.speaker,
      );
      _log.info('[AUDIO_ROUTE] Re-forced Android loudspeaker after WebRTC');
    } catch (e) {
      _log.fine('[AUDIO_ROUTE] Android speaker re-force skipped: $e');
    }
  }

  Future<void> _attachRtcAudioRenderer() async {
    if (_rtcRendererCancel != null) {
      await _setAgentRemoteNativePlayout(false);
      _log.fine('[AUDIO_DOWNLINK] Halo renderer already attached');
      return;
    }

    final inFlight = _attachRtcInFlight;
    if (inFlight != null) {
      try {
        await inFlight.timeout(const Duration(seconds: 8));
      } catch (e) {
        _log.warning('[AUDIO_DOWNLINK] prior attach timed out ($e) — retrying');
        _attachRtcInFlight = null;
      }
      if (_rtcRendererCancel != null) {
        await _setAgentRemoteNativePlayout(false);
        return;
      }
    }

    final done = Completer<void>();
    _attachRtcInFlight = done.future;
    try {
      await _attachRtcAudioRendererBody();
    } finally {
      if (!done.isCompleted) {
        done.complete();
      }
      if (identical(_attachRtcInFlight, done.future)) {
        _attachRtcInFlight = null;
      }
    }
  }

  Future<void> _attachRtcAudioRendererBody() async {
    if (_rtcRendererCancel != null) {
      return;
    }

    _log.info('[AUDIO_DOWNLINK] Attaching Halo PCM tap on agent WebRTC track');

    // Speaker → track → renderer, then mute phone (Android).
    _log.info('[AUDIO_DOWNLINK] step=session');
    try {
      await LiveKitNativeAudioSession.ensureVoiceSessionActive().timeout(
        const Duration(seconds: 3),
      );
    } catch (e) {
      _log.warning('[AUDIO_DOWNLINK] step=session: $e');
    }

    // Do NOT arm speech layout here — attach runs during capturing idle
    // ("Say Hey Noa") and fights DisplayController text restores, causing
    // speech_present timeouts + SPEECH_WAVE_MSG vs TextLayout warnings.
    // Speech presentation is armed when the agent actually starts TTS.
    _log.info('[AUDIO_DOWNLINK] step=halo_speaker');
    var speakerStarted = false;
    try {
      await ref
          .read(deviceControllerProvider.notifier)
          .startHaloSpeakerOutput()
          .timeout(const Duration(seconds: 5));
      speakerStarted = true;
    } catch (e) {
      _log.warning('[AUDIO_DOWNLINK] step=halo_speaker: $e');
    }
    // Recover only on failed/partial start — ensure mid-TTS re-syncs gain/budget
    // over BLE and causes Halo TX underruns while PCM is already flowing.
    if (!speakerStarted) {
      unawaited(
        ref
            .read(deviceControllerProvider.notifier)
            .ensureHaloSpeakerPlayback()
            .catchError((Object err, StackTrace st) {
              _log.warning(
                '[AUDIO_DOWNLINK] halo_speaker ensure/recovery failed: $err',
              );
            }),
      );
    }

    _pcmPacketCount = 0;
    _pcmLastFrameAt = null;
    _speakingZeroSignalFrames = 0;
    _latchSilentFrames = 0;
    _latchHeardAudible = false;
    _rtcRendererFirstFrameLogged = false;
    _haloRtcStreamLatched = false;
    _haloTapSilentRetryUsed = false;
    clearAgentPcmBargeInSuppression('renderer re-attach');

    _log.info('[AUDIO_DOWNLINK] step=await_track');
    final track = await _awaitAgentRemoteAudioTrack(
      timeout: const Duration(seconds: 5),
    );
    if (track == null) {
      _log.warning(
        '[AUDIO_DOWNLINK] Agent RemoteAudioTrack not ready — '
        'will retry on TrackSubscribed / speaking',
      );
      return;
    }

    if (!track.isActive) {
      await track.start();
    }

    try {
      _rtcRendererCancel = track.addAudioRenderer(
        onFrame: _onRtcAudioFrame,
        options: const AudioRendererOptions(
          sampleRate: LiveKitConfig.rtcRendererSampleRate,
          channels: 1,
          format: AudioFormat.Int16,
        ),
      );
      _rtcRendererTrack = track;
      _log.info(
        '[AUDIO_DOWNLINK] Halo tap attached @ ${LiveKitConfig.rtcRendererSampleRate}Hz',
      );
      await _setAgentRemoteNativePlayout(false);
      _log.info('[AUDIO_DOWNLINK] Phone speaker off for Halo tap');
      unawaited(_verifyHaloTapReceiving());
    } catch (e) {
      _log.severe('[AUDIO_DOWNLINK] addAudioRenderer failed: $e');
      _rtcRendererCancel = null;
      _rtcRendererTrack = null;
    }
  }

  /// Re-attach once if no recent PCM arrives while the agent is speaking.
  Future<void> _verifyHaloTapReceiving() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (_rtcRendererCancel == null) {
      return;
    }
    final speaking =
        ref.read(agentSpeakingProvider) ||
        _lastCloudAgentState == 'speaking' ||
        _agentTranscriptAudioLatch;
    if (!speaking) {
      return;
    }
    final last = _pcmLastFrameAt;
    final recent =
        last != null &&
        DateTime.now().difference(last) < const Duration(milliseconds: 600);
    if (recent) {
      return;
    }
    if (_haloTapSilentRetryUsed) {
      return;
    }
    _haloTapSilentRetryUsed = true;
    _log.warning(
      '[AUDIO_DOWNLINK] Halo tap silent while speaking '
      '(pcm=$_pcmPacketCount last=${last?.toIso8601String() ?? "never"}) '
      '— re-attaching',
    );
    await _ensureHaloCloudDownlink(forceReattach: true);
  }

  /// Halo BLE: attach tap, arm speaker, mute phone last.
  Future<void> _ensureHaloCloudDownlink({bool forceReattach = false}) async {
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }
    final route = ref.read(audioOutputProvider);
    if (!LiveKitConfig.isHaloBleAudioRoute(route) || state.device == null) {
      return;
    }

    final track = _findAgentRemoteAudioTrack();
    final staleTap =
        _rtcRendererCancel != null &&
        (track == null || !identical(track, _rtcRendererTrack));
    final needsAttach = forceReattach || _rtcRendererCancel == null || staleTap;

    if (needsAttach) {
      if (_rtcRendererCancel != null) {
        _log.info('[AUDIO_DOWNLINK] Re-attaching Halo tap (stale/force)');
        await _detachRtcAudioRenderer(unmutePhone: false);
      }
      await _attachAgentAudioDownlink();
    } else {
      await _setAgentRemoteNativePlayout(false);
    }

    try {
      // Device clearHaloSpeakerQueue sets needs-rearm; LiveKit barge sets the
      // local flag. Prefer force only when we know TX was just wiped.
      final force = _haloPlaybackNeedsRearm;
      _haloPlaybackNeedsRearm = false;
      await ref
          .read(deviceControllerProvider.notifier)
          .ensureHaloSpeakerPlayback(forcePlaybackRearm: force);
    } catch (e) {
      _log.fine('[AUDIO_DOWNLINK] ensureHaloSpeakerPlayback: $e');
    }
  }

  Future<void> _detachRtcAudioRenderer({bool unmutePhone = true}) async {
    if (_rtcRendererCancel != null) {
      _log.info('[AUDIO_DOWNLINK] Detaching Halo PCM tap');
      try {
        await _rtcRendererCancel?.call();
      } catch (e) {
        _log.fine('[AUDIO_DOWNLINK] renderer cancel non-fatal: $e');
      }
      _rtcRendererCancel = null;
      _rtcRendererTrack = null;
    }
    final route = ref.read(audioOutputProvider);
    final stayOnHalo =
        LiveKitConfig.isHaloBleAudioRoute(route) && state.device != null;
    if (!unmutePhone || stayOnHalo) {
      await _setAgentRemoteNativePlayout(false);
    } else {
      await _setAgentRemoteNativePlayout(true);
    }
    ref.read(agentSpeakingProvider.notifier).reset();
    _haloRtcStreamLatched = false;
    _agentTranscriptAudioLatch = false;
    _latchSilentFrames = 0;
    _latchHeardAudible = false;
    _softSpeakArmedByTranscript = false;
    ref.read(deviceControllerProvider.notifier).stopHaloSpeakerOutput();
  }

  int _pcmPeakAbs(Uint8List data) {
    var peak = 0;
    final view = ByteData.sublistView(data);
    for (var i = 0; i + 1 < data.length; i += 2) {
      final abs = view.getInt16(i, Endian.little).abs();
      if (abs > peak) {
        peak = abs;
      }
    }
    return peak;
  }

  /// Stop playing the barged-over cloud turn until the next agent reply.
  ///
  /// Hybrid/cloud only — full on-device barges local TTS via VAS STT and
  /// must not suppress WebRTC PCM or nudge `set_attention`.
  void suppressAgentPcmForBargeIn() {
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }
    _cancelHaloReplyTail();
    _bargeInPcmSuppressed = true;
    _bargeInPcmSuppressedAt = DateTime.now();
    _hybridBargeListenNudgeAt = null;
    _hybridBargeListenNudgeCount = 0;
    _haloRtcStreamLatched = false;
    _agentTranscriptAudioLatch = false;
    _latchSilentFrames = 0;
    _latchHeardAudible = false;
    _softSpeakArmedByTranscript = false;
    // Next cloud PCM must poke startPlayback (TX often comfort-silent after clear).
    _haloPlaybackNeedsRearm = true;
    _clearHybridUplinkPrefill();
    ref.read(agentSpeakingProvider.notifier).reset();
    _onHybridBargeInTurnBoundary();
    _log.info('[AUDIO_DOWNLINK] Barge-in — suppressing stale agent PCM');
    // If cloud attr stays on `speaking`, re-arm STT soon (don't wait 12s).
    unawaited(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!_bargeInPcmSuppressed) {
        return;
      }
      if (_lastCloudAgentState == 'speaking' || _lastCloudAgentState == null) {
        await _nudgeHybridBargeInListening();
      }
    }());
  }

  void clearAgentPcmBargeInSuppression(String reason) {
    if (!_bargeInPcmSuppressed) {
      return;
    }
    _bargeInPcmSuppressed = false;
    _bargeInPcmSuppressedAt = null;
    _hybridBargeListenNudgeAt = null;
    _hybridBargeListenNudgeCount = 0;
    _log.info('[AUDIO_DOWNLINK] Barge-in PCM suppression cleared ($reason)');
  }

  /// New agent transcript segment after barge-in — allow Halo audio again.
  void noteAgentTranscriptSegmentStarted() {
    if (_bargeInPcmSuppressed) {
      clearAgentPcmBargeInSuppression('new agent segment');
    }
  }

  /// Arm downlink on agent text. Phone must not flip speaking UI here (waits
  /// for attr/PCM); Halo still soft-speaks for early LC3/rainbow.
  void markAgentTranscriptAudioActive() {
    final route = ref.read(audioOutputProvider);
    final decision = TranscriptAudioArmPolicy.decide(
      fullOnDeviceVas: VasCapability.isFullOnDeviceVasSupported(state.device),
      bargePcmSuppressed: _bargeInPcmSuppressed,
      lastCloudAgentState: _lastCloudAgentState,
      alreadyLatched: _agentTranscriptAudioLatch,
      haloBleRoute: LiveKitConfig.isHaloBleAudioRoute(route),
    );
    switch (decision) {
      case TranscriptAudioArmDecision.ignoreFullOnDevice:
      case TranscriptAudioArmDecision.ignoreBargeSuppressed:
      case TranscriptAudioArmDecision.ignoreAgentListening:
      case TranscriptAudioArmDecision.alreadyLatched:
        return;
      case TranscriptAudioArmDecision.armHaloSoftSpeak:
        _agentTranscriptAudioLatch = true;
        _latchSilentFrames = 0;
        _latchHeardAudible = false;
        if (!ref.read(agentSpeakingProvider)) {
          _softSpeakArmedByTranscript = true;
          ref
              .read(agentSpeakingProvider.notifier)
              .setState(true, tailOnEnd: false);
          _log.info(
            '[AUDIO_DOWNLINK] Soft-speaking from agent transcript '
            '(lk.agent.state=${_lastCloudAgentState ?? "null"})',
          );
        }
        unawaited(_armHaloSpeechThenEnsureDownlink());
        return;
      case TranscriptAudioArmDecision.armPhonePrimeOnly:
        _agentTranscriptAudioLatch = true;
        _latchSilentFrames = 0;
        _latchHeardAudible = false;
        _log.info(
          '[AUDIO_DOWNLINK] Transcript latch (no soft-speak UI) '
          'lk.agent.state=${_lastCloudAgentState ?? "null"} — '
          'priming phone WebRTC playout',
        );
        _startPendingReplyAudioPrime();
        return;
    }
  }

  void _startPendingReplyAudioPrime() {
    _pendingReplyAudioPrimer.start(
      isLatchActive: () => _agentTranscriptAudioLatch,
      agentState: () => _lastCloudAgentState,
      heardAudible: () => _latchHeardAudible,
      primeOnce: _primePhoneAgentAudioOnce,
      onShouldClearLatch: clearAgentTranscriptAudioLatch,
      logInfo: _log.info,
      logWarning: _log.warning,
    );
  }

  /// Single prime attempt (session + speaker + native playout).
  Future<void> _primePhoneAgentAudioOnce() async {
    try {
      await LiveKitNativeAudioSession.ensureVoiceSessionActive();
    } catch (e) {
      _log.fine('[AUDIO_DOWNLINK] pending-reply session: $e');
    }
    await _reassertAndroidPhoneSpeakerIfNeeded();
    if (VasCapability.usesCloudAgentSpeech(state.device)) {
      await _enableNativeAgentWebRtcPlayout();
    }
  }

  /// Finish SET_LAYOUT / wave before hybrid WebRTC→LC3 TX starts sharing GATT.
  Future<void> _armHaloSpeechThenEnsureDownlink() async {
    try {
      await ref.read(standbyCoordinatorProvider.notifier).wakeForSpeech();
    } catch (e) {
      _log.fine('[AUDIO_DOWNLINK] wakeForSpeech (non-fatal): $e');
    }
    await _armHaloSpeechPresentationForTts();
    await _ensureHaloCloudDownlink();
  }

  /// Speech layout/wave only when TTS is actually starting — not at idle attach.
  Future<void> _armHaloSpeechPresentationForTts() async {
    final route = ref.read(audioOutputProvider);
    if (!LiveKitConfig.isHaloBleAudioRoute(route) || state.device == null) {
      return;
    }
    try {
      await ref
          .read(displayControllerProvider.notifier)
          .armSpeechPresentationBeforeTx();
    } catch (err) {
      _log.warning('[AUDIO_DOWNLINK] speech_present (tts): $err');
    }
  }

  /// End soft-speaking when PCM proves the reply is done (no agent attr).
  /// Cloud reply pending — phone mic must not restart and steal focus.
  bool get isCloudAgentReplyAudioPending =>
      _agentTranscriptAudioLatch ||
      _lastCloudAgentState == 'thinking' ||
      _lastCloudAgentState == 'speaking';

  void clearAgentTranscriptAudioLatch(String reason) {
    if (!_agentTranscriptAudioLatch && !_haloRtcStreamLatched) {
      _pendingReplyAudioPrimer.cancel();
      return;
    }
    _pendingReplyAudioPrimer.cancel();
    final heardAudible = _latchHeardAudible;
    _agentTranscriptAudioLatch = false;
    _haloRtcStreamLatched = false;
    _latchSilentFrames = 0;
    _latchHeardAudible = false;
    _log.info(
      '[AUDIO_DOWNLINK] Transcript latch cleared ($reason) '
      'lk.agent.state=${_lastCloudAgentState ?? "null"}',
    );
    _dropSoftSpeakIfNothingHeard(heardAudible: heardAudible, reason: reason);
  }

  /// Drop soft-speak if latch closed with no audible audio and never `speaking`.
  void _dropSoftSpeakIfNothingHeard({
    required bool heardAudible,
    required String reason,
  }) {
    if (!_softSpeakArmedByTranscript) {
      return;
    }
    _softSpeakArmedByTranscript = false;
    if (heardAudible || _lastCloudAgentState == 'speaking') {
      return;
    }
    if (!ref.read(agentSpeakingProvider)) {
      return;
    }
    _log.info(
      '[AUDIO_DOWNLINK] Soft-speaking dropped — no audible reply ($reason)',
    );
    ref.read(agentSpeakingProvider.notifier).setState(false, tailOnEnd: false);
  }

  void noteCloudAgentLifecycleState(String agentState) {
    final wasSpeaking = _lastCloudAgentState == 'speaking';
    final wasInterrupted = _bargeInPcmSuppressed;
    _lastCloudAgentState = agentState;
    // `thinking` can follow `listening` at once; the last words still play.
    if (agentState != 'thinking') {
      _cancelHaloReplyTail();
    }
    // Keep transcript latch through speaking; clear when agent is done.
    if (agentState == 'listening') {
      clearAgentTranscriptAudioLatch('agent listening');
      if (_bargeInPcmSuppressed) {
        clearAgentPcmBargeInSuppression('agent listening');
      }
      // Stop LC3 comfort underrun + startPlayback spam after the reply ends.
      // Full on-device: the cloud agent only sends text, so it reports
      // `listening` while our TTS is still speaking the first sentence. A clear
      // then wiped the queued lead-in + first word (1 frame, ~500 ms
      // gap, then mid-speech). Never clear under our own speech.
      final route = ref.read(audioOutputProvider);
      // Local TTS stays "expecting" until its Halo queue has drained. Hybrid
      // cloud audio is not ours, so its end-of-turn clear is unchanged.
      final tts = ref.read(ttsAudioServiceProvider.notifier);
      final localSpeech = tts.isExpectingAgentSpeech;
      // Timing: when `listening` lands relative to this reply's audio.
      // Only meaningful while a reply is playing; skip the join-time
      // `listening` (no reply audio yet).
      final msSinceReply = tts.msSinceReplyAudioStart;
      if (msSinceReply != null || localSpeech) {
        _log.info(
          '[599_TIMING] agent listening +${msSinceReply ?? -1}ms '
          'after reply audio start, '
          'queued=${HaloAudioTxBridge.speechFramesQueued} '
          'localSpeech=$localSpeech',
        );
      }
      if (localSpeech && LiveKitConfig.isHaloBleAudioRoute(route)) {
        _log.info(
          '[HALO_TX] agent listening — keep Halo queue (on-device reply '
          'playing, queued=${HaloAudioTxBridge.speechFramesQueued})',
        );
      } else if (LiveKitConfig.isHaloBleAudioRoute(route) &&
          state.device != null) {
        if (wasSpeaking && !wasInterrupted) {
          _haloReplyTailUntil = DateTime.now().add(
            LiveKitConfig.haloReplyTailWindow,
          );
          _haloReplyTailTimer = Timer(
            LiveKitConfig.haloReplyTailWindow +
                LiveKitConfig.haloReplyTailEncodeSlack,
            () {
              _cancelHaloReplyTail();
              _releaseHaloSpeaker(interrupted: false);
            },
          );
        } else {
          _releaseHaloSpeaker(interrupted: wasInterrupted);
        }
      }
    }
    if (agentState == 'speaking') {
      _pendingReplyAudioPrimer.onAgentSpeaking();
      // Spoken audio arrived — drop any pending "voice unavailable" latch.
      if (ref.mounted) {
        ref
            .read(chatOverlayNotifierProvider.notifier)
            .clearPendingAgentVoiceUnavailableHint();
      }
      unawaited(_reassertAndroidPhoneSpeakerIfNeeded());
      // Phone path: ensure playout is up the moment speaking attr arrives
      // (may have been muted by an earlier focus fight).
      final route = ref.read(audioOutputProvider);
      if (!LiveKitConfig.isHaloBleAudioRoute(route) &&
          VasCapability.usesCloudAgentSpeech(state.device)) {
        unawaited(_enableNativeAgentWebRtcPlayout());
      }
      unawaited(_armHaloSpeechPresentationForTts());
      // Post-barge: keep uplink live so Soniox hears the user while the
      // interrupted cloud turn drains (attr often stays `speaking` for seconds).
      if (!_bargeInPcmSuppressed) {
        _clearHybridUplinkPrefill();
        // Drop any mic chunks buffered while the gate was open during TTS.
        if (_audioBuffer.isNotEmpty) {
          _log.info(
            '[AUDIO] Discarding ${_audioBuffer.length} uplink chunks — '
            'agent speaking',
          );
          _audioBuffer.clear();
        }
      }
      // Fresh speaking turn: allow one silent-tap recovery again.
      _haloTapSilentRetryUsed = false;
      unawaited(_verifyHaloTapReceiving());
    }
  }

  void _releaseHaloSpeaker({required bool interrupted}) {
    if (!ref.mounted) {
      return;
    }
    try {
      ref
          .read(deviceControllerProvider.notifier)
          .releaseHaloSpeakerAfterAgentTurn(interrupted: interrupted);
    } catch (e) {
      _log.fine('[HALO_TX] release after agent turn: $e');
    }
  }

  void _cancelHaloReplyTail() {
    _haloReplyTailTimer?.cancel();
    _haloReplyTailTimer = null;
    _haloReplyTailUntil = null;
  }

  /// Wait for LC3 TX to drain before wave-OFF (GATT contention otherwise).
  void _scheduleHaloSpeechWaveOff() {
    _haloSpeechWaveOffTimer?.cancel();
    _haloSpeechWaveOffAttempts = 0;
    _haloSpeechWaveOffTimer = Timer(
      LiveKitConfig.haloSpeechWaveOffDelay,
      _tryHaloSpeechWaveOff,
    );
  }

  void _cancelHaloSpeechWaveOff() {
    _haloSpeechWaveOffTimer?.cancel();
    _haloSpeechWaveOffTimer = null;
  }

  void _tryHaloSpeechWaveOff() {
    _haloSpeechWaveOffTimer = null;
    if (ref.read(agentSpeakingProvider)) {
      return;
    }
    if (HaloAudioTxBridge.isTransmitting &&
        _haloSpeechWaveOffAttempts <
            LiveKitConfig.haloSpeechWaveOffMaxRetries) {
      _haloSpeechWaveOffAttempts++;
      _haloSpeechWaveOffTimer = Timer(
        LiveKitConfig.haloSpeechWaveOffDelay,
        _tryHaloSpeechWaveOff,
      );
      return;
    }
    ref
        .read(displayControllerProvider.notifier)
        .stopSpeechWave(
          conversationEnding: ref
              .read(conversationCoordinatorProvider.notifier)
              .isEndingAfterGoodbye,
        );
  }

  bool _isBargeInPcmSuppressionActive() {
    if (!_bargeInPcmSuppressed) {
      return false;
    }
    final since = _bargeInPcmSuppressedAt;
    if (since != null &&
        DateTime.now().difference(since) >
            LiveKitConfig.bargeInPcmSuppressMax) {
      // Still the interrupted turn — keep suppressing PCM, but re-nudge the
      // agent into conversing so STT actually listens to the barge utterance.
      if (_lastCloudAgentState == 'speaking') {
        _bargeInPcmSuppressedAt = DateTime.now();
        _log.info(
          '[AUDIO_DOWNLINK] Barge-in suppress held — cloud still speaking',
        );
        unawaited(_nudgeHybridBargeInListening());
        return true;
      }
      clearAgentPcmBargeInSuppression('safety timeout');
      return false;
    }
    return true;
  }

  /// Re-arm cloud STT when barge-in stopped local audio but the agent attr is
  /// still `speaking` (no user transcripts until attention is restored).
  ///
  /// No-op on full on-device (local Whisper STT owns the barge turn).
  Future<void> _nudgeHybridBargeInListening() async {
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }
    if (!_bargeInPcmSuppressed) {
      return;
    }
    if (_hybridBargeListenNudgeCount >= 3) {
      return;
    }
    final last = _hybridBargeListenNudgeAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _hybridBargeListenNudgeAt = DateTime.now();
    _hybridBargeListenNudgeCount++;
    _log.info(
      '[AUDIO] Hybrid barge listen nudge '
      '#$_hybridBargeListenNudgeCount (cloud still speaking)',
    );
    try {
      ref
          .read(micMutingServiceProvider.notifier)
          .forceOpenForVoiceResume(reason: 'hybrid_barge_nudge');
    } catch (_) {}
    try {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .refreshUserSpeakingFallback();
    } catch (_) {}
    final rpc = ref.read(agentRpcClientProvider.notifier);
    try {
      final interruptResult = await rpc.interruptAgent();
      _log.info('[AUDIO] Hybrid barge interrupt nudge: $interruptResult');
      if (_hybridManualTurnDetectionOrNull() == null) {
        final result = await rpc.setAttention(
          AgentAttentionState.conversing,
          speakOnFailure: false,
        );
        _log.info('[AUDIO] Hybrid barge listen nudge conversing: $result');
      }
    } catch (e) {
      _log.warning('[AUDIO] Hybrid barge listen nudge failed: $e');
    }
  }

  void _onRtcAudioFrame(AudioFrame frame) {
    final data = frame.data;
    if (data.isEmpty) {
      return;
    }

    final route = ref.read(audioOutputProvider);
    if (!LiveKitConfig.isHaloBleAudioRoute(route)) {
      return;
    }

    if (_isBargeInPcmSuppressionActive()) {
      return;
    }

    if (ref.read(audioSwitchingStatusProvider)) {
      return;
    }

    final rate = frame.sampleRate;
    final samples = data.length ~/ 2;
    if (samples == 0 || rate <= 0) {
      return;
    }

    if (!_rtcRendererFirstFrameLogged) {
      _rtcRendererFirstFrameLogged = true;
      const expected = LiveKitConfig.rtcRendererSampleRate;
      const haloLc3 = DeviceController.haloSpeakerLc3SampleRateHz;
      final firstPeak = _pcmPeakAbs(data);
      if (rate == expected && rate == haloLc3) {
        _log.info(
          '[AUDIO_DOWNLINK] Renderer first frame: ${rate}Hz, '
          'len=${data.length}, peak=$firstPeak',
        );
      } else {
        _log.warning(
          '[AUDIO_DOWNLINK] Renderer first frame: ${rate}Hz, len=${data.length} '
          '(expected $expected Hz for Halo LC3 $haloLc3 Hz)',
        );
      }
    }

    final peak = _pcmPeakAbs(data);
    final wasAgentSpeaking = ref.read(agentSpeakingProvider);
    final isSpeech = peak >= LiveKitConfig.rtcPcmSpeechStartThreshold;
    final audible = peak >= LiveKitConfig.rtcPcmSilenceThreshold;

    // A dead track (focus loss / agent republish) still delivers frames —
    // all zeros — so the arrival watchdog never fires. Recover on silence.
    if (_lastCloudAgentState == 'speaking') {
      if (audible) {
        _speakingZeroSignalFrames = 0;
      } else if (++_speakingZeroSignalFrames >=
          LiveKitConfig.haloTapZeroSignalFrameLimit) {
        _speakingZeroSignalFrames = 0;
        _log.warning(
          '[AUDIO_DOWNLINK] Agent speaking but tap delivers pure silence '
          '(${LiveKitConfig.haloTapZeroSignalFrameLimit} frames, peak=$peak) '
          '— restarting agent track and re-attaching tap',
        );
        unawaited(_recoverDeadAgentAudioTrack());
        return;
      }
    } else {
      _speakingZeroSignalFrames = 0;
    }

    // Missed `listening` attr: drop a latch that only silence is holding open.
    // After real TTS was heard, cut much sooner (~800 ms) so rainbow/UI end.
    if (_agentTranscriptAudioLatch && _lastCloudAgentState != 'speaking') {
      if (audible) {
        _latchSilentFrames = 0;
        _latchHeardAudible = true;
      } else {
        final limit = _latchHeardAudible
            ? LiveKitConfig.agentLatchPostSpeechSilentFrameLimit
            : LiveKitConfig.agentLatchSilentFrameLimit;
        if (++_latchSilentFrames >= limit) {
          clearAgentTranscriptAudioLatch(
            _latchHeardAudible
                ? 'post-speech silence'
                : 'silent stream (no audible)',
          );
        }
      }
    }

    // The reply is over for the UI, but its last words are still arriving:
    // send them to Halo without touching the speaking state.
    final tailUntil = _haloReplyTailUntil;
    if (tailUntil != null && DateTime.now().isBefore(tailUntil)) {
      _forwardAgentPcmToHalo(data, rate);
      return;
    }

    final cloudSpeaking =
        _lastCloudAgentState == 'speaking' || _agentTranscriptAudioLatch;

    // Ignore residual PCM after cloud leaves speaking (avoids ghost turns).
    if (!cloudSpeaking && !wasAgentSpeaking && !_haloRtcStreamLatched) {
      return;
    }

    // Renew speaking on silence only while the cloud ATTR says speaking —
    // latch-only + silent frames otherwise wedges the rainbow forever when
    // lk.agent.state never arrives.
    final attrSpeaking = _lastCloudAgentState == 'speaking';
    if (cloudSpeaking && (isSpeech || audible)) {
      ref
          .read(agentSpeakingProvider.notifier)
          .onPcmReceived(tail: LiveKitConfig.rtcPcmSpeakingTail);
    } else if (attrSpeaking &&
        wasAgentSpeaking &&
        (isSpeech || _haloRtcStreamLatched)) {
      ref
          .read(agentSpeakingProvider.notifier)
          .onPcmReceived(tail: LiveKitConfig.rtcPcmSpeakingTail);
    } else if (isSpeech && wasAgentSpeaking) {
      ref
          .read(agentSpeakingProvider.notifier)
          .onPcmReceived(tail: LiveKitConfig.rtcPcmSpeakingTail);
    } else if (!wasAgentSpeaking &&
        !_haloRtcStreamLatched &&
        peak < LiveKitConfig.rtcPcmSilenceThreshold) {
      return;
    }

    final agentSpeaking = wasAgentSpeaking || (isSpeech && cloudSpeaking);
    if (audible && cloudSpeaking) {
      _haloRtcStreamLatched = true;
      _latchHeardAudible = true;
    } else if (!cloudSpeaking) {
      _haloRtcStreamLatched = false;
    }

    final forwardToHalo =
        cloudSpeaking && (agentSpeaking || audible || _haloRtcStreamLatched);
    if (!forwardToHalo) {
      return;
    }

    _pcmPacketCount++;
    _pcmLastFrameAt = DateTime.now();
    if (_pcmPacketCount == 1 || _pcmPacketCount % 50 == 1) {
      _log.info(
        '[AUDIO_DOWNLINK] Halo RX #$_pcmPacketCount | len=${data.length} | '
        'rate=${rate}Hz | peak=$peak',
      );
    }

    if (_haloPlaybackNeedsRearm) {
      _haloPlaybackNeedsRearm = false;
      unawaited(
        ref
            .read(deviceControllerProvider.notifier)
            .ensureHaloSpeakerPlayback(forcePlaybackRearm: true),
      );
    }

    _forwardAgentPcmToHalo(data, rate);
  }

  void _forwardAgentPcmToHalo(Uint8List data, int rate) {
    // Loudness conditioning lives in enqueueHaloSpeakerAudio so hybrid /
    // hybrid Halo TTS share one wire path with on-device TTS.
    ref
        .read(deviceControllerProvider.notifier)
        .enqueueHaloSpeakerAudio(
          data,
          inputSampleRate: rate,
          conditionLoudness: true,
        );
  }

  // ===========================================================================
  // Audio route changes
  // ===========================================================================

  /// Restarts the remote track's receive path (a wedged one streams zeros)
  /// and force re-attaches the Halo tap.
  Future<void> _recoverDeadAgentAudioTrack() async {
    await _refreshAgentAudioTrackForRouteSwitch();
    await _ensureHaloCloudDownlink(forceReattach: true);
  }

  Future<void> _refreshAgentAudioTrackForRouteSwitch() async {
    final track = _findAgentRemoteAudioTrack();
    if (track == null) {
      return;
    }
    try {
      _log.info(
        '[AUDIO_ROUTE] Restarting agent WebRTC track after route switch',
      );
      await track.stop();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await track.start();
    } catch (e) {
      _log.fine('[AUDIO_ROUTE] Agent track restart non-fatal: $e');
    }
  }

  Future<void> _handleAudioRouteChange(String route) async {
    _log.info('[AUDIO_ROUTE] → $route');

    final haloLinked = state.device?.type == BrilliantDeviceType.halo;
    LiveKitNativeAudioSession.setHaloBleAudioOutput(
      haloLinked && LiveKitConfig.isHaloBleAudioRoute(route),
    );

    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }

    await LiveKitNativeAudioSession.ensureVoiceSessionActive();

    // Mute/unmute remote tracks based on route
    if (_room != null) {
      final shouldMute = LiveKitConfig.isMutedAudioRoute(route);
      for (final p in _room!.remoteParticipants.values) {
        for (final t in p.audioTrackPublications) {
          if (t.track != null) {
            if (shouldMute) {
              t.track!.stop();
            } else {
              t.track!.start();
            }
          }
        }
      }
    }

    if (!LiveKitConfig.isHaloBleAudioRoute(route)) {
      _log.info('[AUDIO_ROUTE] Switching to phone/mute — disabling Halo tap');
      await _detachAgentAudioDownlink();
      // Stop Halo LC3 TX so phone TTS is not racing BLE audio.
      try {
        await ref
            .read(deviceControllerProvider.notifier)
            .stopHaloSpeakerOutput();
      } catch (e) {
        _log.fine('[AUDIO_ROUTE] stopHaloSpeakerOutput non-fatal: $e');
      }
      // Unstick volume=0 left from Halo mute — required for Android phone
      // speakers after leaving glasses route (fullOnDevice local TTS + cloud).
      if (!LiveKitConfig.isMutedAudioRoute(route)) {
        await _setAgentRemoteNativePlayout(true);
      }
      if (VasCapability.usesCloudAgentSpeech(state.device) &&
          LiveKitConfig.usesNativeAgentWebRtcPlayout(
            route: route,
            hasConnectedDevice: state.device != null,
          )) {
        await _enableNativeAgentWebRtcPlayout();
      }
    } else {
      // Don't require isCaptureSessionActive — hybrid track can arrive earlier.
      _log.info('[AUDIO_ROUTE] Switching to Halo — mute phone + PCM tap');
      final switchingFromNativePlayout = _rtcRendererCancel == null;
      if (switchingFromNativePlayout) {
        await _refreshAgentAudioTrackForRouteSwitch();
      }
      await _ensureHaloCloudDownlink();
    }
  }

  // RPC helpers removed — all calls delegated to AgentRpcClient.

  /// After Android notification / call audio-focus loss, re-assert session and
  /// kick WebRTC playout so agent audio does not stay silent.
  Future<void> recoverAfterAudioFocusInterruption(String reason) async {
    if (AudioFocusRecovery.isRecoverSuppressed) {
      _log.fine('[AudioFocus] LiveKit recover skipped — suppressed ($reason)');
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (_room?.connectionState != ConnectionState.connected) {
      return;
    }

    _log.info('[AudioFocus] LiveKit recover ($reason)');
    await LiveKitNativeAudioSession.ensureVoiceSessionActive();

    final route = ref.read(audioOutputProvider);
    if (route == AudioConstants.speaker && Platform.isAndroid) {
      await _reassertAndroidPhoneSpeakerIfNeeded();
    }

    if (LiveKitConfig.isMutedAudioRoute(route)) {
      return;
    }

    if (LiveKitConfig.isHaloBleAudioRoute(route)) {
      // Focus loss can unmute the phone and wedge the track's receive path
      // (tap streams zeros forever) — restart the track and rebind.
      try {
        await _recoverDeadAgentAudioTrack();
      } catch (e) {
        _log.fine('[AudioFocus] Halo downlink recover: $e');
      }
      return;
    }

    if (VasCapability.usesCloudAgentSpeech(state.device) &&
        LiveKitConfig.usesNativeAgentWebRtcPlayout(
          route: route,
          hasConnectedDevice: state.device != null,
        )) {
      // Hard restart after real focus loss / glassless mic pause mid-reply.
      final hardRecover =
          reason == 'interruption_end' ||
          reason == 'probe_after_loss' ||
          reason.startsWith('glassless_mic_');
      if (hardRecover) {
        await _refreshAgentAudioTrackForRouteSwitch();
      }
      await _enableNativeAgentWebRtcPlayout();
      await _reassertAndroidPhoneSpeakerIfNeeded();
    }
  }

  // ===========================================================================
  // Agent output mode sync (chat overlay)
  // ===========================================================================

  void _restoreAgentOutputModeOnChatClose(bool chatIsOpen) {
    if (_room?.connectionState != ConnectionState.connected) {
      return;
    }
    if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
      return;
    }

    // Only restore audio when the overlay CLOSES.
    if (chatIsOpen) {
      return;
    }

    final route = ref.read(audioOutputProvider);
    final restoreMode = LiveKitConfig.isHaloBleAudioRoute(route)
        ? LiveKitConfig.agentAudioOutputMode
        : AgentOutputMode.audioWebRtc;
    _log.info(
      '[CHAT] Chat closed — restoring ${restoreMode.value} output mode',
    );
    ref
        .read(agentRpcClientProvider.notifier)
        .setOutputMode(restoreMode)
        .catchError((Object e) {
          _log.warning('[CHAT] Failed to restore agent output mode: $e');
          return '';
        })
        .ignore();
  }

  // Abstract cross-mixin stubs — implemented in other mixins
  Future<void> _startPeriodicPhotoCapture(BrilliantDevice device);
  UserPrefs get _userPrefs;
  void _onHybridBargeInTurnBoundary();
  void _resetCloudTranscriptOnWake();
  // ignore: unused_element
  String? get _sessionId;
  // ignore: unused_element
  set _sessionId(String? v);
  // ignore: unused_element
  DateTime? get _sessionStart;
  // ignore: unused_element
  set _sessionStart(DateTime? v);
}
