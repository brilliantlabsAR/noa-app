part of 'package:noa/controllers/device_controller.dart';

mixin DeviceControllerFirmwareOps on DeviceControllerProtocolOps {
  Future<void> checkFirmwareVersion(
    BrilliantDevice device, {
    bool enableMonitoring = true,
  }) async {
    _safeUpdateState(
      (s) => s.copyWith(
        firmwareStatus: DeviceUpdateStatus.checking,
        lastError: null,
      ),
    );

    try {
      // Use our simplified requestResponse
      final payload = await requestResponse(
        device: device,
        cmdFlag: 0x22, // Single data flag
        payload: const [0x16], // Firmware version request
        expectFlag: 0x16, // Expect firmware version response
        timeout: const Duration(seconds: 2),
      );

      final raw = String.fromCharCodes(payload).trim();
      final firmwareVersion = _extractFirmwareVersion(raw);
      _log.info("Firmware version received: $raw → parsed: $firmwareVersion");

      // Compare with local known firmware version for the specific device type
      final isUpToDate = await DeviceFirmwareVersions.isFirmwareUpToDate(
        device.type,
        firmwareVersion,
      );

      _safeUpdateState(
        (s) => s.copyWith(
          currentFirmwareVersion: firmwareVersion,
          firmwareStatus: isUpToDate
              ? DeviceUpdateStatus.upToDate
              : DeviceUpdateStatus.updateAvailable,
          lastError: null,
        ),
      );

      _log.info(
        "Firmware version: $firmwareVersion (${isUpToDate ? 'up-to-date' : 'update available'})",
      );
    } on TimeoutException catch (_) {
      _log.warning("Firmware version check timed out");
      _safeUpdateState(
        (s) => s.copyWith(
          firmwareStatus: DeviceUpdateStatus.checking,
          lastError: "Firmware check timeout",
        ),
      );
    } catch (e) {
      _log.warning("Firmware check failed: $e");
      _safeUpdateState(
        (s) => s.copyWith(
          firmwareStatus: DeviceUpdateStatus.error,
          lastError: e.toString(),
        ),
      );
    }
  }

  String _extractFirmwareVersion(String response) {
    // 1) Combined format: f_v:...|a_v:...|p_v:...
    final fv = RegExp(r'f_v:([^|\s]+)').firstMatch(response)?.group(1);
    if (fv != null && fv.isNotEmpty) {
      return fv;
    }

    // 2) Frame-style plain firmware version embedded in text
    final framePlain = RegExp(r'v\d+\.\d+\.\d+').firstMatch(response)?.group(0);
    if (framePlain != null && framePlain.isNotEmpty) {
      return framePlain;
    }

    // 3) Halo-style semver embedded in text
    final haloPlain = RegExp(r'\d+\.\d+\.\d+').firstMatch(response)?.group(0);
    if (haloPlain != null && haloPlain.isNotEmpty) {
      return haloPlain;
    }

    return '';
  }

  Future<String> _replFirmwareCheck(
    BrilliantDevice device, {
    int maxAttempts = 3,
  }) async {
    Object? lastError;

    // SDK sendString waits up to 10s for a print; wrap slightly higher so a
    // hung GATT write cannot block PATH A forever (UI stays on Check firmware).
    const attemptBudget = Duration(seconds: 12);

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        _log.info(
          'Checking firmware version via REPL (attempt $attempt/$maxAttempts)...',
        );

        // Standby/break banners ("Standby error: interrupted") must be soaked
        // or the next awaitResponse can miss the version print entirely.
        await device.drainPrintChannel();

        if (attempt > 1) {
          final inRepl = await _isReplResponsiveIgnoringBinary(device);
          if (!inRepl) {
            _log.info('REPL not responsive — sending break before retry');
            await device.sendBreakSignal();
            await device.drainPrintChannel();
          }
        }

        final response = await _sendReplPrintIgnoringBinary(
          device,
          'print(frame.FIRMWARE_VERSION)',
          timeout: attemptBudget,
        );

        if (response.isEmpty) {
          throw Exception('No firmware version from REPL');
        }

        final version = response.trim();
        if (DeviceFirmwareVersions.isLikelyLuaNoise(version)) {
          _log.info(
            'Ignoring Lua noise during REPL firmware check: "$version"',
          );
          await device.drainPrintChannel(
            quiet: const Duration(milliseconds: 400),
            maxTotal: const Duration(milliseconds: 1500),
          );
          continue;
        }
        if (!DeviceFirmwareVersions.isValidFirmwareVersion(
          device.type,
          version,
        )) {
          throw Exception('Invalid firmware version from REPL: "$version"');
        }

        _log.info('REPL reported firmware version: $version');
        return version;
      } on TimeoutException catch (e) {
        lastError = e;
        _log.warning(
          'REPL firmware check attempt $attempt timed out '
          '(no version / hung BLE write): $e',
        );
        if (attempt < maxAttempts) {
          try {
            await device.sendBreakSignal();
          } catch (breakError) {
            _log.fine('Break after REPL timeout failed: $breakError');
          }
          await device.drainPrintChannel(
            quiet: const Duration(milliseconds: 300),
            maxTotal: const Duration(milliseconds: 2000),
          );
        }
      } catch (e) {
        lastError = e;
        _log.warning('REPL firmware check attempt $attempt failed: $e');
        if (attempt < maxAttempts) {
          await device.drainPrintChannel();
        }
      }
    }

    _log.severe('REPL firmware check failed after $maxAttempts attempts');
    throw Exception(
      'REPL firmware check failed after $maxAttempts attempts'
      '${lastError != null ? ': $lastError' : ''}',
    );
  }

  /// REPL print that skips `0x01` binary notifications (keepalive / battery /
  /// data ACK). The SDK `sendString(awaitResponse: true)` takes the first
  /// notification of any kind, so a charging-hold keepalive `[0x01, 0xFE, 0x00]`
  /// used to surface as `FormatException: Invalid UTF-8`. Subscribes before
  /// the write; the write itself stays on the SDK string path.
  Future<String> _sendReplPrintIgnoringBinary(
    BrilliantDevice device,
    String command, {
    required Duration timeout,
  }) async {
    final rx = device.rxChannel;
    if (rx == null) {
      throw const BrilliantBluetoothException(
        'RX characteristic not available',
      );
    }
    final responseFuture = rx.onValueReceived
        .where(HaloChargingProbeFrames.isTextFrame)
        .map((raw) => utf8.decode(raw, allowMalformed: true))
        .first
        .timeout(timeout);
    // Keep a listener so a timeout during a hung write is not reported uncaught.
    unawaited(responseFuture.then((_) {}, onError: (Object _) {}));
    await device
        .sendString(command, awaitResponse: false, log: false)
        .timeout(timeout);
    return responseFuture;
  }

  Future<bool> _isReplResponsiveIgnoringBinary(BrilliantDevice device) async {
    try {
      final response = await _sendReplPrintIgnoringBinary(
        device,
        'print(1)',
        timeout: const Duration(milliseconds: 400),
      );
      return response.trim() == '1';
    } on TimeoutException {
      return false;
    }
  }

  Future<void> triggerFirmwareUpdate() async {
    if (state.device == null) {
      _log.warning("Cannot trigger firmware update - no device connected");
      return;
    }

    _log.info("Triggering firmware update (entering DFU mode)");

    try {
      // Transition DFU service state
      DfuService.transitionToFirmwareUpdate(
        currentDeviceId: state.device!.device.remoteId.str,
        currentDeviceName: state.device!.device.advName,
        currentDeviceType: state.device!.type,
        currentFirmwareVersion: state.currentFirmwareVersion,
      );

      // Update local state
      state = state.copyWith(
        firmwareStatus: DeviceUpdateStatus.updating,
        isDFUMode: true,
      );

      // Perform GATT cleanup before DFU
      final bluetoothController = ref.read(
        bluetoothControllerProvider.notifier,
      );
      await bluetoothController.performGattCleanup();

      // Send Lua command to enter DFU mode
      await state.device!.sendString(
        'frame.update()',
        awaitResponse: true,
        log: false,
      );

      _log.info("Firmware update triggered - device entering DFU mode");
    } catch (e) {
      _log.severe("Failed to trigger firmware update: $e");
      state = state.copyWith(
        firmwareStatus: DeviceUpdateStatus.error,
        lastError: "Failed to trigger update: ${e.toString()}",
      );
    }
  }

  Stream<double> updateFirmware(BrilliantDfuDevice dfuDevice) {
    state = state.copyWith(
      dfuDevice: dfuDevice,
      firmwareStatus: DeviceUpdateStatus.updating,
      uploadProgress: 0,
      isDFUMode: true,
    );

    final firmwarePath = state.device?.type == BrilliantDeviceType.frame
        ? "assets/firmware/frame/firmware-${DeviceFirmwareVersions.frameFirmwareVersion}.zip"
        : "assets/firmware/halo/firmware-${DeviceFirmwareVersions.haloFirmwareVersion}.zip";

    final streamController = StreamController<double>();

    dfuDevice
        .updateFirmware(firmwarePath)
        .map((p) {
          // SDK yields 0..100; normalize to 0..1 for UI/state
          final progress = (p <= 1.0) ? p : (p / 100.0);
          state = state.copyWith(uploadProgress: progress);

          // Update bluetooth controller with granular progress and phase information
          final pct = (progress * 100).toInt();
          String phase;
          if (progress < 0.1) {
            phase = "Preparing firmware...";
          } else if (progress < 0.99) {
            phase = "Transferring firmware ($pct%)...";
          } else {
            phase = "Finalizing update...";
          }

          DfuService.updateFirmwareProgress(progress, phase: phase);
          return progress;
        })
        .listen(
          (progress) {
            streamController.add(progress);
          },
          onDone: () {
            // Firmware update completed successfully
            _log.info("Firmware update completed, device should reconnect");
            DfuService.updateFirmwareProgress(
              1.0,
              phase: "Firmware update complete!",
            );

            state = state.copyWith(
              firmwareStatus: DeviceUpdateStatus.upToDate,
              isDFUMode: false,
              uploadProgress: 1.0,
            );

            // Note: Device will automatically disconnect and reconnect after firmware update
            // The bluetooth controller will handle the reconnection process
            _log.info(
              "DFU process complete - device will reconnect automatically",
            );
            streamController.close();
          },
          onError: (error) {
            _log.warning("Error updating firmware: $error");
            DfuService.updateFirmwareProgress(
              0.0,
              phase: "Firmware update failed",
            );

            state = state.copyWith(
              firmwareStatus: DeviceUpdateStatus.error,
              lastError: error.toString(),
              isDFUMode: false,
            );
            streamController.addError(error);
          },
        );

    return streamController.stream;
  }

  /// Starts the Halo mcumgr update when firmware is outdated.
  ///
  /// Returns true when setup must stop: the update ran, or it is blocked by
  /// the battery rule ([canStartHaloFirmwareUpdate]) and the update screen now
  /// waits for the user. [viaRepl] means Halo sits in the REPL (PATH A, no
  /// Lua) so battery is read with a REPL print instead of a `0x0C` report.
  Future<bool> startHaloFirmwareUpdateIfNeeded(
    BrilliantDevice device,
    String firmwareVersion,
    String pathLabel, {
    bool viaRepl = false,
  }) async {
    if (device.type != BrilliantDeviceType.halo) {
      return false;
    }

    final versionForUpdate = firmwareVersion.isNotEmpty
        ? firmwareVersion
        : DeviceFirmwareVersions.haloFirmwareVersion;

    if (!DeviceFirmwareVersions.isValidFirmwareVersion(
      device.type,
      versionForUpdate,
    )) {
      _log.warning(
        '[$pathLabel] Ignoring invalid firmware version for update check: '
        '"$versionForUpdate"',
      );
      return false;
    }

    _safeUpdateState(
      (s) => s.copyWith(currentFirmwareVersion: versionForUpdate),
    );

    final isUpToDate = await DeviceFirmwareVersions.isFirmwareUpToDate(
      device.type,
      versionForUpdate,
    );
    if (isUpToDate) {
      _log.info("[$pathLabel] Halo firmware check passed: $versionForUpdate");
      return false;
    }

    final batteryOk = await _refreshHaloBatteryForOta(device, viaRepl: viaRepl);
    if (!batteryOk) {
      _blockHaloFirmwareUpdateForBattery(device, pathLabel, viaRepl: viaRepl);
      return true;
    }
    _stopHaloOtaBatteryWait();

    _log.info(
      "[$pathLabel] Halo firmware needs update - starting mcumgr update directly",
    );

    const requiredVersion = DeviceFirmwareVersions.haloFirmwareVersion;
    LocalNotification.showSuccess(
      'Halo firmware update available\n'
      'Current: $versionForUpdate\n'
      'Updating to: $requiredVersion',
      duration: const Duration(seconds: 5),
    );

    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.updating);

    if (viaRepl) {
      await _showHaloUpdatingOnGlass(device);
    } else {
      await _showHaloUpdatingViaApp(device);
    }

    DfuService.transitionToFirmwareUpdate(
      currentDeviceId: device.device.remoteId.str,
      currentDeviceName: device.device.advName,
      currentDeviceType: device.type,
      currentFirmwareVersion: versionForUpdate,
    );
    state = state.copyWith(isPostFirmwareUpdate: true);

    try {
      final haloUpdater = HaloFirmwareUpdater(
        mcumgr.FirmwareUpdateManagerFactory(),
      );

      await haloUpdater.updateHaloFirmware(
        dfuDeviceId: device.device.remoteId.str,
      );

      DfuService.updateFirmwareProgress(
        1.0,
        phase: "Firmware update complete!",
      );
      _log.info("Halo firmware update complete - device will reboot");

      await Future.delayed(const Duration(seconds: 2));

      final deviceId = device.device.remoteId.str;
      await _finalizeHaloFirmwareUpdateAfterOta(deviceId);
    } catch (e) {
      _log.severe("Halo firmware update failed: $e");
      DfuService.updateFirmwareProgress(0.0, phase: "Update failed: $e");
    }

    return true;
  }

  Future<void> _finalizeHaloFirmwareUpdateAfterOta(String deviceId) async {
    final prefs = UserPrefs();
    await prefs.savePairedDevice(deviceId);
    await prefs.saveLastConnectedDevice(deviceId);
    _log.info('Saved device ID before reboot: $deviceId');

    if (ref.read(glasslessModeNotifierProvider)) {
      DfuService.updateToRestartingPhase();
      _onAbandonHaloPostUpdateReconnect?.call(
        'glassless mode — BLE reconnect disabled',
      );
      return;
    }

    final onSucceeded = _onHaloFirmwareUpdateSucceeded;
    if (onSucceeded != null) {
      await onSucceeded(deviceId);
      _log.info('Halo post-OTA finalize delegated to BluetoothController');
      return;
    }

    // Fallback when setup callbacks were not injected (should not happen in prod).
    DfuService.updateToRestartingPhase();
    _log.warning(
      'Halo post-OTA finalize used prefs-only fallback — reconnect not scheduled',
    );
  }

  // Right after connect, main.lua can still be busy with its first ticks and
  // answer `0x16` late; a short wait counted a healthy battery as unknown and
  // put the update behind the battery screen.
  static const Duration _haloOtaBatteryReportWait = Duration(seconds: 8);
  static const Duration _haloUpdatingTextWriteTimeout = Duration(
    milliseconds: 300,
  );

  /// One-shot "Updating Halo..." on the glass before the mcumgr transfer
  /// (Halo is in the REPL, so no Lua repaints over it). Best effort: a failed
  /// or slow write is logged and never holds the update back.
  Future<void> _showHaloUpdatingOnGlass(BrilliantDevice device) async {
    const command =
        'pcall(function() '
        'pcall(frame.display.power_save,false) '
        "frame.display.text('Updating Halo...',40,120) "
        'frame.display.show() end)';
    try {
      await device
          .sendString(command, awaitResponse: false, log: false)
          .timeout(_haloUpdatingTextWriteTimeout);
      _log.info('[OTA] "Updating Halo..." sent to glass');
    } catch (e) {
      _log.info('[OTA] "Updating Halo..." not shown on glass: $e');
    }
  }

  static const Duration _haloUpdatingAppWriteTimeout = Duration(
    milliseconds: 1500,
  );

  /// The same "Updating Halo..." when Noa's Lua app answered the probe: the
  /// app owns the glass and would repaint over a REPL draw, so it gets the
  /// text layout and a status line like any other HUD. Both writes are
  /// awaited before the mcumgr transfer starts. Best effort, like the REPL
  /// path: a failed or slow write never holds the update back.
  Future<void> _showHaloUpdatingViaApp(BrilliantDevice device) async {
    final bus = ref.read(haloDeviceBusProvider.notifier);
    try {
      await bus
          .send(
            device,
            DeviceProtocolFlags.setLayoutFlag,
            TxCode(value: HaloLayout.textLayout.value).pack(),
            trafficClass: BleTrafficClass.control,
          )
          .timeout(_haloUpdatingAppWriteTimeout);
      await bus
          .send(
            device,
            DeviceProtocolFlags.lightStatusFlag,
            TxHudChrome.pack(capturingDot: false, text: 'Updating Halo...'),
            trafficClass: BleTrafficClass.control,
          )
          .timeout(_haloUpdatingAppWriteTimeout);
      _log.info('[OTA] "Updating Halo..." sent to the Noa app on glass');
    } catch (e) {
      _log.info('[OTA] "Updating Halo..." not shown on glass: $e');
    }
  }

  static const Duration _haloOtaBatteryMaxAge = Duration(minutes: 5);
  static const Duration _haloOtaBatteryPollInterval = Duration(seconds: 5);

  /// Asks Halo for a fresh battery reading, stores it, and applies the OTA
  /// battery rule. Readings older than [_haloOtaBatteryMaxAge] count as unknown.
  Future<bool> _refreshHaloBatteryForOta(
    BrilliantDevice device, {
    required bool viaRepl,
  }) async {
    try {
      final report = viaRepl
          ? await _readHaloBatteryViaRepl(device)
          : await _awaitHaloBatteryReport(device);
      if (report != null) {
        // Direct state write: no charger-change / low-battery side effects
        // while setup is still running.
        _safeUpdateState(
          (s) => s.copyWith(
            batteryPercent: report.percent ?? s.batteryPercent,
            // A failed read (no level) does not make the old level fresh.
            batteryUpdatedAt: report.percent != null
                ? DateTime.now()
                : s.batteryUpdatedAt,
            isCharging: report.isCharging,
          ),
        );
      }
    } catch (e) {
      _log.fine('[OTA] battery refresh failed: $e');
    }

    final updatedAt = state.batteryUpdatedAt;
    final fresh =
        updatedAt != null &&
        DateTime.now().difference(updatedAt) <= _haloOtaBatteryMaxAge;
    return canStartHaloFirmwareUpdate(
      fresh ? state.batteryPercent : null,
      fresh && state.isCharging,
    );
  }

  /// Lua running: `0x16` makes main.lua push a `0x0C` report on its next tick.
  Future<HaloBatteryReport?> _awaitHaloBatteryReport(
    BrilliantDevice device,
  ) async {
    final reportFuture = device.dataResponse
        .map(HaloBatteryStatusParser.parse)
        .where((report) => report != null)
        .first
        .timeout(_haloOtaBatteryReportWait);
    unawaited(reportFuture.then((_) {}, onError: (Object _) {}));
    unawaited(
      _requestResponseBypassingBus(
        device: device,
        cmdFlag: 0x22,
        payload: const [DeviceProtocolFlags.checkFwVersionFlag],
        expectFlag: DeviceProtocolFlags.checkFwVersionFlag,
        timeout: _haloOtaBatteryReportWait,
      ).then((_) {}, onError: (Object _) {}),
    );
    try {
      return await reportFuture;
    } on TimeoutException {
      return null;
    }
  }

  /// REPL (PATH A): Lua is not running, so no `0x0C` reports arrive.
  Future<HaloBatteryReport?> _readHaloBatteryViaRepl(
    BrilliantDevice device,
  ) async {
    try {
      final raw = await _sendReplPrintIgnoringBinary(
        device,
        HaloOtaBatteryGate.replBatteryCommand,
        timeout: const Duration(seconds: 2),
      );
      return HaloOtaBatteryGate.parseReplReply(raw);
    } on TimeoutException {
      return null;
    }
  }

  /// Shows the update screen with the battery reason and polls battery so the
  /// message and the Update button follow charge / charger changes live.
  void _blockHaloFirmwareUpdateForBattery(
    BrilliantDevice device,
    String pathLabel, {
    required bool viaRepl,
  }) {
    _log.warning(
      '[OTA] blocked: battery ${state.batteryPercent ?? 'unknown'}% '
      'charging=${state.isCharging} — need '
      '${HaloOtaBatteryGate.minPercent}% or charger [$pathLabel]',
    );
    _safeUpdateState(
      (s) => s.copyWith(
        haloOtaWaitingForBattery: true,
        firmwareStatus: DeviceUpdateStatus.updateAvailable,
      ),
    );
    ref
        .read(bluetoothStatusProvider.notifier)
        .presentFirmwareUpdate(progress: 0.0, phase: 'Halo update ready');

    _haloOtaBatteryPollTimer?.cancel();
    _haloOtaBatteryPollInFlight = false;
    _haloOtaBatteryPollTimer = Timer.periodic(_haloOtaBatteryPollInterval, (_) {
      unawaited(_pollHaloBatteryForOta(device, viaRepl: viaRepl));
    });
  }

  Future<void> _pollHaloBatteryForOta(
    BrilliantDevice device, {
    required bool viaRepl,
  }) async {
    if (_haloOtaBatteryPollInFlight) {
      return;
    }
    final sameDevice = state.device?.device.remoteId == device.device.remoteId;
    if (!state.haloOtaWaitingForBattery ||
        !sameDevice ||
        !device.device.isConnected) {
      _stopHaloOtaBatteryWait();
      return;
    }
    _haloOtaBatteryPollInFlight = true;
    try {
      final wasOk = canStartHaloFirmwareUpdate(
        state.batteryPercent,
        state.isCharging,
      );
      final ok = await _refreshHaloBatteryForOta(device, viaRepl: viaRepl);
      if (ok != wasOk) {
        _log.info(
          '[OTA] battery ${ok ? 'ok' : 'blocked'}: '
          '${state.batteryPercent ?? 'unknown'}% charging=${state.isCharging}',
        );
      }
    } finally {
      _haloOtaBatteryPollInFlight = false;
    }
  }
}
