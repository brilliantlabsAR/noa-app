part of 'package:noa/controllers/device_controller.dart';

mixin DeviceControllerProtocolOps on DeviceControllerAudioOps {
  void _handleIncomingMessage(List<int> data) {
    if (data.isEmpty) {
      _log.warning("Received empty message");
      return;
    }

    // Track the message locally
    _trackMessage(data);

    // Handle the message based on its flag
    final flag = data[0];
    switch (flag) {
      case DeviceProtocolFlags.checkScriptVersionFlag: // Script version - expects "A_<hash>|P_<hash>"
        try {
          final payload = data.length > 1
              ? String.fromCharCodes(data.sublist(1)).trim()
              : '';
          final re = RegExp(r'^A_([0-9a-fA-F]{8,32})\|P_([0-9a-fA-F]{8,32})$');
          final m = re.firstMatch(payload);
          if (m != null) {
            final appV = m.group(1)!;
            final frameV = m.group(2)!;
            _log.info("Device script versions → A_$appV | P_$frameV");
            // Cache the exact payload; decision logic elsewhere will compare
            _safeUpdateState((s) => s.copyWith(currentScriptVersion: payload));
          } else {
            // Any unexpected format must be treated as invalid ⇒ force upload
            _log.warning("Unexpected script version format: '$payload'");
            _safeUpdateState(
              (s) => s.copyWith(
                currentScriptVersion: payload.isNotEmpty ? payload : 'unknown',
                scriptStatus: ScriptUploadStatus.uploading,
              ),
            );
          }
        } catch (e) {
          // Parsing failure ⇒ treat as invalid and require upload
          _log.warning("Error parsing script version: $e");
          _safeUpdateState(
            (s) => s.copyWith(
              currentScriptVersion: 'unknown',
              scriptStatus: ScriptUploadStatus.uploading,
            ),
          );
        }
        break;
      case DeviceDataFlags.keepalive:
        final source = data.length > 1
            ? data[1]
            : StandbyKeepaliveSource.timeout;
        if (source == StandbyKeepaliveSource.timeout) {
          _log.fine('Keepalive heartbeat from device (0xFE timeout)');
        } else {
          _log.info(
            'Keepalive wakeup from device (0xFE '
            '${StandbyKeepaliveSource.label(source)})',
          );
        }
        // Defer so DeviceController is not in the Riverpod graph of
        // standbyCoordinator (listen/read cycle on first keepalive).
        scheduleMicrotask(() {
          _onHaloKeepalive(source);
        });
        break;
      case DeviceDataFlags.audioNonFinal:
      case DeviceDataFlags.audioFinal:
        if (data.length > 1 &&
            ref
                .read(voiceActivityServiceProvider.notifier)
                .isDeviceStandbyAudioActive) {
          ref
              .read(voiceActivityServiceProvider.notifier)
              .ingestDeviceLc3Payload(Uint8List.fromList(data.sublist(1)));
        }
        break;
      case DeviceDataFlags.batteryStatus:
        final report = HaloBatteryStatusParser.parse(data);
        if (report != null) {
          _handleBatteryLevelUpdate(
            report.percent,
            isCharging: report.isCharging,
          );
        } else {
          _log.warning('Battery status packet missing level byte');
        }
        break;
      default:
      // other codes are handled by other dataResponse listeners
    }
  }

  void _onHaloKeepalive(int source) {
    if (_chargingHoldSetupPending && source == StandbyKeepaliveSource.button) {
      _chargingHoldSetupPending = false;
      _log.info(
        'Halo left charging hold (button) — re-running post-connection setup',
      );
      // Let Lua finish the hold exit (display / mic) before probing again.
      Future.delayed(const Duration(seconds: 1), () {
        if (!ref.mounted) {
          return;
        }
        unawaited(
          ref
              .read(bluetoothControllerProvider.notifier)
              .resumeSetupAfterChargingHold(),
        );
      });
    }
    if (source != StandbyKeepaliveSource.timeout) {
      final standby = ref.read(standbyCoordinatorProvider);
      if (standby.isInStandby && standby.listenOnWakeUsed) {
        final vas = ref.read(voiceActivityServiceProvider.notifier);
        final wakeLabel = StandbyKeepaliveSource.label(source);
        ref
            .read(standbyWakeRecorderProvider.notifier)
            .noteWakeupSource(wakeLabel);
        if (StandbyKeepaliveSource.isAadKeepaliveSource(source)) {
          ref
              .read(standbyWakeRecorderProvider.notifier)
              .noteAadWakeAccepted('keepalive:$wakeLabel');
          unawaited(vas.prepareStandbyAadWakePrewake());
          unawaited(vas.onStandbyWakeupSourceMicrophone());
        } else if (source == StandbyKeepaliveSource.button ||
            source == StandbyKeepaliveSource.tap) {
          vas.markDeviceMicRestartedForStandby();
          unawaited(vas.onDeviceMicRestartedAfterStandby());
        }
      }
    }
    final charging = ref.read(haloChargingSleepProvider);
    if (charging.isAsleep) {
      unawaited(
        ref
            .read(haloChargingSleepProvider.notifier)
            .onKeepalive(source: source),
      );
      return;
    }
    unawaited(
      ref.read(standbyCoordinatorProvider.notifier).onKeepalive(source: source),
    );
  }

  void _notifyStandbyEntered(StandbyReason reason) {
    scheduleMicrotask(() {
      unawaited(
        ref
            .read(standbyCoordinatorProvider.notifier)
            .onDeviceEnteredStandby(reason: reason),
      );
    });
  }

  void _handleBatteryLevelUpdate(int? rawLevel, {bool isCharging = false}) {
    final wasCharging = state.isCharging;
    if (rawLevel == null) {
      // Halo could not read its battery (firmware sends 0) — keep the last
      // good level and never raise a low-battery alert on it.
      _log.warning('Halo battery read failed — keeping last level');
      _safeUpdateState((s) => s.copyWith(isCharging: isCharging));
    } else {
      _log.fine('Halo battery level: $rawLevel% charging=$isCharging');
      _safeUpdateState(
        (s) => s.copyWith(
          batteryPercent: rawLevel,
          batteryUpdatedAt: DateTime.now(),
          isCharging: isCharging,
        ),
      );
    }
    if (wasCharging != isCharging) {
      scheduleMicrotask(() {
        ref
            .read(haloChargingSleepProvider.notifier)
            .onChargerChanged(wasCharging: wasCharging, isCharging: isCharging);
      });
    }

    final percent = rawLevel;
    if (percent == null) {
      return;
    }
    if (percent <= HaloBatteryConstants.lowBatteryThresholdPercent &&
        !_lowBatteryAlertShown) {
      _lowBatteryAlertShown = true;
      LocalNotificationService.showNotification(
        title: HaloBatteryConstants.lowBatteryAlertTitle,
        body: HaloBatteryConstants.lowBatteryMessage(percent),
      );
    } else if (percent >=
        HaloBatteryConstants.lowBatteryClearThresholdPercent) {
      _lowBatteryAlertShown = false;
    }
  }

  void _handleLuaStringMessage(String message) {
    ref.read(haloWakeFaultProvider.notifier).onDeviceLine(message);
    if (kDebugMode) {
      _log.info("Lua string message: '$message'");
    }

    // Detect hardware fault messages from Lua
    if (message.startsWith('HW_FAULT:')) {
      final parts = message.split(':');
      if (parts.length >= 2) {
        final faultType = parts[1];
        final currentFaults = Set<String>.from(state.hardwareFaults);
        currentFaults.add(faultType);
        _safeUpdateState((s) => s.copyWith(hardwareFaults: currentFaults));
        _log.warning("Hardware fault detected: $faultType");
      }
    }

    // Detect loop error messages from Lua
    if (message.startsWith('LOOP_ERROR:')) {
      _log.severe("Lua loop error: ${message.substring(11)}");
    }

    if (message == 'Entering charging standby') {
      scheduleMicrotask(() {
        unawaited(
          ref
              .read(haloChargingSleepProvider.notifier)
              .onDeviceEnteredChargingSleep(),
        );
      });
    }

    if (message == 'Entering standby') {
      _notifyStandbyEntered(StandbyReason.voiceIdle);
    }

    // "App started" / "App started|FAULTS:..." — fresh Lua boot, never inside
    // frame.standby. Clears a stale charging hold + LiveKit pause.
    if (message.toLowerCase().startsWith('app started')) {
      scheduleMicrotask(() {
        ref.read(haloChargingSleepProvider.notifier).onDeviceLuaRestarted();
      });
    }

    if (message == 'Wake layout ready') {
      final completer = _wakeLayoutReadyCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
      _wakeLayoutReadyCompleter = null;
      scheduleMicrotask(() {
        ref.read(haloChargingSleepProvider.notifier).onGlassesWokeFromHold();
      });
    }

    if (message == 'DISPLAY_WAKE_FAIL' ||
        message.contains('Wake display partial')) {
      _log.warning('Halo display wake issue from Lua: $message');
    }

    if (message.startsWith('AAD wake accepted')) {
      ref
          .read(standbyWakeRecorderProvider.notifier)
          .noteAadWakeAccepted(message);
      unawaited(
        ref
            .read(voiceActivityServiceProvider.notifier)
            .prepareStandbyAadWakePrewake(),
      );
    }

    if (message.startsWith('Standby: ignoring spurious AAD wake') ||
        message.startsWith('Standby: ignoring premature AAD wake')) {
      ref
          .read(standbyWakeRecorderProvider.notifier)
          .notePrematureAadIgnored(message);
    }

    if (message.startsWith('Wakeup source:')) {
      final source = message.substring('Wakeup source:'.length).trim();
      ref.read(standbyWakeRecorderProvider.notifier).noteWakeupSource(source);
      if (StandbyKeepaliveSource.isAadWakeupSource(source)) {
        unawaited(
          ref
              .read(voiceActivityServiceProvider.notifier)
              .onStandbyWakeupSourceMicrophone(),
        );
      }
    }

    if (message.startsWith('Early AAD LC3 pumped')) {
      unawaited(
        ref
            .read(voiceActivityServiceProvider.notifier)
            .onDeviceMicRestartedAfterStandby(),
      );
    }

    if (message.startsWith('Mic joined AAD early capture') ||
        message.startsWith('Mic started cold after wakeup') ||
        message.startsWith('Mic restarted after wakeup')) {
      final attemptsMatch = RegExp(r'attempts=(\d+)').firstMatch(message);
      final attempts = attemptsMatch != null
          ? int.tryParse(attemptsMatch.group(1)!) ?? 1
          : 1;
      ref
          .read(voiceActivityServiceProvider.notifier)
          .markDeviceMicRestartedForStandby(attempts: attempts);
      unawaited(
        ref
            .read(voiceActivityServiceProvider.notifier)
            .onDeviceMicRestartedAfterStandby(),
      );
    }

    // Update state with the latest message
    _safeUpdateState(
      (current) => current.copyWith(
        lastLuaMessage: message,
        luaMessageCount: current.luaMessageCount + 1,
      ),
    );

    // Emit to Lua message stream
    if (_luaMessageController != null && !_luaMessageController!.isClosed) {
      _luaMessageController!.add(message);
      _log.fine("✅ Emitted Lua message to stream");
    } else {
      _log.warning("❌ Lua message controller is null or closed");
    }
  }

  Future<List<int>> _requestResponseBypassingBus({
    required BrilliantDevice device,
    required int cmdFlag,
    required List<int> payload,
    required int expectFlag,
    Duration timeout = const Duration(milliseconds: 100),
  }) async {
    final len = payload.length;
    final packet = Uint8List(1 + 1 + 2 + len);
    packet[0] = 0x01;
    packet[1] = cmdFlag & 0xFF;
    packet[2] = (len >> 8) & 0xFF;
    packet[3] = len & 0xFF;
    if (len > 0) {
      packet.setAll(4, payload);
    }

    final responseFuture = device.dataResponse
        .where((data) => data.isNotEmpty && data[0] == expectFlag)
        .first
        .timeout(timeout);

    final tx = device.txChannel;
    if (tx == null) {
      throw const BrilliantBluetoothException(
        'TX characteristic not available',
      );
    }
    // Halo ≥0.8.10 refuses writes with ATT 0x11 while its Lua queue is full.
    await BleGattBusyRetry.run<void>(
      () => device.sendDataRawOnCharacteristic(
        packet,
        tx,
        awaitAppResponse: false,
      ),
    );

    final full = await responseFuture;
    return full.sublist(1);
  }

  Future<void> sendBreakSignal(BrilliantDevice device) async {
    try {
      await device.sendBreakSignal();
      state = state.copyWith(isLuaRunning: false);
    } catch (e) {
      _log.warning("Error sending break signal: $e");
      state = state.copyWith(lastError: e.toString());
    }
  }

  Future<void> sendResetSignal(BrilliantDevice device) async {
    try {
      await device.sendResetSignal();
      state = state.copyWith(isLuaRunning: false);
    } catch (e) {
      _log.warning("Error sending reset signal: $e");
      state = state.copyWith(lastError: e.toString());
    }
  }

  Future<void> sendPlainText(
    BrilliantDevice device,
    TxPlainText plainText,
  ) async {
    if (kDebugMode) {
      _log.info("Sending plain text: ${plainText.toString()}");
    }
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(
          device,
          DeviceProtocolFlags.messageResponseFlag,
          plainText.pack(),
        );
  }

  Future<void> sendSprite(BrilliantDevice device, TxSprite sprite) async {
    _log.info(
      "Sending sprite: ${sprite.width}x${sprite.height}, ${sprite.numColors} colors",
    );
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(device, DeviceProtocolFlags.singleDataFlag, sprite.pack());
  }

  Future<void> sendAutoExpSettings(
    BrilliantDevice device,
    TxAutoExpSettings expSettings,
  ) async {
    _log.info("Sending auto exposure settings");
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(device, DeviceProtocolFlags.singleDataFlag, expSettings.pack());
  }

  Future<void> sendManualExpSettings(
    BrilliantDevice device,
    TxManualExpSettings expSettings,
  ) async {
    _log.info("Sending manual exposure settings");
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(device, DeviceProtocolFlags.singleDataFlag, expSettings.pack());
  }

  Future<void> setupTapClickHandling(BrilliantDevice device) async {
    try {
      _log.info("Setting up tap/click handler");

      if (device.type == BrilliantDeviceType.halo) {
        // Listen for click events on Halo devices:
        _clickSubscription?.cancel();
        _clickSubscription = RxClick(
          clickFlag: DeviceDataFlags.clickEvent, // 0x0B
        ).attach(device.dataResponse).listen(_handleClicks);
      } else {
        // Listen for tap events on Frame devices:
        _tapSubscription?.cancel();
        _tapSubscription = RxTap(
          tapFlag: DeviceDataFlags.tapEvent, // 0x09
          threshold: const Duration(milliseconds: 500),
        ).attach(device.dataResponse).listen(_handleTaps);
      }

      // Send start tap/click command to device (same for both devices)
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.startTapClickFlag);

      // Re-sync Halo speaker volume after every connect/reconnect.
      // The Lua app resets halo_speaker_volume to 100 on each fresh load,
      // so we must always push the stored preference to the device here.
      if (device.type == BrilliantDeviceType.halo) {
        try {
          final vol = ref.read(haloVolumeProvider);
          final volPct = HaloVolumeLoudnessMap.firmwareVolumePercent(vol);
          _lastSentHaloVolumePct =
              null; // force send even if same value as before
          // Fresh Lua load resets gain/budget too — resend on next start.
          _lastSentHaloSpeakerGain = null;
          _lastSentHaloSpeakerBudget = null;
          _haloSpeakerBudgetOverride = null;
          // New connection (often right after the Bluetooth off/on the
          // stuck-write notice asks for): start the stuck check over.
          HaloAudioTxBridge.resetStuckStrikes();
          _haloTxFreshBindNext = false;
          _haloTxStuckNoticeShown = false;
          await _sendHaloSpeakerVolumePct(volPct);
          _log.fine('Synced Halo speaker volume to $volPct% after connect');
        } catch (e) {
          _log.fine('Failed to sync Halo speaker volume on connect: $e');
        }
        try {
          _lastSentHudFontSize = null;
          await syncHaloHudFontSize();
        } catch (e) {
          _log.fine('Failed to sync Halo HUD font on connect: $e');
        }
      }

      _log.info("Tap/Click handler setup complete");
    } catch (e) {
      _log.warning("Failed to setup tap/click handler: $e");
    }
  }

  Future<void> _handleTaps(int taps) async {
    try {
      _log.info("Tap detected: $taps tap(s)");
      if (taps == 1) {
        await _toggleAssistantAudio();
      } else if (taps == 2) {
        await _toggleLiveKitStreaming();
      }
    } catch (error) {
      _log.warning("Tap handling error: $error");
    }
  }

  Future<void> _handleClicks(ClickType type) async {
    try {
      _log.info("Click detected: ${type.name}");
      // A running Teleprompter step owns the button: next line or pause on a
      // press, finish on a long press.
      if (ref.read(teleprompterActiveProvider)) {
        if (type == ClickType.single || type == ClickType.long) {
          ref
              .read(teleprompterControlProvider)
              .add(
                type == ClickType.long
                    ? TeleprompterControl.longPress
                    : TeleprompterControl.press,
              );
          return;
        }
      }
      if (type == ClickType.single) {
        await _toggleAssistantAudio();
      } else if (type == ClickType.long) {
        await _toggleLiveKitStreaming();
      }
    } catch (error) {
      _log.warning("Click handling error: $error");
    }
  }

  @override
  void _stopMessageMonitoring() {
    if (!_isMonitoringActive) return;

    _log.info("Stopping message monitoring");
    _dataResponseStream?.cancel();
    _stringResponseStream?.cancel();
    _dataResponseStream = null;
    _stringResponseStream = null;
    _isMonitoringActive = false;

    // Log final statistics
    _logMessageStatistics();
  }

  String _getIncomingFlagDescription(int flag) {
    switch (flag) {
      case 0x01:
        return "Data ACK";
      case 0x05:
        return "Audio Data Non-Final";
      case 0x06:
        return "Audio Data Final";
      case 0x07:
        return "Photo Data Non-Final";
      case 0x08:
        return "Photo Data Final";
      case 0x09:
        return "Tap Event";
      case 0x0A:
        return "IMU Data";
      case 0x0B:
        return "Click Event";
      case DeviceDataFlags.batteryStatus:
        return "Battery Status";
      case 0x11:
        return "Auto Exposure Data";
      case 0x12:
        return "Metering Data";
      // Application-specific responses
      case 0x16:
        return "Firmware Version Reponse";
      case 0x17:
        return "Script Version Response";
      default:
        return "Unknown";
    }
  }

  void _logMessageStatistics() {
    if (_messageTypeCounts.isEmpty) {
      _log.info("No messages received");
      return;
    }

    _log.info("=== Message Statistics ===");
    _log.info("Total messages: $_messageCount");
    _log.info("Message type breakdown:");

    // Sort by count descending
    final sortedEntries = _messageTypeCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    for (final entry in sortedEntries) {
      final flag = entry.key;
      final count = entry.value;
      final percentage = (count * 100.0 / _messageCount).toStringAsFixed(1);
      _log.info(
        "  0x${flag.toRadixString(16).padLeft(2, '0')} (${_getIncomingFlagDescription(flag)}): $count messages ($percentage%)",
      );
    }

    if (_isMonitoringActive && _lastMessageTime != null) {
      final timeSinceStart = DateTime.now().difference(
        _lastMessageTime!.subtract(Duration(milliseconds: _messageCount * 10)),
      );
      if (timeSinceStart.inSeconds > 0) {
        final messagesPerSecond = _messageCount / timeSinceStart.inSeconds;
        _log.info(
          "Average rate: ${messagesPerSecond.toStringAsFixed(1)} msg/sec",
        );
      }
    }
    _log.info("========================");
  }

  Future<void> requestPhoto(
    BrilliantDevice device, {
    int? qualityIndex,
    int? resolution,
  }) async {
    final int qIndex =
        qualityIndex ?? DeviceControllerCore._defaultQualityIndex;
    // Prefer enum if available
    int res;
    try {
      res = (device.type == BrilliantDeviceType.frame)
          ? (resolution ?? DeviceControllerCore._frameResolution)
          : (resolution ?? DeviceControllerCore._haloResolution);
    } catch (_) {
      // Fallback to Frame defaults if device.type not accessible
      res = resolution ?? DeviceControllerCore._frameResolution;
    }

    await ref
        .read(haloDeviceBusProvider.notifier)
        .triggerCapture(device, resolution: res, qualityIndex: qIndex);
    _log.info("Capture requested: res=$res, qualityIndex=$qIndex");
  }

  Map<String, dynamic> getUIEventStats() {
    return {
      'listenerActive': _isMonitoringActive,
      'streamActive':
          _uiEventController != null && !_uiEventController!.isClosed,
      'messageCount': _messageCount,
      'lastEventTime': _lastMessageTime?.toIso8601String(),
    };
  }

  @override
  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  Future<List<int>> requestResponse({
    required BrilliantDevice device,
    required int cmdFlag,
    required List<int> payload,
    required int expectFlag,
    Duration timeout = const Duration(seconds: 2),
  }) async {
    _log.fine(
      () =>
          'RR SEND flag=0x${cmdFlag.toRadixString(16)} expect=0x${expectFlag.toRadixString(16)} len=${payload.length} timeout=${timeout.inMilliseconds}ms',
    );
    final result = await ref
        .read(haloDeviceBusProvider.notifier)
        .sendAndExpect(
          device,
          cmdFlag: cmdFlag,
          payload: payload,
          expectFlag: expectFlag,
          timeout: timeout,
        );
    _log.fine(
      () =>
          'RR RECV flag=0x${expectFlag.toRadixString(16)} len=${result.length}',
    );
    return result;
  }

  void _trackMessage(List<int> data) {
    if (data.isEmpty) {
      _log.warning("Received empty message");
      return;
    }

    _messageCount++;
    _lastMessageTime = DateTime.now();

    final flag = data[0];
    _messageTypeCounts[flag] = (_messageTypeCounts[flag] ?? 0) + 1;
  }

  void _startMessageMonitoring(BrilliantDevice device) {
    if (_isMonitoringActive && _dataResponseStream != null) {
      _log.info("Message monitoring already active");
      return;
    }

    _log.info("Starting message monitoring");
    _isMonitoringActive = true;
    _messageCount = 0;
    _messageTypeCounts.clear();
    _lastMessageTime = null;

    // Cancel any existing subscriptions to start fresh
    _dataResponseStream?.cancel();
    _stringResponseStream?.cancel();

    // Set up data response listener
    _dataResponseStream = device.dataResponse.listen(
      (List<int> data) {
        _handleIncomingMessage(data);
      },
      onError: (error) {
        _log.severe("Data response stream error: $error");
        _isMonitoringActive = false;
      },
      onDone: () {
        _log.warning("Data response stream closed");
        _isMonitoringActive = false;
      },
    );

    // Set up string response listener for Lua print output
    _stringResponseStream = device.stringResponse.listen(
      (String message) {
        // TODO remove all the JSON string Lua message handling
        _handleLuaStringMessage(message);
      },
      onError: (error) {
        _log.severe("String response stream error: $error");
      },
      onDone: () {
        _log.warning("String response stream closed");
      },
    );

    _log.info("Message monitoring started - listening for all Frame responses");
  }
}
