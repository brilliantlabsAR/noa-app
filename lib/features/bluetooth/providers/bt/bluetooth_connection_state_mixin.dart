part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// Connection state changes, the DFU flow on disconnect, the iOS reconnect
/// poll and state updates.
mixin _BluetoothConnectionStateMixin
    on _$BluetoothController, BluetoothOperationsMixin {
  @override
  void _handleConnectionStateChange(
    BrilliantConnectionState connectionState,
    BrilliantDevice device,
  ) {
    _log.info("Connection state changed: $connectionState");

    switch (connectionState) {
      case BrilliantConnectionState.connected:
        _log.fine("Device connected via state listener");
        recordDeviceActivity();
        _ensureAndroidBleForegroundService(
          deviceName: device.device.advName.isNotEmpty
              ? device.device.advName
              : null,
        );

        // Check if this is a Halo device reconnecting after firmware update
        final dfuState = DfuService.currentState;
        final isHaloPostUpdateReconnect =
            dfuState.isDfuTransition &&
            dfuState.originalDeviceType == BrilliantDeviceType.halo &&
            dfuState.firmwareUpdateProgress >= 1.0 &&
            (dfuState.currentFirmwarePhase == "Waiting for reconnection..." ||
                dfuState.currentFirmwarePhase == "Restarting device..." ||
                dfuState.currentFirmwarePhase == "Reconnecting...");

        if (isHaloPostUpdateReconnect) {
          _log.info(
            "Halo device reconnected after firmware update - transitioning to reconnecting phase",
          );

          // Transition to "Reconnecting..." phase
          DfuService.updateToReconnectingPhase();

          // First setup exited while waiting for reboot — resume script upload +
          // LiveKit only after a live BLE link is back. connect() already runs
          // setup; skip duplicate work from parallel connection-state events.
          if (!_isPerformingPostConnectionSetup &&
              !_isConnecting &&
              _canRunBleSessionSetup()) {
            unawaited(_performPostConnectionSetup(device));
          }
        }

        // Sync controller + modal when BLE reconnects during setup/DFU. Without
        // this, UI can stay on "Connecting..." while logs show connected.
        final inActiveSetup =
            _isPerformingPostConnectionSetup ||
            _isConnecting ||
            state.connectionState == BluetoothConnectionState.connecting ||
            state.connectionState == BluetoothConnectionState.checking ||
            state.connectionState ==
                BluetoothConnectionState.firmwareUpdating ||
            state.connectionState == BluetoothConnectionState.offline;
        final isHaloDfuWait =
            dfuState.isDfuTransition &&
            dfuState.originalDeviceType == BrilliantDeviceType.halo;

        if (inActiveSetup || isHaloDfuWait) {
          _connectedDevice = device;
          _syncDeviceControllerBleLink(true);

          // Post-connection setup may already have promoted UI to connected while
          // LiveKit initialize() still runs and _isConnecting is true. A
          // duplicate BLE connected event must not regress connected → checking.
          if (!isHaloDfuWait &&
              state.connectionState == BluetoothConnectionState.connected) {
            _safeUpdateState(
              (s) => s.copyWith(
                connectedDevice: device,
                deviceName: device.device.advName.isNotEmpty
                    ? device.device.advName
                    : s.deviceName,
                lastConnectionTime: DateTime.now(),
                errorMessage: null,
              ),
            );
            break;
          }

          final connState = isHaloDfuWait
              ? BluetoothConnectionState.firmwareUpdating
              : BluetoothConnectionState.checking;

          _safeUpdateState(
            (s) => s.copyWith(
              connectedDevice: device,
              connectionState: connState,
              deviceName: device.device.advName.isNotEmpty
                  ? device.device.advName
                  : s.deviceName,
              lastConnectionTime: DateTime.now(),
              errorMessage: null,
            ),
          );

          if (isHaloDfuWait) {
            ref
                .read(bluetoothStatusProvider.notifier)
                .presentFirmwareUpdate(
                  progress: dfuState.firmwareUpdateProgress,
                  phase: dfuState.currentFirmwarePhase,
                );
          } else if (!_lastConnectionWasSilent) {
            ref
                .read(bluetoothStatusProvider.notifier)
                .setState(ModalDisplayState.checking);
          }
        }

        // Stop periodic system check when device reconnects
        _stopIosReconnectPoll();

        if (!_isPerformingPostConnectionSetup &&
            !_isConnecting &&
            !isHaloPostUpdateReconnect) {
          unawaited(_recoverLiveKitAfterBleReconnect(device));
        }
        break;

      case BrilliantConnectionState.disconnected:
        _log.info("Device disconnected via state listener");
        _markAndroidBleForegroundServiceDisconnected();

        // DFU transition handling: override normal reconnect logic
        final dfuState = DfuService.currentState;
        if (dfuState.isDfuTransition == true) {
          // For Halo devices using mcumgr, DON'T start DFU scan on disconnect
          // mcumgr handles the device reboot internally, we just need to wait for reconnect
          if (dfuState.originalDeviceType == BrilliantDeviceType.halo) {
            _log.info(
              "Halo mcumgr update in progress - skipping DFU scan, waiting for natural reconnect",
            );
            _abortBleSetupOnDisconnect();
            if (dfuState.firmwareUpdateProgress >= 1.0) {
              DfuService.updateToWaitingForReconnectPhase();
              _clearStaleBleLinkForHaloPostUpdateReconnect();
              _scheduleSetupReconnectAfterInterrupt();
            }
            // Expected reboot disconnect — do not remap to offline/disconnected.
            break;
          } else {
            // Frame devices need DFU scan after reboot into bootloader mode
            _log.info(
              "DFU transition active; starting DFU scan/connect flow for Frame",
            );
            _handleDfuFlowOnDisconnect();
            break;
          }
        }

        // ========================================================================
        // CONSOLIDATED DISCONNECT HANDLING
        // ========================================================================

        if (_isPerformingPostConnectionSetup) {
          _abortBleSetupOnDisconnect();
          if (_shouldResumeSetupAfterInterrupt()) {
            _scheduleSetupReconnectAfterInterrupt();
          }
        }

        // Get disconnect reason for logging
        final reason = (device.device.disconnectReason?.description ?? '')
            .toLowerCase();
        final isLinkSupervisionTimeout = reason.contains(
          'link_supervision_timeout',
        );

        // Determine connection state based on pairing status
        // For LINK_SUPERVISION_TIMEOUT, also consider if we were ever connected
        //
        // UNIFIED LOGIC (replaces previous duplicate if-else branches):
        // - If paired device exists AND (not LST OR was connected) → treat as OFFLINE
        // - Otherwise → treat as DISCONNECTED
        //
        // This single condition handles both scenarios:
        // 1. LINK_SUPERVISION_TIMEOUT: offline only if we had a previous connection
        // 2. Other disconnects: offline if device is paired
        final wasEverConnected = state.lastConnectionTime != null;
        final shouldTreatAsOffline =
            state.pairedDeviceId.isNotEmpty &&
            (!isLinkSupervisionTimeout || wasEverConnected);

        final newConnState = shouldTreatAsOffline
            ? BluetoothConnectionState.offline
            : BluetoothConnectionState.disconnected;
        final newModalState = shouldTreatAsOffline
            ? ModalDisplayState.offline
            : ModalDisplayState.disconnected;

        _log.info(
          "Disconnected (reason='${reason.isEmpty ? 'unknown' : reason}'), mapping to ${newConnState.toString().split('.').last}",
        );

        // Unexpected link loss (intentional disconnect() already played).
        _playBleDisconnectSound();

        // Check if this is a Halo device disconnecting after firmware update
        final isHaloPostUpdate =
            dfuState.isDfuTransition &&
            dfuState.originalDeviceType == BrilliantDeviceType.halo &&
            dfuState.firmwareUpdateProgress >= 1.0 &&
            dfuState.currentFirmwarePhase == "Restarting device...";

        if (isHaloPostUpdate) {
          _log.info(
            "Halo device disconnected after firmware update - transitioning to waiting phase",
          );

          // Transition to "Waiting for reconnection..." phase
          DfuService.updateToWaitingForReconnectPhase();
          _clearStaleBleLinkForHaloPostUpdateReconnect();
          break;
        }

        // Preserve modal only during Halo post-update DFU wait / setup pause.
        // Unexpected link loss during normal `checking` must update the UI.
        final skipModalOverwrite =
            state.connectionState == BluetoothConnectionState.checking &&
            (DfuService.isAwaitingHaloPostUpdateReconnect ||
                _isHaloPostUpdateDfuActive());
        if (!skipModalOverwrite) {
          ref.read(bluetoothStatusProvider.notifier).setState(newModalState);
        }

        // Update state to reflect disconnection
        _safeUpdateState(
          (s) => s.copyWith(
            connectionState: newConnState,
            connectedDevice: null,
            selectedDevice: null,
          ),
        );

        // Unified auto-reconnect logic
        // (Previously duplicated in both LINK_SUPERVISION_TIMEOUT and general disconnect paths)
        // Now executes ONCE per disconnect, preventing duplicate reconnection attempts
        // On Android, skip immediate auto-reconnect during Halo firmware update
        // The device needs more time to reboot, and we have a scheduled reconnect that will handle it
        // iOS can handle immediate reconnect, so only skip on Android
        final isHaloFirmwareUpdate =
            dfuState.isDfuTransition == true &&
            dfuState.originalDeviceType == BrilliantDeviceType.halo;
        final shouldSkipAndroidReconnect =
            Platform.isAndroid && isHaloFirmwareUpdate;
        final shouldReconnect =
            state.autoReconnectEnabled &&
            !state.userInitiatedDisconnect &&
            !_isGlasslessBleBypass() &&
            !shouldSkipAndroidReconnect;

        if (shouldReconnect) {
          _log.info("Auto-reconnect enabled, attempting reconnection");
          reconnectToLastDevice();

          // Start periodic system check for iOS sleep detection
          if (state.pairedDeviceId.isNotEmpty) {
            _startIosReconnectPoll();
          }
        } else if (_isGlasslessBleBypass()) {
          _log.info('Phone mode — suppressing BLE auto-reconnect');
        } else if (shouldSkipAndroidReconnect) {
          _log.info(
            "Android: Skipping immediate auto-reconnect during Halo firmware update - scheduled reconnect will handle it",
          );
        }
        break;

      default:
        break;
    }
  }

  /// Handle DFU reconnect/flash flow after device enters DFU mode.
  Future<void> _handleDfuFlowOnDisconnect() async {
    try {
      // Reflect in modal via DFU service state
      ref
          .read(bluetoothStatusProvider.notifier)
          .presentFirmwareUpdate(
            progress: DfuService.currentState.firmwareUpdateProgress,
            phase: DfuService.currentState.currentFirmwarePhase,
          );
      DfuService.startDfuScan();

      final originalId = DfuService.currentState.originalDeviceId;
      BrilliantScannedDevice? dfuScanned;

      final found = await BluetoothScanningService.startDfuDeviceScan(
        onDfuDeviceFound: (scanned) {
          dfuScanned = scanned;
        },
        originalDeviceId: originalId,
      );

      if (found && dfuScanned != null) {
        final dfuRemoteId = dfuScanned!.device.remoteId.str;
        DfuService.setDfuDevice(dfuRemoteId);
        final originalDeviceType = DfuService.currentState.originalDeviceType;

        _log.info("Device type for DFU: $originalDeviceType");

        if (originalDeviceType == BrilliantDeviceType.halo) {
          final battery = ref.read(
            deviceControllerProvider.select(
              (s) => (percent: s.batteryPercent, charging: s.isCharging),
            ),
          );
          if (!canStartHaloFirmwareUpdate(battery.percent, battery.charging)) {
            _log.warning(
              '[OTA] blocked: battery ${battery.percent ?? 'unknown'}% '
              'charging=${battery.charging} — DFU-mode Halo update skipped',
            );
            DfuService.updateFirmwareProgress(
              0.0,
              phase: 'Firmware update failed: battery too low',
            );
            ref
                .read(bluetoothStatusProvider.notifier)
                .setError(
                  HaloOtaBatteryGate.blockedMessage(
                        battery.percent,
                        battery.charging,
                      ) ??
                      HaloOtaBatteryGate.checkingMessage,
                );
            return;
          }

          // Halo uses mcumgr (SMP protocol) for firmware updates
          _log.info("Using mcumgr for Halo firmware update");

          final haloUpdater = HaloFirmwareUpdater(
            mcumgr.FirmwareUpdateManagerFactory(),
          );
          await haloUpdater.updateHaloFirmware(dfuDeviceId: dfuRemoteId);
        } else {
          // Frame (and fallback) uses Nordic Secure DFU
          _log.info("Using Nordic DFU for Frame firmware update");

          final dfu = BrilliantDfuDevice(
            state: BrilliantConnectionState.disconnected,
            device: dfuScanned!.device,
          );
          final connectedDfu = await dfu.connect();

          // Kick firmware update; progress flows to DfuService → modal
          final deviceCtrl = ref.read(deviceControllerProvider.notifier);
          await deviceCtrl.updateFirmware(connectedDfu).drain();
        }

        // DFU complete
        DfuService.updateFirmwareProgress(
          1.0,
          phase: "Firmware update complete!",
        );
        DfuService.clearDfuTransition();

        // Reconnect to original device
        await reconnectToLastDevice();
      } else {
        _log.warning("DFU device not found during scan");
        DfuService.updateFirmwareProgress(0.0, phase: "DFU device not found");
        ref
            .read(bluetoothStatusProvider.notifier)
            .setError('DFU device not found');
      }
    } catch (e) {
      _log.severe("DFU flow failed: $e");
      ref
          .read(bluetoothStatusProvider.notifier)
          .setError('Firmware update failed: $e');
      DfuService.updateFirmwareProgress(0.0, phase: "Firmware update failed");
    }
  }

  @override
  void _startConnectionTimeoutCountdown() {
    _connectionTimeoutTimer?.cancel();
    _countdownUpdateTimer?.cancel();

    final timeoutSeconds = state.connectionTimeoutSeconds;
    _connectionTimeoutTimer = Timer(Duration(seconds: timeoutSeconds), () {
      if (!ref.mounted) {
        return;
      }
      if (!_isConnecting &&
          state.connectionState != BluetoothConnectionState.connecting &&
          state.connectionState != BluetoothConnectionState.checking) {
        return;
      }
      unawaited(handleConnectionTimeout());
    });
  }

  @override
  void _cleanupResources() {
    _connectionTimeoutTimer?.cancel();
    _countdownUpdateTimer?.cancel();
    cancelHaloPostUpdateReconnect();
    _stopIosReconnectPoll();
    _scanSubscription?.cancel();
    _dfuStateSubscription?.cancel();
    _adapterStateSubscription?.cancel();
  }

  // ============ iOS Periodic System Check ============

  /// Start periodic system device checking (iOS-only).
  ///
  /// When Frame device goes to sleep on iOS, it won't automatically reconnect.
  /// We must poll systemDevices every 2-3 seconds to detect when it wakes up.
  ///
  /// This timer is only active when:
  /// - Platform is iOS
  /// - Device is offline
  /// - Auto-reconnect is enabled
  @override
  void _startIosReconnectPoll() {
    if (!Platform.isIOS) {
      _log.fine("Skipping periodic system check - not iOS");
      return;
    }

    _stopIosReconnectPoll(); // Cancel any existing timer

    _log.info("Starting iOS periodic system check (every 2s)");

    _iosReconnectPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!ref.mounted) {
        return;
      }

      // Skip BLE checks entirely while Glassless Mode is active
      if (ref.read(glasslessModeNotifierProvider)) {
        return;
      }

      // Respect user-initiated disconnect — do not silently reconnect.
      if (state.userInitiatedDisconnect) {
        return;
      }

      // Signed out: logout's teardown disconnect is not user-initiated, so
      // without this the login screen re-attached Halo every 2 s. Sign-in
      // reconnects through _resumeBleAfterAuthentication.
      if (!_canRunBleSessionSetup()) {
        return;
      }

      // Do not run periodic checks while an explicit connect/reconnect flow is active
      if (_isConnecting ||
          _isReconnecting ||
          state.isAutoReconnecting ||
          state.isScanning) {
        return;
      }

      if (state.connectionState == BluetoothConnectionState.offline) {
        if (_isIosReconnectPollInFlight) {
          return;
        }
        _log.fine("Periodic check: Device offline, checking for system device");
        checkForSystemConnectedDevices(autoConnect: true);
      }
    });
  }

  /// Stop periodic system device checking.
  ///
  /// This is called when:
  /// - Device reconnects
  /// - User manually disconnects
  /// - Controller is disposed
  @override
  void _stopIosReconnectPoll() {
    if (_iosReconnectPollTimer != null) {
      _log.info("Stopping iOS periodic system check");
      _iosReconnectPollTimer?.cancel();
      _iosReconnectPollTimer = null;
    }
  }

  /// Device-side fault reported by Lua (not a BLE failure): shown in the
  /// Settings connection panel like other errors until cleared.
  void reportDeviceFault(String message) {
    _safeUpdateState((st) => st.copyWith(errorMessage: message));
  }

  /// Clears [message] only — never another error the panel is showing.
  void clearDeviceFault(String message) {
    _safeUpdateState(
      (st) => st.errorMessage == message ? st.copyWith(errorMessage: null) : st,
    );
  }

  @override
  void _safeUpdateState(
    BluetoothControllerState Function(BluetoothControllerState) updater,
  ) {
    if (!ref.mounted) {
      _log.fine("Skipping state update - controller disposed/unmounted");
      return;
    }

    final newState = updater(state);
    if (_hasStateChanged(state, newState)) {
      state = newState;
    }
  }

  bool _hasStateChanged(
    BluetoothControllerState current,
    BluetoothControllerState newState,
  ) {
    return current.connectionState != newState.connectionState ||
        current.connectedDevice != newState.connectedDevice ||
        current.pairedDeviceId != newState.pairedDeviceId ||
        current.deviceName != newState.deviceName ||
        current.errorMessage != newState.errorMessage ||
        current.isScanning != newState.isScanning ||
        (current.uploadProgress - newState.uploadProgress).abs() > 0.01 ||
        current.isAutoReconnecting != newState.isAutoReconnecting ||
        current.autoReconnectEnabled != newState.autoReconnectEnabled ||
        current.selectedDevice != newState.selectedDevice ||
        current.discoveredDevices.length != newState.discoveredDevices.length ||
        current.reconnectAttempts != newState.reconnectAttempts ||
        current.userInitiatedDisconnect != newState.userInitiatedDisconnect ||
        current.consecutiveFailures != newState.consecutiveFailures ||
        current.suspectedDeviceReset != newState.suspectedDeviceReset ||
        (current.firmwareUpdateProgress - newState.firmwareUpdateProgress)
                .abs() >
            0.01 ||
        current.currentFirmwarePhase != newState.currentFirmwarePhase ||
        current.isDfuTransition != newState.isDfuTransition ||
        current.originalDeviceId != newState.originalDeviceId ||
        current.originalDeviceName != newState.originalDeviceName ||
        current.dfuDeviceId != newState.dfuDeviceId ||
        current.scanningForDfu != newState.scanningForDfu ||
        current.connectionStartTime != newState.connectionStartTime;
  }
}
