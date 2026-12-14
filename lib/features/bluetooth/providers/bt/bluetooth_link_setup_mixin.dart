part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// After the BLE link is up: post-connection setup and starting or
/// recovering LiveKit.
mixin _BluetoothLinkSetupMixin
    on _$BluetoothController, BluetoothOperationsMixin {
  // ============ Internal Helpers ============

  @override
  Future<bool> _checkForSystemConnectedDevice(String deviceId) async {
    if (_isLinkedToPairedDevice(deviceId: deviceId)) {
      _log.fine('System device check skipped — already linked to $deviceId');
      return true;
    }

    return await BluetoothDeviceManager.checkForSystemConnectedDevice(
      deviceId,
      autoConnect: true,
      onDeviceFound: (device, deviceId) async {
        if (!_canRunBleSessionSetup()) {
          _log.info(
            'Auth not ready — ignoring system-connected device $deviceId',
          );
          return;
        }

        if (_isLinkedToPairedDevice(deviceId: deviceId)) {
          _log.fine(
            'Ignoring duplicate system-connected callback for $deviceId',
          );
          return;
        }

        _lastConnectionWasSilent = true;

        // Ensure connection monitoring is established
        await _connectionSubscription?.cancel();
        _connectedDevice = device;
        _syncDeviceControllerBleLink(true);
        _connectionSubscription = device.connectionState.listen(
          (event) => _handleConnectionStateChange(event.state, event),
          onError: (error) =>
              _log.severe("Connection monitoring error: $error"),
        );
        _safeUpdateState(
          (s) => s.copyWith(
            connectedDevice: device,
            connectionState: BluetoothConnectionState.checking,
            lastConnectionTime: DateTime.now(),
          ),
        );
        await _performPostConnectionSetup(device);
      },
    );
  }

  Future<BrilliantScannedDevice?> _scanForDeviceWithTimeout(
    String deviceId, {
    required Duration timeout,
  }) async {
    try {
      _log.info(
        'Scanning for device $deviceId (timeout: ${timeout.inSeconds}s)',
      );

      BrilliantScannedDevice? foundDevice;

      await _scanner.ensureScanStopped();

      final scanStream = _scanner.startScanning(
        timeout: timeout,
        autoStop: true,
      );

      await for (final device in scanStream) {
        if (device.device.remoteId.toString() == deviceId) {
          foundDevice = device;
          break;
        }
      }

      return foundDevice;
    } catch (error) {
      _log.warning('Scan for $deviceId failed: $error');
      return null;
    }
  }

  /// Tiered targeted scan for auto-reconnect (5s → 12s → 20s).
  @override
  Future<BrilliantScannedDevice?> _tieredScanForDevice(String deviceId) async {
    if (_isLinkedToPairedDevice(deviceId: deviceId)) {
      _log.fine('Reconnect scan skipped — already linked to $deviceId');
      return null;
    }

    const tiers = [
      BluetoothConstants.reconnectScanTier1,
      BluetoothConstants.reconnectScanTier2,
      BluetoothConstants.reconnectScanTier3,
    ];

    for (var i = 0; i < tiers.length; i++) {
      _log.info('Reconnect scan tier ${i + 1}/${tiers.length} for $deviceId');
      final found = await _scanForDeviceWithTimeout(
        deviceId,
        timeout: tiers[i],
      );
      if (found != null) {
        return found;
      }
    }

    _log.warning('Device not found during tiered auto-reconnect scan');
    return null;
  }

  /// @deprecated Use [_tieredScanForDevice] for reconnect paths.
  @override
  Future<BrilliantScannedDevice?> _quickScanForDevice(String deviceId) async {
    return _scanForDeviceWithTimeout(
      deviceId,
      timeout: BluetoothConstants.quickScanTimeout,
    );
  }

  /// True when [connectedDevice] matches the paired/target id and BLE is up.
  @override
  bool _isLinkedToPairedDevice({String? deviceId}) {
    if (DfuService.isAwaitingHaloPostUpdateReconnect) {
      return false;
    }

    final linked = state.connectedDevice ?? _connectedDevice;
    if (linked == null) {
      return false;
    }
    final linkedId = linked.device.remoteId.str;
    final targetId = deviceId ?? state.pairedDeviceId;
    if (targetId.isEmpty || linkedId != targetId) {
      return false;
    }
    switch (state.connectionState) {
      case BluetoothConnectionState.disconnected:
      case BluetoothConnectionState.offline:
      case BluetoothConnectionState.error:
        return false;
      case BluetoothConnectionState.connected:
      case BluetoothConnectionState.checking:
      case BluetoothConnectionState.connecting:
      case BluetoothConnectionState.scanning:
      case BluetoothConnectionState.uploading:
      case BluetoothConnectionState.firmwareUpdating:
      case BluetoothConnectionState.sleeping:
      case BluetoothConnectionState.deviceReset:
        return true;
    }
  }

  @override
  Future<void> _performPostConnectionSetup(BrilliantDevice device) async {
    if (_isPerformingPostConnectionSetup) {
      // Info, not fine: a skipped setup leaves the version check to time out.
      _log.info(
        "Post-connection setup already in progress — skipped "
        "(epoch=$_bleSetupEpoch)",
      );
      return;
    }

    // ── Auth guard ────────────────────────────────────────────────────────────
    // After logout the router navigates to /login but the BT auto-reconnect
    // can still fire — we must not upload scripts or initialise LiveKit when
    // there is no session, or LiveKit will crash with "User not logged in".
    final authState = ref.read(appStateManagerProvider);
    if (!authState.isLoggedIn) {
      _log.info(
        "Post-connection setup skipped — user not logged in (authStatus=${authState.authStatus})",
      );
      await _releasePrematureBleConnection(
        'authStatus=${authState.authStatus}',
      );
      return;
    }

    if (_isGlasslessBleBypass()) {
      _log.info('Post-connection setup skipped — Phone mode active');
      await _releasePrematureBleConnection('phone mode');
      return;
    }

    _isPerformingPostConnectionSetup = true;
    final setupEpoch = _bleSetupEpoch;

    try {
      _log.info("Performing post-connection setup");

      // Firmware may still be enabling notify/TX after system-device connect.
      final haloPostUpdateResume = _isHaloPostUpdateDfuActive();
      final settleDelay = haloPostUpdateResume
          ? const Duration(milliseconds: 1200)
          : const Duration(milliseconds: 200);
      await Future.delayed(settleDelay);
      if (!_isBleSetupEpochCurrent(setupEpoch) || _isGlasslessBleBypass()) {
        _log.info('Post-connection setup aborted after settle delay');
        await _releasePrematureBleConnection('phone mode');
        return;
      }

      // Check if this is completing a Halo firmware update (re-read after setup).
      var isHaloPostUpdate = _isHaloPostUpdateDfuActive();

      if (isHaloPostUpdate) {
        _log.info("Performing post-update setup for Halo device");

        // Transition to "Uploading scripts..." phase
        DfuService.updateToUploadingScriptsPhase();
      }

      if (ref.mounted) {
        ref.read(modelPrefetchCoordinatorProvider).startPrefetchIfNeeded();
      }

      // Perform post-connection setup on frame device controller
      final frameController = ref.read(deviceControllerProvider.notifier);
      final setupSucceeded = await frameController
          .performPostConnectionSetup(
            device,
            isBleLinkDown: _isBleLinkDown,
            onHaloFirmwareUpdateSucceeded: _handleHaloFirmwareUpdateSucceeded,
            onAbandonHaloPostUpdateReconnect:
                abandonHaloPostUpdateReconnectWait,
          )
          .timeout(
            const Duration(seconds: 90),
            onTimeout: () {
              throw TimeoutException(
                'Post-connection setup timed out after 90 seconds',
              );
            },
          );

      if (!_isBleSetupEpochCurrent(setupEpoch)) {
        _log.info('Post-connection setup superseded — skipping finalize');
        return;
      }

      if (setupSucceeded) {
        _replSetupRetryCount = 0;
      }

      if (!setupSucceeded) {
        _log.info(
          'Post-connection setup incomplete — deferring connected/LiveKit finalize',
        );
        _scheduleSetupReconnectAfterInterrupt();
        return;
      }

      if (_isBleLinkDownDuringHaloPostUpdate()) {
        _log.info(
          'Halo post-update setup paused — link down, scheduling reconnect',
        );
        _scheduleSetupReconnectAfterInterrupt();
        return;
      }

      if (!_isBleSetupEpochCurrent(setupEpoch) || _isGlasslessBleBypass()) {
        _log.info(
          'Phone mode enabled during setup — skipping Halo session init',
        );
        await _releasePrematureBleConnection('phone mode');
        return;
      }

      // Halo mcumgr update finished inside setup — device is rebooting. Do not
      // mark connected or start LiveKit until BLE reconnects after reboot.
      if (DfuService.isAwaitingHaloPostUpdateReconnect) {
        _log.info(
          'Halo firmware applied — pausing setup until reboot reconnect',
        );
        _syncHaloDfuWaitUi();
        return;
      }

      isHaloPostUpdate = _isHaloPostUpdateDfuActive();

      // Guard against races: skip only when the device truly changed or setup
      // was abandoned. Brief offline during Halo DFU reboot is expected.
      final currentState = state.connectionState;
      final stillSameDevice =
          state.connectedDevice?.device.remoteId.str ==
              device.device.remoteId.str ||
          _connectedDevice?.device.remoteId.str == device.device.remoteId.str;
      final dfuActive = DfuService.currentState.isDfuTransition;
      final briefDisconnectDuringSetup =
          stillSameDevice &&
          dfuActive &&
          (currentState == BluetoothConnectionState.offline ||
              currentState == BluetoothConnectionState.disconnected);

      if (!briefDisconnectDuringSetup &&
          (currentState == BluetoothConnectionState.disconnected ||
              currentState == BluetoothConnectionState.offline ||
              currentState == BluetoothConnectionState.error ||
              !stillSameDevice)) {
        _log.info(
          "Skipping connected state update; state changed to $currentState (sameDevice=$stillSameDevice)",
        );
        return;
      }

      // Save peripheral for iOS state restoration
      if (Platform.isIOS) {
        await _iosBtManager.savePeripheralIdentifier(
          device.device.remoteId.str,
          name: device.device.advName,
        );
      }

      final deviceSetupComplete = _canRecoverLiveKitVoiceSession();
      final showConnectionUi = !_lastConnectionWasSilent;

      if (VasCapability.isSupported(device)) {
        if (deviceSetupComplete && !isHaloPostUpdate) {
          _log.info(
            '[BT] VAS device ready — connecting NOA (models gate voice pipeline after join)',
          );
          if (showConnectionUi) {
            final device = state.connectedDevice ?? _connectedDevice;
            advanceModalAfterDeviceSetupReady(
              btStatus: ref.read(bluetoothStatusProvider.notifier),
              promoteToFullyConnected:
                  shouldPromoteModalToConnectedAfterDeviceSetup(
                    connectedDevice: device,
                    manuallyDisconnected: ref
                        .read(liveKitControllerProvider)
                        .manuallyDisconnected,
                    roomStatus: ref.read(liveKitControllerProvider).roomStatus,
                    voiceSessionMode: ref
                        .read(liveKitControllerProvider)
                        .voiceSessionMode,
                    registry: ref.read(modelRegistryProvider),
                  ),
              isVasHaloDevice:
                  device != null && VasCapability.isSupported(device),
            );
          }
        } else if (showConnectionUi) {
          _log.info('[BT] VAS device — firmware or script setup in progress');
          ref
              .read(bluetoothStatusProvider.notifier)
              .setState(ModalDisplayState.checking);
        }
      } else if (showConnectionUi) {
        ref
            .read(bluetoothStatusProvider.notifier)
            .setState(ModalDisplayState.connected);
      }

      // Update state to connected BEFORE display recover so the display gate
      // sees a live link (matches silent-reconnect promote path).
      _safeUpdateState(
        (s) => s.copyWith(
          connectionState: BluetoothConnectionState.connected,
          errorMessage: null,
        ),
      );

      // Sync glasses display after reconnect — clears stale "disconnected" /
      // "reconnected" Lua text and partial sprite state from the prior session.
      if (device.type == BrilliantDeviceType.halo) {
        try {
          await ref
              .read(displayControllerProvider.notifier)
              .recoverAfterBleReconnect();
        } catch (e) {
          _log.warning('[BT] recoverAfterBleReconnect failed (non-fatal): $e');
        }
      }

      // Stop periodic system check since device is now connected
      _stopIosReconnectPoll();

      // Update app state - mark as Bluetooth connected
      ref
          .read(appStateManagerProvider.notifier)
          .updateBluetoothStatus(
            status: AppBluetoothStatus.connected,
            deviceName: device.device.advName,
          );

      if (!_lastConnectionWasSilent) {
        ref.read(bleConnectionSoundServiceProvider).playConnected();
      }

      _log.info("Post-connection setup completed");

      // If this was a Halo firmware update, close the modal and clear DFU state
      if (isHaloPostUpdate) {
        _log.info(
          "Halo firmware update flow complete - closing modal and clearing DFU state",
        );

        cancelHaloPostUpdateReconnect();
        // Clear DFU state
        DfuService.clearDfuTransition();

        // Close modal
        ref.read(bluetoothStatusProvider.notifier).hide();
      }

      if (_isGlasslessBleBypass()) {
        _log.info('Phone mode active — skipping LiveKit initialize after BLE');
        return;
      }

      if (!_canRecoverLiveKitVoiceSession()) {
        _log.info(
          'Deferring LiveKit — device scripts still uploading or Lua not live',
        );
        _pendingLiveKitInitDevice = device;
        Future.microtask(
          () => unawaited(_completePendingLiveKitInitIfNeeded()),
        );
        return;
      }

      _pendingLiveKitInitDevice = null;
      await _initializeLiveKitAfterBleSetup(device);
      _scheduleNoaConnectRecoveryIfNeeded(device);

      // Glass / LiveKit capture — prompt mic + camera if still missing (after
      // native audio teardown from any prior session has finished).
      unawaited(PermissionService().requestGlassesPermissions());
    } catch (error) {
      _log.severe("Post-connection setup failed: $error");

      if (_isBleDisconnectError(error)) {
        _log.info(
          'Post-connection setup interrupted by disconnect — will retry',
        );
        _scheduleSetupReconnectAfterInterrupt();
        return;
      }

      if (HaloChargingProbeFrames.isReplFirmwareCheckFailure(error) &&
          _scheduleReplSetupRetry(device)) {
        return;
      }

      // Convert to user-friendly error message
      final friendlyError = _getUserFriendlyErrorMessage(error);

      // Set modal error state
      ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);

      _safeUpdateState(
        (s) => s.copyWith(
          connectionState: BluetoothConnectionState.error,
          errorMessage: friendlyError,
        ),
      );
    } finally {
      if (_isBleSetupEpochCurrent(setupEpoch)) {
        _isPerformingPostConnectionSetup = false;
      }
      // Reset reconnection flag since connection attempt completed (success or failure)
      _isReconnecting = false;
    }
  }

  @override
  Future<void> _completePendingLiveKitInitIfNeeded() async {
    if (_liveKitInitInFlight) {
      return;
    }

    final device =
        _pendingLiveKitInitDevice ?? _connectedDevice ?? state.connectedDevice;
    if (device == null) {
      return;
    }
    if (!ref.mounted || _isGlasslessBleBypass()) {
      return;
    }

    if (!ref.mounted) {
      return;
    }

    // Hot reload can drop _pendingLiveKitInitDevice while BLE stays linked.
    final pending = _pendingLiveKitInitDevice != null;
    if (!pending) {
      if (state.connectionState != BluetoothConnectionState.connected) {
        if (state.connectionState == BluetoothConnectionState.checking &&
            _canRecoverLiveKitVoiceSession()) {
          await _promoteBleConnectedAfterSilentReconnect(device);
        }
        if (state.connectionState != BluetoothConnectionState.connected) {
          return;
        }
      }
      final lk = ref.read(liveKitControllerProvider);
      if (lk.manuallyDisconnected) {
        return;
      }
      if (lk.roomStatus == RoomConnectionStatus.connected &&
          lk.isCaptureSessionActive) {
        return;
      }
    }

    if (!_canRecoverLiveKitVoiceSession()) {
      return;
    }

    _liveKitInitInFlight = true;
    try {
      _pendingLiveKitInitDevice = null;
      _log.info('[BT] Device ready — initializing LiveKit');
      await _initializeLiveKitAfterBleSetup(device);
    } finally {
      _liveKitInitInFlight = false;
    }
  }

  /// First Halo connect on iOS can leave NOA on "Connecting" while BLE + models
  /// look healthy. Retry once after setup if the room never reached connected.
  void _scheduleNoaConnectRecoveryIfNeeded(BrilliantDevice device) {
    Future<void>.delayed(const Duration(seconds: 12), () {
      if (!ref.mounted || _isGlasslessBleBypass()) {
        return;
      }
      if (state.connectionState != BluetoothConnectionState.connected) {
        return;
      }
      final lk = ref.read(liveKitControllerProvider);
      if (lk.manuallyDisconnected) {
        return;
      }
      if (lk.roomStatus == RoomConnectionStatus.connected) {
        return;
      }
      if (_liveKitInitInFlight) {
        return;
      }
      _log.warning(
        '[BT] NOA still ${lk.roomStatus.name} after Halo setup — '
        'retrying LiveKit init',
      );
      unawaited(_initializeLiveKitAfterBleSetup(device));
    });
  }

  Future<void> _initializeLiveKitAfterBleSetup(BrilliantDevice device) async {
    if (!ref.mounted || _isGlasslessBleBypass()) {
      return;
    }

    final lkNotifier = ref.read(liveKitControllerProvider.notifier);
    await lkNotifier.recoverOrphanedJoinState();

    final lk = ref.read(liveKitControllerProvider);
    if (lk.roomStatus == RoomConnectionStatus.connecting ||
        lk.roomStatus == RoomConnectionStatus.preparing ||
        lk.roomStatus == RoomConnectionStatus.reconnecting) {
      _log.fine(
        '[BT] LiveKit join in flight (status=${lk.roomStatus.name}) — deferring',
      );
      return;
    }
    if (lk.roomStatus == RoomConnectionStatus.connected &&
        lk.isCaptureSessionActive) {
      return;
    }

    // BLE-triggered LiveKit init is always an implicit reconnect request —
    // clear manuallyDisconnected so initialize()/startVoiceSession is not blocked.
    if (lk.manuallyDisconnected) {
      _log.info('[BT] Clearing LK manuallyDisconnected for BLE-triggered init');
      ref.read(liveKitControllerProvider.notifier).clearManualDisconnect();
    }

    try {
      // Soft Halo↔Phone: if LiveKit room already up, only re-attach Halo mic —
      // never tear down / rejoin the room.
      if (lk.roomStatus == RoomConnectionStatus.connected) {
        _log.info('[BT] LiveKit room already connected — soft-attach Halo mic');
        await lkNotifier.softAttachHaloMicKeepingRoom(device);
      } else {
        await lkNotifier.initialize(device, skipInitializingDisplay: true);
      }
    } catch (e, st) {
      _log.warning('LiveKit initialize after BLE connect failed: $e', e, st);
      await lkNotifier.recoverOrphanedJoinState();
      return;
    }

    if (state.connectionState != BluetoothConnectionState.error) {
      _safeUpdateState(
        (s) => s.copyWith(
          connectionState: BluetoothConnectionState.connected,
          errorMessage: null,
        ),
      );
      // _runVasModelLoading owns aiModelLoading → connected.
    }
  }

  bool _canRecoverLiveKitVoiceSession() {
    final deviceState = ref.read(deviceControllerProvider);
    if (deviceState.isDFUMode) {
      return false;
    }
    if (!deviceState.isLuaRunning) {
      return false;
    }
    if (deviceState.scriptStatus == ScriptUploadStatus.uploading ||
        deviceState.scriptStatus == ScriptUploadStatus.checking ||
        deviceState.scriptStatus == ScriptUploadStatus.error) {
      return false;
    }
    return true;
  }

  @override
  Future<void> _recoverLiveKitAfterBleReconnect(BrilliantDevice device) async {
    if (!ref.mounted || _isGlasslessBleBypass()) {
      return;
    }
    if (_isPerformingPostConnectionSetup || _isConnecting) {
      return;
    }
    if (!_canRecoverLiveKitVoiceSession()) {
      if (_isLinkedToPairedDevice(deviceId: device.device.remoteId.str)) {
        _log.info(
          '[BT] BLE reconnected — running full setup (Lua/scripts not ready)',
        );
        unawaited(_performPostConnectionSetup(device));
      }
      return;
    }

    final lk = ref.read(liveKitControllerProvider);
    if (lk.manuallyDisconnected) {
      return;
    }
    final lkNotifier = ref.read(liveKitControllerProvider.notifier);
    if (lkNotifier.liveKitPausedForCharging) {
      // Honour the pause only while the charging hold is really active. A
      // BLE drop/reconnect after unplug (or after Halo rebooted out of
      // standby) otherwise left LiveKit parked forever: every recover and
      // every user connect was skipped with "charging pause".
      if (shouldHonourChargingPauseOnBleReconnect(
        liveKitPausedForCharging: true,
        chargingSleepAsleep: ref.read(haloChargingSleepProvider).isAsleep,
      )) {
        _log.info(
          '[BT] BLE reconnected — skip LiveKit recover (charging hold active)',
        );
        await _promoteBleConnectedAfterSilentReconnect(device);
        return;
      }
      lkNotifier.releaseChargingPause(reason: 'ble_reconnect_hold_idle');
    }

    if (lk.roomStatus == RoomConnectionStatus.connecting ||
        lk.roomStatus == RoomConnectionStatus.preparing ||
        lk.roomStatus == RoomConnectionStatus.reconnecting) {
      return;
    }

    final capturing =
        lk.sessionPhase == SessionPhase.capturing ||
        lk.sessionPhase == SessionPhase.conversing;
    if (capturing && lk.isCaptureSessionActive) {
      await _promoteBleConnectedAfterSilentReconnect(device);
      return;
    }

    final roomLive = lk.roomStatus == RoomConnectionStatus.connected;
    if (!roomLive &&
        lk.roomStatus != RoomConnectionStatus.disconnected &&
        lk.roomStatus != RoomConnectionStatus.failed) {
      return;
    }

    if (!roomLive && lkNotifier.isStoppedByAgent) {
      // The agent ended the last session with reconnect=false (e.g. the
      // voice key): a new one would fail the same way. Halo is back, Noa
      // stays stopped until the user starts it or changes the key.
      _log.info('[BT] BLE reconnected — LiveKit stopped by the agent, no join');
      await _promoteBleConnectedAfterSilentReconnect(device);
      return;
    }

    _log.info(
      '[BT] BLE reconnected — recovering LiveKit '
      '(room=${lk.roomStatus.name}, frame=${lk.sessionPhase.name})',
    );

    try {
      final lkNotifier = ref.read(liveKitControllerProvider.notifier);
      if (roomLive) {
        await lkNotifier.startVoiceSession(device);
      } else {
        await lkNotifier.initialize(device, skipInitializingDisplay: true);
      }
    } catch (e) {
      _log.fine('[BT] LiveKit recovery after BLE reconnect failed: $e');
    }

    await _promoteBleConnectedAfterSilentReconnect(device);
  }

  /// After an unexpected BLE drop (standby wake, power cycle, remote disconnect),
  /// LiveKit may recover while [BluetoothConnectionState] stays on checking.
  /// Promote BT + modal so display/VAS/standby see a reachable Halo again.
  Future<void> _promoteBleConnectedAfterSilentReconnect(
    BrilliantDevice device,
  ) async {
    if (!ref.mounted || _isGlasslessBleBypass()) {
      return;
    }
    if (_isPerformingPostConnectionSetup || _isConnecting) {
      return;
    }
    if (state.connectionState == BluetoothConnectionState.connected) {
      return;
    }
    if (state.connectionState == BluetoothConnectionState.firmwareUpdating) {
      return;
    }

    _connectedDevice = device;
    _syncDeviceControllerBleLink(true);

    _safeUpdateState(
      (s) => s.copyWith(
        connectionState: BluetoothConnectionState.connected,
        connectedDevice: device,
        deviceName: device.device.advName.isNotEmpty
            ? device.device.advName
            : s.deviceName,
        errorMessage: null,
        isAutoReconnecting: false,
      ),
    );

    final enrollmentGate = ref.read(speakerEnrollmentGateProvider.notifier);
    if (!enrollmentGate.isAwaitingUi) {
      ref
          .read(bluetoothStatusProvider.notifier)
          .setState(ModalDisplayState.connected);
    } else {
      _log.info(
        '[BT] Keeping speakerEnrollment modal — enrollment still awaiting',
      );
    }

    ref
        .read(appStateManagerProvider.notifier)
        .updateBluetoothStatus(
          status: AppBluetoothStatus.connected,
          deviceName: device.device.advName,
        );

    if (device.type == BrilliantDeviceType.halo) {
      try {
        await ref
            .read(displayControllerProvider.notifier)
            .recoverAfterBleReconnect();
      } catch (e) {
        _log.warning('[BT] recoverAfterBleReconnect failed (non-fatal): $e');
      }
    }

    _log.info('[BT] BLE session promoted to connected after silent reconnect');
  }
}
