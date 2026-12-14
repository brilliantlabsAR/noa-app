part of 'package:noa/controllers/display_controller.dart';

/// Hard recovery and recovery after a BLE reconnect.
mixin _DisplayRecoveryMixin on _$DisplayController, _DisplayStateMixin {
  void _scheduleHardRecover(String reason) {
    if (_hardRecoverScheduled) {
      _log.fine('[Display] hardRecover already scheduled — $reason');
      return;
    }
    _hardRecoverScheduled = true;
    _commandQueue.enqueueUnawaited('hardRecover', () async {
      try {
        _contentHold.release();
        _log.warning('[Display] hardRecover: $reason');
        await _hardRecoverImpl();
      } finally {
        _hardRecoverScheduled = false;
      }
    });
  }

  /// Deterministic pipeline reset — CLEAR sprites, textLayout, restore UI pref.
  Future<void> _hardRecoverImpl() async {
    final device = _haloDisplayDevice();
    if (device == null) {
      return;
    }
    final bus = ref.read(haloDeviceBusProvider.notifier);
    _revertTimer?.cancel();
    _displayState = _DisplayState.idle;
    _currentLayout = null;
    _currentKind = null;

    try {
      await bus.send(
        device,
        DeviceProtocolFlags.clearImageSpriteFlag,
        TxCode(value: 0).pack(),
      );
      await Future<void>.delayed(DisplayLayoutDelays.afterSetLayoutBeforeClear);
      await bus.send(
        device,
        DeviceProtocolFlags.clearTextSpriteFlag,
        TxCode(value: 0).pack(),
      );
      await Future<void>.delayed(DisplayLayoutDelays.afterSetLayoutBeforeClear);
    } catch (e) {
      _log.warning('[Display] hardRecover clear: $e');
    }

    await _setLayout(HaloLayout.textLayout);
    await Future<void>.delayed(DisplayLayoutDelays.afterRecoverLayout);
    await _restoreUiAfterImageRecovery();
  }

  /// Clears stale on-glasses UI after BLE reconnect (Lua "disconnected" /
  /// "reconnected" text, partial TSB/ISB) and pushes phone-owned status text.
  Future<void> recoverAfterBleReconnect() async {
    return _enqueueDisplay(
      'recoverAfterBleReconnect',
      _recoverAfterBleReconnectImpl,
      priority: DisplayTransactionPriority.urgent,
    );
  }

  Future<void> _recoverAfterBleReconnectImpl() async {
    final device = _haloDisplayDevice();
    if (device == null) {
      final bt = ref.read(bluetoothControllerProvider);
      final bound = ref.read(deviceControllerProvider).device;
      _log.warning(
        '[Display] recoverAfterBleReconnect skipped — '
        'bt=${bt.connectionState.name} glassless='
        '${ref.read(glasslessModeNotifierProvider)} '
        'device=${bound?.type.name ?? "null"}',
      );
      return;
    }

    if (_audioTxOwnsGatt()) {
      _log.info(
        '[Display] recoverAfterBleReconnect skipped — Audio TX owns GATT',
      );
      return;
    }
    _log.info('[Display] recoverAfterBleReconnect: syncing glasses UI');
    resetForNewSession();
    // Lua may have restarted with the link; [enterCapturingState] re-fills
    // the avatar slot once the session is idle again.
    _avatarCachedKey = null;

    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.clearImageSpriteFlag,
            TxCode(value: 0).pack(),
          );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.clearTextSpriteFlag,
            TxCode(value: 0).pack(),
          );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    } catch (e) {
      _log.warning('[Display] recoverAfterBleReconnect sprite clear: $e');
    }

    final vasPhase = ref.read(voiceActivityServiceProvider).phase;
    final sessionLoading = ref
        .read(vasSessionModelCoordinatorProvider)
        .isLoadInProgress;
    final prefetchRunning = ref.read(modelPrefetchRunningProvider);
    final modelsReady = areVasSessionModelsReady(
      ref.read(modelRegistryProvider),
    );
    final stillBootingModels =
        !modelsReady ||
        sessionLoading ||
        prefetchRunning ||
        vasPhase == VoiceActivityPhase.inactive ||
        vasPhase == VoiceActivityPhase.loading;

    if (stillBootingModels) {
      await _sendHudChromeImpl(
        HaloIdleChrome.status('Connecting...', persist: true),
      );
    } else if (vasPhase == VoiceActivityPhase.ready ||
        vasPhase == VoiceActivityPhase.listening ||
        vasPhase == VoiceActivityPhase.conversing) {
      if (_conversingRainbowHold) {
        await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
        await _sendSpeechWave(mode: 2);
        await _sendHudChromeImpl(
          const HudChromeRequest(
            text: 'Listening',
            capturingDot: false,
            kind: HaloDisplayKind.speech,
            persist: true,
          ),
        );
      } else {
        await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
        await _sendSpeechWave(mode: 0);
        await _sendHudChromeImpl(
          const HudChromeRequest(
            text: '',
            capturingDot: false,
            kind: HaloDisplayKind.speech,
            persist: true,
          ),
        );
      }
    } else {
      await _sendHudChromeImpl(
        HaloIdleChrome.status('Connecting...', persist: true),
      );
    }
  }

  /// Clears partial ISB on device (must be in imageLayout), then busts Lua's
  /// layout cache via textLayout → speechLayout.
  @override
  Future<void> _recoverImagePipeline({
    required BrilliantDevice device,
    required HaloDeviceBus bus,
    HaloLayout clearOnLayout = HaloLayout.imageLayout,
  }) async {
    _log.warning(
      '[Display] recoverImagePipeline: clearing ISB on ${clearOnLayout.name}',
    );
    // A picture sent beside Noa's voice: the clear must get through Audio TX
    // too, and the glass goes back to the speech HUD, not the idle chrome.
    final overSpeech = _imageOverSpeech;
    _imageOverSpeech = false;
    _revertTimer?.cancel();
    _displayState = _DisplayState.idle;
    _currentLayout = null;

    // A failed image can leave a half-built 0x52 message on the glasses that
    // swallows every later image; CLEAR_ISB (0x53) does not touch it.
    await bus.resetDeviceAccumulator(
      device,
      DeviceProtocolFlags.imageSpriteFlag,
    );

    try {
      await _setLayout(clearOnLayout, overSpeech: overSpeech);
      await Future.delayed(DisplayLayoutDelays.afterRecoverClear);
      await bus.send(
        device,
        DeviceProtocolFlags.clearImageSpriteFlag,
        TxCode(value: 0).pack(),
        trafficClass: overSpeech ? BleTrafficClass.control : null,
      );
      await Future.delayed(DisplayLayoutDelays.afterRecoverClear);
    } catch (e) {
      _log.warning('[Display] recoverImagePipeline clear: $e');
    }

    if (overSpeech) {
      if (ref.read(agentSpeakingProvider)) {
        _displayState = _DisplayState.agentSpeaking;
      }
      _currentLayout = null;
      await _applyVisualState();
      _log.info('[Display] recoverImagePipeline: done — speech HUD restored');
      return;
    }

    try {
      await _setLayout(HaloLayout.textLayout);
      await Future.delayed(DisplayLayoutDelays.afterRecoverLayout);
    } catch (e) {
      _log.warning('[Display] recoverImagePipeline layout: $e');
    }

    await _restoreUiAfterImageRecovery();
    _log.info('[Display] recoverImagePipeline: done — ready for next image');
  }

  /// Fast UI restore after ISB failure — avoids [enterCapturingState] /
  /// [resetForNewSession], which cancel queued display work (marathon, encounter).
  Future<void> _restoreUiAfterImageRecovery() async {
    _currentLayout = null;
    try {
      await _restoreIdleChrome();
      _log.info('[Display] restoreUi: idle chrome');
    } catch (e) {
      _log.warning('[Display] restoreUi failed: $e');
    }
  }
}
