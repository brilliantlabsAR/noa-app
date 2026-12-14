part of 'package:noa/controllers/device_controller.dart';

mixin DeviceControllerCore on _$DeviceController {
  // Cross-domain hooks implemented by [DeviceControllerOps].
  void _stopHeartbeat();
  void _stopMessageMonitoring();
  void _scheduleHaloVolumeUpdate(double volume0to1);
  void cancelPostConnectionSetup({bool preserveScriptUpload = false});

  // Stream subscriptions (instance fields, not static)
  StreamSubscription? _dataResponseStream;
  StreamSubscription? _stringResponseStream;
  StreamSubscription<int>? _tapSubscription;
  StreamSubscription<ClickType>? _clickSubscription;
  Timer? _responseTimeout;
  Timer? _heartbeatTimer;

  // Script manager for local versions and loading scripts
  late final ScriptManager _scriptManager;

  // Lua message stream for real-time communication
  StreamController<String>? _luaMessageController;
  Stream<String>? _luaMessageStream;

  // Halo speaker output encoder (isolate) and PCM output buffer
  Lc3EncoderService? _lc3Encoder;
  Lc3PacketPacer? _lc3PacketPacer;
  StreamSubscription? _lc3Sub;

  /// Shared TTS loudness chain for Halo LC3 (cloud + on-device). Reset on
  /// speaker start / invalidate so envelope state does not leak across sessions.
  TtsPcmConditioner? _ttsPcmConditioner;

  /// When true, LC3 frames go to native [HaloAudioTxBridge] instead of Dart pacer.
  bool _useNativeHaloAudioTx = false;

  /// Next native bind asks iOS for a new manager (stuck write path seen once).
  bool _haloTxFreshBindNext = false;

  /// "Reset Bluetooth" notice already shown for this Halo connection.
  bool _haloTxStuckNoticeShown = false;

  /// Sample rate of the live [_lc3Encoder]; reinit when [haloSpeakerLc3SampleRateHz] changes.
  int? _lc3EncoderSampleRateHz;

  /// Single-flight for the full [startHaloSpeakerOutput] body (bind + startPlayback
  /// + silence). Without this, hybrid cloud PCM frames race dozens of starts and
  /// flood GATT (`ERROR_GATT_WRITE_REQUEST_BUSY` → choppy Halo TTS).
  Future<void>? _haloSpeakerStartInFlight;

  /// Bumped when a stuck start is abandoned so a late body cannot re-arm.
  int _haloSpeakerStartGeneration = 0;

  /// True only after startPlayback + warm-up silence succeed. Encoder/bind alone
  /// must not count as ready or concurrent callers skip the real arming step.
  bool _haloSpeakerPlaybackArmed = false;

  /// Throttle [ensureHaloSpeakerPlayback] startPlayback re-arms.
  DateTime? _lastHaloPlaybackRearmAt;

  /// Single-flight for soft [ensureHaloSpeakerPlayback] (not full start).
  Future<void>? _haloSpeakerEnsureInFlight;

  /// Min gap between startPlayback GATT writes while LC3 TX is hot.
  static const Duration _haloPlaybackRearmMinInterval = Duration(
    milliseconds: 800,
  );

  /// Set by [clearHaloSpeakerQueue] / barge flush — next ensure must startPlayback
  /// even if Dart still thinks the speaker is armed (underrun comfort silence).
  bool _haloSpeakerNeedsPlaybackRearm = false;

  Timer? _haloVolumeDebounce;
  int? _lastSentHaloVolumePct;

  /// Last gain / budget Lua accepted. Each 0x73 / 0x74 re-runs speaker.start
  /// while the speaker is on (full stop + restart, queued audio dropped), so
  /// only send on change. Cleared with the volume cache on connect.
  int? _lastSentHaloSpeakerGain;
  int? _lastSentHaloSpeakerBudget;

  /// Dev Tools speaker budget; null = the normal value. Cleared on every
  /// connect so a test value never outlives the session.
  int? _haloSpeakerBudgetOverride;

  /// Last message that re-runs Lua `frame.speaker.start` (first-word logs).
  DateTime? _lastHaloSpeakerRestartAt;
  String? _lastHaloSpeakerRestartReason;
  Timer? _hudFontDebounce;
  int? _lastSentHudFontSize;

  /// Session BLE link flag — set by [BluetoothController] to avoid reading
  /// [bluetoothControllerProvider] from LC3 timer callbacks (circular dep).
  bool _bleLinkConnected = false;

  void setBleLinkConnected(bool connected) {
    _bleLinkConnected = connected;
    // Tear down LC3 TX on every link-down sync so reconnect cannot enqueue
    // into a dead native pacer while Dart still thinks it is armed.
    if (!connected) {
      onBleLinkLostForHaloSpeaker();
    }
  }

  /// Hook for [DeviceControllerAudioOps] — invalidate Halo speaker TX on link loss.
  void onBleLinkLostForHaloSpeaker() {}

  /// True when Halo BLE is usable for LC3 downlink. Prefer the explicit flag
  /// from [BluetoothController]; fall back to a bound Halo device so reconnect
  /// paths that missed [setBleLinkConnected] do not drop TTS packets.
  bool _assumeBleLinkUpForLc3() {
    if (_bleLinkConnected) {
      return true;
    }
    final device = state.device;
    return device != null && device.type == BrilliantDeviceType.halo;
  }

  /// Prevents overlapping [performPostConnectionSetup] runs.
  bool _isPerformingPostConnectionSetup = false;

  /// Bumped when setup is cancelled (e.g. Phone mode switch) so in-flight work exits.
  int _postConnectionSetupEpoch = 0;

  /// Injected during [performPostConnectionSetup] so setup can abort on BLE loss
  /// without reading [bluetoothControllerProvider] (circular while BT owns setup).
  bool Function()? _activeBleLinkDownCheck;

  /// Injected during [performPostConnectionSetup] so Halo OTA completion can
  /// schedule reconnect without re-entering [bluetoothControllerProvider].
  Future<void> Function(String deviceId)? _onHaloFirmwareUpdateSucceeded;

  /// Injected when Halo OTA finishes but BLE reconnect must be skipped.
  void Function(String reason)? _onAbandonHaloPostUpdateReconnect;

  // UI event stream for button and slider interactions
  StreamController<Map<String, dynamic>>? _uiEventController;
  Stream<Map<String, dynamic>>? _uiEventStream;

  // Message tracking for debugging (instance fields)
  int _messageCount = 0;
  final Map<int, int> _messageTypeCounts = {};
  DateTime? _lastMessageTime;
  bool _isMonitoringActive = false;

  /// Setup saw Halo in the Lua charging hold and skipped script/firmware
  /// checks. The next button keepalive re-runs post-connection setup.
  bool _chargingHoldSetupPending = false;

  /// Prevents repeated low-battery toasts until level recovers.
  bool _lowBatteryAlertShown = false;

  /// Polls Halo battery while a firmware update waits on the battery rule.
  Timer? _haloOtaBatteryPollTimer;
  bool _haloOtaBatteryPollInFlight = false;

  /// Ends the OTA battery wait (poll + UI flag). Safe to call any time.
  void _stopHaloOtaBatteryWait() {
    _haloOtaBatteryPollTimer?.cancel();
    _haloOtaBatteryPollTimer = null;
    _haloOtaBatteryPollInFlight = false;
    if (state.haloOtaWaitingForBattery) {
      _safeUpdateState((s) => s.copyWith(haloOtaWaitingForBattery: false));
    }
  }

  Completer<void>? _wakeLayoutReadyCompleter;

  // Shared camera defaults (LOW quality for now)
  static const int _frameResolution = DevicePhotoDefaults.frameResolution;
  static const int _haloResolution = DevicePhotoDefaults.haloResolution;
  static const int _defaultQualityIndex =
      DevicePhotoDefaults.defaultQualityIndex; // 1 => LOW

  // Message handling callbacks (instance-based)

  // Safe state update helper to prevent disposed widget errors
  void _safeUpdateState(DeviceState Function(DeviceState) updater) {
    if (!ref.mounted) {
      _log.fine("Skipping state update - DeviceController disposed/unmounted");
      return;
    }
    state = updater(state);
  }

  DeviceState buildDeviceState() {
    HaloAudioTxBridge.onNativeLinkLost = () {
      onBleLinkLostForHaloSpeaker();
    };
    ref.onDispose(() {
      HaloAudioTxBridge.onNativeLinkLost = null;
      _dataResponseStream?.cancel();
      _stringResponseStream?.cancel();
      _tapSubscription?.cancel();
      _clickSubscription?.cancel();
      _responseTimeout?.cancel();
      _stopHeartbeat();
      _stopMessageMonitoring();
      _uiEventController?.close();
      _luaMessageController?.close();
      _lc3Encoder?.dispose();
      if (_useNativeHaloAudioTx) {
        unawaited(HaloAudioTxBridge.stop());
        _useNativeHaloAudioTx = false;
      }
      _lc3PacketPacer?.dispose();
      _haloVolumeDebounce?.cancel();
      _hudFontDebounce?.cancel();
    });

    // Initialize script manager
    _scriptManager = ScriptManager();

    // Initialize UI event stream
    _uiEventController = StreamController<Map<String, dynamic>>.broadcast();
    _uiEventStream = _uiEventController!.stream;

    // Initialize Lua message stream
    _luaMessageController = StreamController<String>.broadcast();
    _luaMessageStream = _luaMessageController!.stream;

    ref.listen<double>(haloVolumeProvider, (previous, next) {
      _scheduleHaloVolumeUpdate(next);
    });

    return const DeviceState();
  }

  // Check firmware version - simple, lightweight method

  /// Check script version using protocol message

  /// Show splash screen (Halo only)
  /// Note: sends strings in REPL mode, only use when Lua is confirmed to be in break state
  static Future<void> _showSplashScreen(BrilliantDevice device) async {
    await device.sendString(
      'frame.display.power_save(false);frame.display.clear();frame.display.brightness(50);print(0)',
      log: false,
    );

    // # 4 colours, darkest to lightest
    const cols = [0x000000, 0x61A4EA, 0x72B5F9, 0x9FCBFF, 0xECF3FF];

    // website font bitmap
    const N = [0xC6, 0xE6, 0xF6, 0xDE, 0xCE, 0xC6];
    const O = [0x7C, 0xC6, 0xC6, 0xC6, 0xC6, 0x7C];
    const A = [0x7C, 0xC6, 0xC6, 0xFE, 0xC6, 0xC6];

    // Transpose and concatenate: [N[0], O[0], A[0], N[1], O[1], A[1], ...]
    final bitmap = <int>[];
    for (int i = 0; i < 6; i++) {
      bitmap.add(N[i]);
      bitmap.add(O[i]);
      bitmap.add(A[i]);
    }

    // convert to a string of hex values, e.g. "\xC6\xE6\xF6..."
    final bitmapStr = StringBuffer();
    for (final b in bitmap) {
      bitmapStr.write(
        '\\x${b.toRadixString(16).toUpperCase().padLeft(2, '0')}',
      );
    }

    // write cols into a string of hex values, e.g. "\x00\x61\xA4..."
    final paletteStr = StringBuffer();
    for (final c in cols) {
      paletteStr.write(
        '\\x${((c >> 16) & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')}',
      );
      paletteStr.write(
        '\\x${((c >> 8) & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')}',
      );
      paletteStr.write(
        '\\x${((c >> 0) & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')}',
      );
    }

    // send the bitmap to the display scaled with colored drop-shadow
    // 3 letters * 8*scale wide, center horizontally, Lua offset by 1
    // 6*scale (+ 3*scale in shadows) high, center vertically, Lua offset by 1
    const int scale = 5;
    const int xPos = (256 - (3 * 8 * scale)) ~/ 2 + 1;
    const int yPos = (256 - ((6 + 3) * scale)) ~/ 2 + 1;

    for (int i = 0; i < 4; i++) {
      final y = yPos + scale * (3 - i);
      final luaCmd =
          "frame.display.bitmap($xPos, $y, 24, 2, $i, '$bitmapStr', {x_scale=$scale, y_scale=$scale, palette_data='$paletteStr'});print(0)";
      await device.sendString(luaCmd, log: false);
    }
  }

  /// Upload Lua scripts to device

  /// Extract firmware version from device response.
  /// Accepts either:
  /// - combined string: "f_v:<ver>|a_v:<app>|p_v:<pkg>"
  /// - plain firmware version like "v25.080.0838" or "0.8.4"
  /// Returns empty string when no valid version pattern is found.

  // Original upload method implementation moved to FrameScriptService

  // Stop Lua app - extracted from AppLogicModel.stopLuaApp state

  /// Send break signal to stop Lua app

  /// Check if Lua is in break state (REPL mode)

  /// Probe device to detect if Lua app is running.
  /// Returns ProbeResult with version info if device responds, or responded=false if timeout.

  /// Quick request/response without SDK-level wait for the write.

  /// Clears a stale Lua AAD callback left by an older on-device script.
  /// Firmware keeps the handler registered until explicitly cleared via REPL.

  /// Brief pause after break signal so stale Lua strings drain from the channel.

  /// Check firmware version via REPL when device is in break state.
  /// Retries up to [maxAttempts] when the response is missing or invalid.

  /// Wait for "App started" message from Lua after require('main')

  /// @deprecated Use [startHaloFirmwareUpdateIfNeeded] — kept for call-site migration.

  /// PATH A: Device didn't respond to probe - in REPL or no Lua running

  /// PATH B: Device responded to probe - Lua app is running

  /// Trigger firmware update by entering DFU mode

  /// Trigger firmware update for a specific device (sets device in state first)

  // Enhanced firmware update via DFU with granular progress tracking

  // Complete DFU update flow including reconnection

  // Dedicated firmware update coordinator with complete progress tracking

  // Handle post-firmware reconnection and script re-upload preparation

  // Check if we're in a post-firmware update state requiring script re-upload

  // Enhanced firmware update detection for auto-reconnection scenarios

  // Send break signal to device

  // Send reset signal to device

  // Send layout bytecode to Frame -- Commented out temporarily
  // Future<void> sendLayout(BrilliantDevice device, TxLayout layoutMsg) async {
  //   await _sendMessageWithRetry(device, () async {
  //     _log.info(
  //       "Sending layout with ${layoutMsg.bytecode.length} bytes of bytecode",
  //     );
  //     await device.sendMessage(
  //       DeviceProtocolFlags.singleDataFlag,
  //       layoutMsg.pack(),
  //     );
  //   }, "layout");
  // }

  // Send UI command to Frame
  // Future<void> sendUICommand(
  //   BrilliantDevice device,
  //   TxUICommand command,
  // ) async {
  //   try {
  //     _log.info("Sending UI command: ${command.command}");
  //     await device.sendMessage(
  //       DeviceProtocolFlags.singleDataFlag,
  //       command.pack(),
  //     );
  //   } catch (e) {
  //     _log.warning("Error sending UI command: $e");
  //     state = state.copyWith(lastError: e.toString());
  //     rethrow;
  //   }
  // }

  // Send animation command to Frame
  // Future<void> sendAnimationCommand(
  //   BrilliantDevice device,
  //   TxAnimation animation,
  // ) async {
  //   try {
  //     _log.info(
  //       "Sending animation command for widget ${animation.widgetId}: ${animation.command}",
  //     );
  //     await device.sendMessage(
  //       DeviceProtocolFlags.singleDataFlag,
  //       animation.pack(),
  //     );
  //   } catch (e) {
  //     _log.warning("Error sending animation command: $e");
  //     state = state.copyWith(lastError: e.toString());
  //     rethrow;
  //   }
  // }

  // Send plain text to Frame

  // Send sprite to Frame

  // Send auto exposure settings to Frame

  // Send manual exposure settings to Frame

  // Start main script

  // Initialize script version (call this during app startup)
  Future<void> initialize() async {
    await DeviceFirmwareVersions.loadScriptVersion();
  }

  /// Set up tap handling for the connected device

  /// Handle tap events from the device

  /// Handle click events from the device

  /// UI entry (Home mic) — same path as Halo single-click audio toggle.

  /// Re-arms Halo speaker playback after device standby or Lua mic cycles.
  ///
  /// The phone LC3 encoder may still be alive while firmware has stopped
  /// playback — on-device TTS would enqueue frames with nowhere to play.

  /// Completes when Lua prints `Wake layout ready`, or [timeout] elapses.

  /// Starts in-app Halo mcumgr update when [firmwareVersion] is below required.
  ///
  /// Returns true when the update flow started (caller should exit setup).
  /// Returns false for Frame devices, empty version, or firmware already current.

  /// Stops an in-flight [performPostConnectionSetup] and clears transient UI state.
  ///
  /// When [preserveScriptUpload] is true (BLE dropped mid-upload), keep
  /// [ScriptUploadStatus.uploading] so the next reconnect resumes via
  /// [_forceScriptReuploadAfterInterrupt].

  /// Clears stale setup flags from a prior session so version-check UI waits
  /// for this connection's probe instead of fast-pathing on old state.

  /// Re-upload scripts when the prior session interrupted an in-flight upload.

  // Perform complete Frame post-connection setup with simplified, linear flow.
  /// Returns `true` when setup finished (scripts synced, Lua running).
  /// Returns `false` when aborted, interrupted, or waiting on DFU reboot.

  /// Stop message monitoring (instance-based)

  /// Public method to handle incoming data from iOS Bluetooth

  // Get human-readable flag description for Frame->Phone messages

  // Get human-readable flag description for Phone->Frame messages

  // Log message statistics

  // Send home layout
  // Future<void> sendHomeLayout(BrilliantDevice device) async {
  //   return await FrameUIService.sendHomeLayout(device);
  // }

  // // Send loading layout with custom message
  // Future<void> sendLoadingLayout(BrilliantDevice device, String message) async {
  //   return await FrameUIService.sendLoadingLayout(device, message);
  // }

  // // Send error layout
  // Future<void> sendErrorLayout(BrilliantDevice device, String error) async {
  //   return await FrameUIService.sendErrorLayout(device, error);
  // }

  // Send notification layout
  // Future<void> sendNotificationLayout(
  //   BrilliantDevice device,
  //   String title,
  //   String message,
  // ) async {
  //   try {
  //     // Truncate messages if too long
  //     final displayTitle = title.length > 30
  //         ? '${title.substring(0, 27)}...'
  //         : title;
  //     final displayMessage = message.length > 60
  //         ? '${message.substring(0, 57)}...'
  //         : message;

  //     final layout = FrameLayoutBuilder()
  //         .clear()
  //         .rect(x: 40, y: 40, width: 560, height: 320, filled: false, color: 15)
  //         .text(x: 60, y: 60, text: displayTitle, color: 15)
  //         .line(x1: 60, y1: 100, x2: 580, y2: 100, color: 8)
  //         .text(x: 60, y: 130, text: displayMessage, color: 15)
  //         .button(
  //           id: 1,
  //           x: 450,
  //           y: 300,
  //           width: 100,
  //           height: 40,
  //           text: "OK",
  //           color: 15,
  //         )
  //         .build(name: 'notification_layout');

  //     await sendLayout(device, TxLayout.fromLayout(layout));
  //     _log.info("Sent notification layout - Title: $title");
  //   } catch (e) {
  //     _log.warning("Error sending notification layout: $e");
  //     state = state.copyWith(lastError: e.toString());
  //   }
  // }

  // // Send progress layout with percentage
  // Future<void> sendProgressLayout(
  //   BrilliantDevice device,
  //   String title,
  //   int percentage,
  // ) async {
  //   try {
  //     final layout = FrameLayoutBuilder()
  //         .clear()
  //         .text(x: 50, y: 100, text: title, color: 15)
  //         .progressBar(
  //           id: 1,
  //           x: 50,
  //           y: 200,
  //           width: 540,
  //           height: 40,
  //           value: 0,
  //           targetValue: percentage,
  //           animationDuration: const Duration(milliseconds: 500),
  //           color: 15,
  //         )
  //         .text(x: 280, y: 280, text: "$percentage%", color: 15)
  //         .build(name: 'progress_layout');

  //     await sendLayout(device, TxLayout.fromLayout(layout));
  //     _log.info("Sent progress layout: $title ($percentage%)");
  //   } catch (e) {
  //     _log.warning("Error sending progress layout: $e");
  //     state = state.copyWith(lastError: e.toString());
  //   }
  // }

  // // Send settings layout
  // Future<void> sendSettingsLayout(BrilliantDevice device) async {
  //   try {
  //     final layout = FrameLayoutBuilder()
  //         .clear()
  //         .settingsIcon(50, 50)
  //         .text(x: 100, y: 50, text: "Settings", color: 15)
  //         .battery(x: 550, y: 50, color: 15)
  //         .button(
  //           id: 1,
  //           x: 50,
  //           y: 150,
  //           width: 250,
  //           height: 50,
  //           text: "Brightness",
  //           color: 15,
  //         )
  //         .slider(
  //           id: 2,
  //           x: 320,
  //           y: 160,
  //           width: 200,
  //           height: 30,
  //           value: 75,
  //           maxValue: 100,
  //           color: 15,
  //         )
  //         .button(
  //           id: 3,
  //           x: 50,
  //           y: 230,
  //           width: 250,
  //           height: 50,
  //           text: "WiFi",
  //           color: 15,
  //         )
  //         .wifiIcon(320, 240)
  //         .button(
  //           id: 4,
  //           x: 50,
  //           y: 310,
  //           width: 250,
  //           height: 50,
  //           text: "Firmware",
  //           color: 15,
  //         )
  //         .text(
  //           x: 320,
  //           y: 325,
  //           text: state.currentFirmwareVersion.isNotEmpty
  //               ? state.currentFirmwareVersion
  //               : "Unknown",
  //           color: 10,
  //         )
  //         .build(name: 'settings_layout');

  //     await sendLayout(device, TxLayout.fromLayout(layout));
  //     _log.info("Sent settings layout to device");
  //   } catch (e) {
  //     _log.warning("Error sending settings layout: $e");
  //     state = state.copyWith(lastError: e.toString());
  //   }
  // }

  // // Send camera layout
  // Future<void> sendCameraLayout(BrilliantDevice device) async {
  //   try {
  //     final layout = FrameLayoutBuilder()
  //         .clear()
  //         .text(x: 50, y: 50, text: "Camera", color: 15)
  //         .battery(x: 550, y: 50, color: 15)
  //         .rect(
  //           x: 100,
  //           y: 120,
  //           width: 440,
  //           height: 180,
  //           filled: false,
  //           color: 15,
  //         )
  //         .text(x: 250, y: 200, text: "Viewfinder", color: 8)
  //         .button(
  //           id: 1,
  //           x: 250,
  //           y: 340,
  //           width: 140,
  //           height: 50,
  //           text: "Capture",
  //           color: 15,
  //         )
  //         .backIcon(50, 340)
  //         .build(name: 'camera_layout');

  //     await sendLayout(device, TxLayout.fromLayout(layout));
  //     _log.info("Sent camera layout to device");
  //   } catch (e) {
  //     _log.warning("Error sending camera layout: $e");
  //     state = state.copyWith(lastError: e.toString());
  //   }
  // }

  // Reset controller state
  void reset() {
    cancelPostConnectionSetup();
    _stopHaloOtaBatteryWait();
    _lowBatteryAlertShown = false;
    _dataResponseStream?.cancel();
    _stringResponseStream?.cancel();
    // Null refs so _stopMessageMonitoring doesn't double-cancel and
    // _isMonitoringActive stays coherent after reset.
    _dataResponseStream = null;
    _stringResponseStream = null;
    _isMonitoringActive = false;
    _tapSubscription?.cancel();
    // Single tap subscription only
    _responseTimeout?.cancel();
    state = const DeviceState();
  }

  // Clean up resources
  void dispose() {
    _haloOtaBatteryPollTimer?.cancel();
    _stopMessageMonitoring();
    _tapSubscription?.cancel();
    _responseTimeout?.cancel();
    _uiEventController?.close();
    _luaMessageController?.close();
    _lc3Encoder?.dispose();
    if (_useNativeHaloAudioTx) {
      unawaited(HaloAudioTxBridge.stop());
      _useNativeHaloAudioTx = false;
    }
    _lc3PacketPacer?.dispose();
  }

  // === Photo Capture Utilities ===
  // Use these helpers anywhere we need to trigger a capture from the controller.

  // Public API for Lua message handling

  /// Stream of Lua messages from the Frame device
  Stream<String>? get luaMessages => _luaMessageStream;

  /// Check if Lua message listener is active
  bool get isLuaMessageListenerActive => state.isLuaMessageListenerActive;

  /// Start listening for Lua messages (automatically starts when device connects)

  /// Stop listening for Lua messages

  /// Send a Lua command to the Frame device

  /// Send a Lua command and wait for response

  /// Get statistics about Lua messages received

  // Public API for UI event handling

  /// Stream of UI events (button presses, slider changes) from the Frame device
  Stream<Map<String, dynamic>>? get uiEvents => _uiEventStream;

  /// Check if UI event listening is active (tied to message monitoring)
  bool get isUIEventListenerActive => _isMonitoringActive;

  /// Start listening for UI events (automatically starts with message monitoring)

  /// Stop listening for UI events

  /// Send a UI command to a specific widget (button, slider, etc.)
  // Future<void> sendWidgetCommand(
  //   BrilliantDevice device,
  //   int widgetId,
  //   String command, {
  //   Map<String, dynamic>? parameters,
  // }) async {
  //   try {
  //     _log.info("Sending widget command to widget $widgetId: $command");

  //     // Create UI command with widget targeting
  //     // Convert string command to command data for widget
  //     final commandData = utf8.encode('$command:$widgetId');
  //     final uiCommand = TxUICommand(
  //       TxUICommand.CMD_SET_VALUE, // Use a valid command constant
  //       Uint8List.fromList(commandData),
  //     );

  //     await sendUICommand(device, uiCommand);
  //   } catch (e) {
  //     _log.warning("Error sending widget command: $e");
  //     _safeUpdateState((current) => current.copyWith(lastError: e.toString()));
  //     rethrow;
  //   }
  // }

  /// Get statistics about UI events received

  /// Check if Lua is in break state on the device

  // ===== Request/Response API =====

  /// Send a command and wait for a specific response flag
  /// Uses simple stream.first pattern - no complex correlator needed since we send sequentially

  // ===== Message Tracking =====

  /// Track incoming messages for debugging

  /// Format bytes for logging

  /// Start message monitoring on the device (instance-based)

  // Shared setup helpers (called from firmware/scripts ops).

  Future<void> _disarmHaloAadViaRepl(BrilliantDevice device) async {
    if (device.type != BrilliantDeviceType.halo) {
      return;
    }
    try {
      _log.info('Clearing stale Halo AAD callback via REPL');
      await device.sendString(
        'pcall(function() frame.microphone.aad_callback(nil) end)',
        awaitResponse: false,
        log: false,
      );
      await Future.delayed(const Duration(milliseconds: 150));
    } catch (e) {
      _log.warning('Failed to clear Halo AAD callback: $e');
    }
  }

  Future<bool> _awaitLuaAppStarted({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      // If we've already observed the startup message on the Lua stream, do not wait.
      final lastMsg = state.lastLuaMessage;
      if (lastMsg.isNotEmpty && lastMsg.toLowerCase().contains('app started')) {
        _log.info(
          "Startup confirmation already observed; proceeding without wait",
        );
        return true;
      }
      _log.info("Waiting for 'App started' message...");
      // Peripheral power-save faults (HW_FAULT:Display/Camera) are emitted BEFORE
      // the authoritative "App started|FAULTS:..." line. They mean a peripheral
      // failed to wake — not that the Lua app failed to start — so they must not
      // short-circuit this wait. Only a real module crash ("error executing
      // module") or timeout counts as a startup failure; faults are recorded by
      // [_handleLuaStringMessage] and surfaced via the connected-with-fault UI.
      final message = await _luaMessageController!.stream
          .where((msg) {
            final lower = msg.toLowerCase();
            return lower.contains('app started') ||
                lower.contains('error executing module');
          })
          .first
          .timeout(timeout);

      final lower = message.toLowerCase();
      if (lower.contains('app started')) {
        // Parse faults if present: "App started|FAULTS:Display,Camera"
        if (message.contains('|FAULTS:')) {
          final faultPart = message.split('|FAULTS:').last;
          final faults = faultPart
              .split(',')
              .map((f) => f.trim())
              .where((f) => f.isNotEmpty)
              .toSet();
          _safeUpdateState((s) => s.copyWith(hardwareFaults: faults));
          _log.warning("App started with hardware faults: $faults");
        }
        _log.info("Received startup confirmation: $message");
        return true;
      }

      _log.warning("Lua startup error observed: $message");
      _safeUpdateState((s) => s.copyWith(lastError: message));
      return false;
    } on TimeoutException {
      _log.warning("Timeout waiting for startup message");
      return false;
    }
  }

  bool _isBleLinkDown() {
    final injected = _activeBleLinkDownCheck;
    if (injected != null) {
      return injected();
    }
    final conn = ref.read(bluetoothControllerProvider).connectionState;
    return conn == BluetoothConnectionState.disconnected ||
        conn == BluetoothConnectionState.offline ||
        conn == BluetoothConnectionState.error;
  }

  bool _isBleLinkDownError(Object error) {
    if (error is TimeoutException) {
      return true;
    }
    final message = error.toString().toLowerCase();
    return message.contains('not connected') ||
        message.contains('device is disconnected') ||
        message.contains('fbp-code: 6');
  }
}
