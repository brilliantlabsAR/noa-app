import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart' show TxCode;
import 'package:brilliant_msg/tx/image_sprite_block.dart';
import 'package:brilliant_msg/tx/sprite.dart';
import 'package:image/image.dart' as img;
import 'package:logging/logging.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/controllers/device_controller.dart'
    show DeviceProtocolFlags, deviceControllerProvider;
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/tx_rich_text.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_running_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/controllers/display/display_background_gate.dart';
import 'package:noa/controllers/display/display_command_queue.dart';
import 'package:noa/controllers/display/display_content_hold.dart';
import 'package:noa/controllers/display/display_diagnostics.dart';
import 'package:noa/controllers/display/display_image_pipeline.dart';
import 'package:noa/controllers/display/display_layout_delays.dart';
import 'package:noa/controllers/display/display_transactions.dart';
import 'package:noa/controllers/display/halo_display_kind.dart';
import 'package:noa/controllers/display/halo_hud_coalesce.dart';
import 'package:noa/controllers/display/halo_idle_chrome.dart';
import 'package:noa/controllers/display/tx_hud_chrome.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'display/display_capturing_mixin.dart';
part 'display/display_glass_free_mixin.dart';
part 'display/display_image_mixin.dart';
part 'display/display_recovery_mixin.dart';
part 'display/display_state_mixin.dart';
part 'display/display_states_mixin.dart';
part 'display/display_text_mixin.dart';
part 'display_controller.g.dart';

final _log = Logger('DisplayController');

/// Most pixels a picture for the glass may declare. A tiny file can claim a
/// huge size (a server or mini-app response, say), and decoding it would run
/// the app out of memory, so the size is read from the header first.
const int _maxDecodePixels = 4096 * 4096;

img.Image? _decodeBounded(Uint8List bytes) {
  final decoder = img.findDecoderForData(bytes);
  if (decoder == null) {
    return null;
  }
  final info = decoder.startDecode(bytes);
  if (info != null && info.width * info.height > _maxDecodePixels) {
    throw Exception('Image too large to show (${info.width}x${info.height})');
  }
  return decoder.decode(bytes);
}

/// Top-level function for [compute()] — decode/resize/composite only.
///
/// [TxSprite.fromImageBytes] (neural-net quantize) stays on the main isolate;
/// running it inside a worker isolate has caused EXC_BAD_ACCESS on iOS.
Uint8List _preprocessImageToPng(Uint8List imageBytes) {
  const size = 128;
  final decoded = _decodeBounded(imageBytes);
  if (decoded == null) throw Exception('Could not decode image bytes');

  final resized = (decoded.width == size && decoded.height == size)
      ? decoded
      : img.copyResize(
          decoded,
          width: size,
          height: size,
          interpolation: img.Interpolation.nearest,
        );

  // Composite on solid black so transparent pixels → black → invisible on OLED.
  final black = img.Image(width: size, height: size, numChannels: 3);
  img.fill(black, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(black, resized);

  return Uint8List.fromList(img.encodePng(black));
}

/// Side of the full-screen picture ([HaloLayout.photoLayout]) as sent. Lua
/// draws it 2x (`ImageLayout:new(true)`, 254 px view): the whole glass for
/// the bytes of the 128 px picture, so it arrives as fast.
const int _photoSize = 127;

/// Share of a tall picture's extra height cropped from the top (0 = keep
/// the top, 0.5 = centre): keeps heads inside the circle.
const double _photoTallCropTop = 0.2;

/// The full-screen picture PNG as sent to the glass, for tests.
@visibleForTesting
Uint8List haloPhotoPngForTest(Uint8List imageBytes) =>
    _preprocessPhotoToPng(imageBytes);

/// [compute()] worker for full-screen pictures: fills the round glass
/// (cover, never stretched): scaled so the shorter side is [_photoSize], the
/// longer side cropped. Tall pictures keep their upper part, where faces
/// usually are; wide ones crop evenly from both sides.
Uint8List _preprocessPhotoToPng(Uint8List imageBytes) {
  const size = _photoSize;
  final decoded = _decodeBounded(imageBytes);
  if (decoded == null) throw Exception('Could not decode image bytes');

  final scale = size / min(decoded.width, decoded.height);
  final scaledWidth = max(size, (decoded.width * scale).round());
  final scaledHeight = max(size, (decoded.height * scale).round());
  final resized = img.copyResize(
    decoded,
    width: scaledWidth,
    height: scaledHeight,
    interpolation: img.Interpolation.average,
  );

  final cropX = (scaledWidth - size) ~/ 2;
  final cropY = ((scaledHeight - size) * _photoTallCropTop).round();
  // Crop first: compositeImage mishandles a negative dstX (a wide picture
  // came out as its left half next to black).
  final cropped = img.copyCrop(
    resized,
    x: cropX,
    y: cropY,
    width: size,
    height: size,
  );
  final canvas = img.Image(width: size, height: size, numChannels: 3);
  img.fill(canvas, color: img.ColorRgb8(0, 0, 0));
  // Composite onto black so transparent pixels end up black.
  img.compositeImage(canvas, cropped);

  // Corners never show on the round glass; black keeps them out of the
  // 16-colour palette.
  const r = size / 2;
  for (var y = 0; y < size; y++) {
    final dy = y + 0.5 - r;
    for (var x = 0; x < size; x++) {
      final dx = x + 0.5 - r;
      if (dx * dx + dy * dy > r * r) {
        canvas.setPixelRgb(x, y, 0, 0, 0);
      }
    }
  }

  return Uint8List.fromList(img.encodePng(canvas));
}

enum HaloLayout {
  textLayout(1),
  speechLayout(2),
  encounterLayout(3),
  imageLayout(4),

  /// Full-screen picture without the battery ring (Noa and mini-app
  /// pictures). Code 5 is a retired opcode Lua maps to the text layout.
  photoLayout(6);

  final int value;
  const HaloLayout(this.value);
}

/// Display priority state machine.
/// Transitions: idle ↔ agentSpeaking, idle → textLocked/encounterLocked → idle (via timer).
enum _DisplayState {
  idle, // no speech, no lock → show _baseLayout
  agentSpeaking, // agent TTS active  → show speechLayout + wave
  textLocked, // sendRasterizedText in progress / showing for 3s
  encounterLocked, // sendRasterizedEncounter in progress / showing indefinitely
  imageLocked, // sendRasterizedImage in progress / showing indefinitely
}

/// Centralizes text rendering on the Frame so status and info messages
/// do not stomp each other, and allows batching.
/// Convention:
/// - Status goes on the first line (y=1)
/// - Informational messages start at y=24 to leave room for status
@Riverpod(keepAlive: true)
class DisplayController extends _$DisplayController
    with
        _DisplayStateMixin,
        _DisplayGlassFreeMixin,
        _DisplayRecoveryMixin,
        _DisplayStatesMixin,
        _DisplayCapturingMixin,
        _DisplayTextMixin,
        _DisplayImageMixin {
  StreamSubscription<String>? _deviceStringSub;

  /// True after Halo [startListeningFlag] until [stopListeningFlag] (LC3 mic TX).
  /// LiveKit updates via [setHaloMicStreaming]; not cleared by [resetForNewSession].
  bool _haloMicStreaming = false;

  @override
  HaloLayout get _imageClearLayout =>
      _imageFullScreen ? HaloLayout.photoLayout : HaloLayout.imageLayout;

  bool get isEncounterCinematicHold => _encounterCinematicHold > 0;

  /// Encounter intro (player → VS → opponent) owns the display until [release].
  void acquireEncounterCinematicHold() {
    _encounterCinematicHold++;
    _log.fine('[Display] encounter cinematic hold=$_encounterCinematicHold');
  }

  void releaseEncounterCinematicHold() {
    if (_encounterCinematicHold > 0) {
      _encounterCinematicHold--;
    }
    _log.fine('[Display] encounter cinematic hold=$_encounterCinematicHold');
  }

  /// Called from LiveKit when the device mic stream starts or stops.
  void setHaloMicStreaming(bool active) {
    if (_haloMicStreaming == active) {
      return;
    }
    _haloMicStreaming = active;
    _log.fine('[Display] haloMicStreaming=$active');
  }

  /// True while Halo Lua mic is expected to be streaming PCM/LC3 to the phone.
  bool get isHaloMicStreaming => _haloMicStreaming;

  /// True when Phone mode is off, BLE link is live, and a Halo device is bound.
  ///
  /// Includes [BluetoothConnectionState.checking] so post-connect display
  /// recovery can run before BT flips to `connected`.
  @override
  bool _canSendToHaloDisplay() {
    if (ref.read(glasslessModeNotifierProvider)) {
      return false;
    }
    final btState = ref.read(bluetoothControllerProvider);
    final linkReady =
        btState.connectionState == BluetoothConnectionState.connected ||
        btState.connectionState == BluetoothConnectionState.checking;
    if (!linkReady) {
      return false;
    }
    final device = ref.read(deviceControllerProvider).device;
    return device != null && device.type == BrilliantDeviceType.halo;
  }

  @override
  BrilliantDevice? _haloDisplayDevice() {
    if (!_canSendToHaloDisplay()) {
      return null;
    }
    return ref.read(deviceControllerProvider).device;
  }

  /// Mic or VAS is pushing BLE audio while we send ISB strips.
  @override
  bool _expectsBleMicContention() {
    if (_haloMicStreaming) {
      return true;
    }
    if (VasCapability.isSupported()) {
      return ref.read(voiceActivityServiceProvider).isActive;
    }
    return false;
  }

  @override
  bool build() {
    void onHaloPhase(String text) {
      if (text.trim().isEmpty) {
        return;
      }
      if (ref.read(glasslessModeNotifierProvider)) {
        return;
      }
      unawaited(sendPersistentText(text));
    }

    VasSessionLoadHooks.onHaloPhase = onHaloPhase;
    ref.onDispose(() {
      _deviceStringSub?.cancel();
      _revertTimer?.cancel();
      _gameInviteCardTimer?.cancel();
      if (identical(VasSessionLoadHooks.onHaloPhase, onHaloPhase)) {
        VasSessionLoadHooks.onHaloPhase = null;
      }
    });
    _attachDeviceStringListener();
    // Only when the device itself changes. Every Lua line also updates the
    // device state, so re-attaching on any change dropped this subscription
    // while that same line was being delivered and the display never saw it.
    ref.listen(deviceControllerProvider.select((s) => s.device), (_, _) {
      _attachDeviceStringListener();
    });
    // Observer only. The coordinator listens to LiveKit, device, standby and
    // charging providers, and all of those read this controller. A ref.listen
    // here would turn every one of those reads into a Riverpod circular
    // dependency (VAS → charging sleep → coordinator → display), so subscribe
    // through the container (no graph edge) and close on dispose.
    final bgSessionSub = ref.container.listen<BackgroundSessionState>(
      backgroundSessionCoordinatorProvider,
      (previous, next) {
        // Halo BLE dropped: nothing to draw on, restore idle chrome.
        if (previous?.haloLinked == true && !next.haloLinked) {
          _log.info('[Display] Halo disconnected — restoring idle display');
          resetForNewSession();
          unawaited(_restoreIdleChrome());
          return;
        }
        // Session ended: "Noa Disconnected" only if Noa was ever connected,
        // otherwise fall back to idle display (never-connected case).
        if (previous?.sessionKeepAliveActive == true &&
            !next.sessionKeepAliveActive) {
          if (next.lastDisconnectReason == DisconnectReason.rejoining) {
            // A soft LiveKit rejoin is pending: the join path owns the glass.
            _log.info(
              '[Display] Session hold released during soft rejoin — '
              'leaving display alone',
            );
            return;
          }
          // Charging sleep left the room on purpose and owns the dark glass;
          // unplug + tap rejoins. Container read: no graph edge (see above).
          if (ref.container.read(haloChargingSleepProvider).isAsleep) {
            _log.info(
              '[Display] Session hold released for charging — '
              'leaving display alone',
            );
            return;
          }
          resetForNewSession();
          if (next.wasNoaConnectedBefore) {
            _log.info(
              '[Display] Noa disconnected — showing "Noa Disconnected" '
              '(reason=${next.lastDisconnectReason.name})',
            );
            unawaited(sendRasterizedText('Noa Disconnected'));
          } else {
            _log.info(
              '[Display] Session ended — restoring idle display (never connected)',
            );
            unawaited(_restoreIdleChrome());
          }
        }
      },
    );
    ref.onDispose(bgSessionSub.close);
    ref.listen(appStateManagerProvider, (prev, next) {
      if (next.isForeground && prev?.isForeground == false) {
        unawaited(_restoreDeferredHeavyDisplayOnResume());
      }
    });
    return true;
  }

  bool _isDisplayForeground() {
    return ref.read(appStateManagerProvider).isForeground;
  }

  /// Halo LC3 Audio TX owns the BLE write pipe — display must not compete.
  @override
  bool _audioTxOwnsGatt() {
    return HaloAudioTxBridge.playbackOwnsGatt;
  }

  /// A Noa picture sent over speech is still on the glass: speech start/end
  /// only update state, the picture's owner restores the speech HUD.
  @override
  bool get _imageHeldOverSpeech =>
      _imageOverSpeech && _displayState == _DisplayState.imageLocked;

  @override
  bool _allowsHeavyRaster() {
    return DisplayBackgroundGate.allowsHeavyRaster(
      isForeground: _isDisplayForeground(),
    );
  }

  /// Speech / conversing owns the glass — drop deferred listening TSB.
  @override
  void _cancelDeferredCapturingHint({required String reason}) {
    final hadHint = _capturingHintRasterDeferred;
    final deferred = _deferredHeavyText;
    final deferredWasHint = deferred != null && _isCapturingHintText(deferred);
    if (!hadHint && !deferredWasHint) {
      return;
    }
    _capturingHintRasterDeferred = false;
    if (deferredWasHint) {
      _deferredHeavyText = null;
    }
    _log.info('[Display] cancel deferred capturing hint ($reason)');
  }

  /// Background: skip ISB only. HUD chrome is displayLight in FG and BG.
  /// Returns true when the caller must not run the heavy raster path.
  @override
  Future<bool> _deferHeavyRasterIfBackground({
    required String reason,
    String? text,
    bool isImageOrEncounter = false,
  }) async {
    if (_allowsHeavyRaster()) {
      return false;
    }
    if (isImageOrEncounter) {
      _log.info('[Display] $reason: background light — skip ISB');
      return true;
    }
    return false;
  }

  HaloLayout? _haloLayoutFor(HaloDisplayKind kind) {
    switch (kind) {
      case HaloDisplayKind.idleChrome:
      case HaloDisplayKind.statusText:
        return HaloLayout.textLayout;
      case HaloDisplayKind.speech:
        return HaloLayout.speechLayout;
      case HaloDisplayKind.image:
        return HaloLayout.imageLayout;
      case HaloDisplayKind.encounter:
        return HaloLayout.encounterLayout;
      case HaloDisplayKind.disconnected:
      case HaloDisplayKind.sleep:
        return null;
    }
  }

  /// SET_LAYOUT only when kind (or its layout) changes.
  @override
  Future<void> _ensureKind(
    HaloDisplayKind kind, {
    bool allowDuringSpeechPin = false,
    bool overSpeech = false,
  }) async {
    if (kind == HaloDisplayKind.sleep) {
      _currentKind = kind;
      return;
    }
    final layout = _haloLayoutFor(kind);
    if (layout == null) {
      _currentKind = kind;
      return;
    }
    if (_currentKind == kind && _currentLayout == layout) {
      return;
    }
    await _setLayout(
      layout,
      allowDuringSpeechPin: allowDuringSpeechPin,
      overSpeech: overSpeech,
    );
    if (_currentLayout == layout) {
      _currentKind = kind;
    }
  }

  void _attachDeviceStringListener() {
    _deviceStringSub?.cancel();
    _deviceStringSub = null;
    final device = ref.read(deviceControllerProvider).device;
    if (device == null) {
      return;
    }
    _deviceStringSub = device.stringResponse.listen(_onDeviceStringLine);
  }

  void _onDeviceStringLine(String line) {
    // Lua rebuilds an empty TextLayout on wake — bust phone cache so SET_LAYOUT
    // is never skipped against stale speech/text state.
    if (line == 'Wake layout ready' ||
        line.contains('DISPLAY_WAKE_FAIL') ||
        line.contains('Wake display partial')) {
      invalidateLayoutCache(reason: line.trim());
    }
    if (line.contains('DISPLAY_WAKE_FAIL') ||
        line.contains('Wake display partial')) {
      unawaited(forceResyncDisplay(reason: line.trim()));
      return;
    }
    if (line.contains('AVC:none')) {
      _onAvatarCardMissing();
      return;
    }
    if (line.contains('AVC:shown')) {
      _onAvatarCardShown();
      return;
    }
    if (line.contains('LOOP_ERROR:') ||
        line.contains('ISB:miss') ||
        line.contains('Warning: Received ISB_MSG') ||
        line.contains('Warning: Received SPEECH_WAVE_MSG')) {
      _scheduleHardRecover('device: ${line.trim()}');
    }
  }

  /// Drops the phone-side layout cache so the next [_setLayout] always TX.
  ///
  /// Required after standby wake / Lua clear: glass may already be TextLayout
  /// while Flutter still thinks speechLayout (or vice versa).
  void invalidateLayoutCache({String? reason}) {
    _currentLayout = null;
    _currentKind = null;
    if (reason != null) {
      _log.info('[Display] layout cache invalidated ($reason)');
    }
  }

  /// Full glass resync: clear sprites → textLayout → optional hint.
  ///
  /// Use after standby wake failures, reconnect races, or when content sends
  /// are ignored because Flutter/Lua layout state diverged.
  Future<void> forceResyncDisplay({
    required String reason,
    String? hintText,
  }) async {
    return _enqueueDisplay(DisplayTransactionLabels.forceResyncDisplay, () async {
      if (_audioTxOwnsGatt()) {
        _log.info(
          '[Display] forceResyncDisplay skipped ($reason) — Audio TX owns GATT',
        );
        return;
      }
      _log.info('[Display] forceResyncDisplay: $reason');
      resetForNewSession();
      final device = _haloDisplayDevice();
      if (device == null) {
        return;
      }
      final bus = ref.read(haloDeviceBusProvider.notifier);
      try {
        await bus.send(
          device,
          DeviceProtocolFlags.clearImageSpriteFlag,
          TxCode(value: 0).pack(),
        );
        await Future<void>.delayed(
          DisplayLayoutDelays.afterSetLayoutBeforeClear,
        );
        await bus.send(
          device,
          DeviceProtocolFlags.clearTextSpriteFlag,
          TxCode(value: 0).pack(),
        );
        await Future<void>.delayed(
          DisplayLayoutDelays.afterSetLayoutBeforeClear,
        );
      } catch (e) {
        _log.warning('[Display] forceResyncDisplay clear: $e');
      }

      await _ensureKind(HaloDisplayKind.idleChrome);
      final override = hintText?.trim();
      if (override != null && override.isNotEmpty) {
        await _sendHudChromeImpl(HaloIdleChrome.status(override));
      } else {
        _prefersCapturingHint = _idleCapturingDot;
        await _sendHudChromeImpl(
          HaloIdleChrome.capturing(
            showListeningHint: _idleShowListeningHint,
            capturingDot: _idleCapturingDot,
          ),
        );
      }
    }, priority: DisplayTransactionPriority.urgent);
  }

  /// Read-only snapshot for stress tests and diagnostics.
  DisplayDiagnostics dumpDisplayDiagnostics() {
    final btState = ref.read(bluetoothControllerProvider);
    return DisplayDiagnostics(
      displayState: _displayState.name,
      currentLayout: _currentLayout?.name,
      baseLayout: _baseLayout.name,
      textRevertGeneration: _textRevertGeneration,
      encounterCinematicHold: _encounterCinematicHold,
      haloMicStreaming: _haloMicStreaming,
      canSendToHaloDisplay: _canSendToHaloDisplay(),
      bluetoothConnectionState: btState.connectionState.name,
      queueDepth: _commandQueue.depth,
      hardRecoverScheduled: _hardRecoverScheduled,
      contentBreathHoldMs: _contentHold.remainingMs,
      contentLatched: _isShowingImageOrEncounterContent(),
    );
  }

  bool _isShowingImageOrEncounterContent() {
    return _displayState == _DisplayState.imageLocked ||
        _displayState == _DisplayState.encounterLocked;
  }

  /// Schedules anti-flash delay only. Image/encounter persists in
  /// `_displayState` until an explicit displacing or urgent command.
  @override
  void _markImageOrEncounterVisible() {
    _contentHold.scheduleMinimumDisplaceDelay(
      DisplayLayoutDelays.contentBreathHold,
    );
  }

  @override
  Future<void> _applyTransactionPriority(
    DisplayTransactionPriority priority,
  ) async {
    switch (priority) {
      case DisplayTransactionPriority.urgent:
        _contentHold.release();
      case DisplayTransactionPriority.displacing:
        if (!_isShowingImageOrEncounterContent()) {
          break;
        }
        await _contentHold.awaitBeforeDisplace(
          contentLatched: _isShowingImageOrEncounterContent(),
        );
      case DisplayTransactionPriority.content:
        break;
    }
  }

  @override
  Future<T> _enqueueDisplay<T>(
    String label,
    Future<T> Function() operation, {
    DisplayTransactionPriority priority = DisplayTransactionPriority.content,
  }) {
    return _commandQueue.enqueue(label, () async {
      await _applyTransactionPriority(priority);
      return operation();
    });
  }

  /// Waits for all pending display transactions to finish.
  ///
  /// Used by stress-test harness before judging results or restoring UI.
  Future<bool> waitForQueueIdle({
    Duration timeout = const Duration(minutes: 2),
  }) {
    return _commandQueue.waitUntilIdle(timeout: timeout);
  }

  /// True when Halo is in capturing/cloud idle pulse (empty HUD + capturing
  /// flag) with no image, encounter, speech-wave, or other overlay content.
  @override
  bool isShowingCapturingIdleHint() {
    if (!_prefersCapturingHint) {
      return false;
    }
    if (_conversingRainbowHold) {
      return false;
    }
    if (_encounterCinematicHold > 0) {
      return false;
    }
    if (_commandQueue.hasPendingWork) {
      return false;
    }
    switch (_displayState) {
      case _DisplayState.idle:
      case _DisplayState.textLocked:
        return true;
      case _DisplayState.agentSpeaking:
      case _DisplayState.imageLocked:
      case _DisplayState.encounterLocked:
        return false;
    }
  }

  /// Resets the VAS silence clock when capturing mode shows non-idle display.
  @override
  void _notifyCapturingDisplayActivity() {
    if (!_canSendToHaloDisplay()) {
      return;
    }
    ref
        .read(standbyCoordinatorProvider.notifier)
        .recordCapturingDisplayActivity();
  }

  /// Updates layout + speech wave for the current [_displayState].
  @override
  Future<void> _applyVisualState() async {
    switch (_displayState) {
      case _DisplayState.textLocked:
      case _DisplayState.encounterLocked:
      case _DisplayState.imageLocked:
        return;

      case _DisplayState.agentSpeaking:
        await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
        await _sendSpeechWave(mode: 1);
        await _sendHudChromeImpl(
          const HudChromeRequest(
            text: '',
            capturingDot: false,
            kind: HaloDisplayKind.speech,
            persist: true,
          ),
        );

      case _DisplayState.idle:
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
          return;
        }
        await _restoreIdleChrome();
    }
  }

  @override
  Future<void> _sendSpeechWave({bool? on, int? mode}) async {
    final int value = mode ?? (on == true ? 1 : 0);
    final device = _haloDisplayDevice();
    if (device == null) {
      return;
    }
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.speechWaveFlag,
            TxCode(value: value).pack(),
            trafficClass: BleTrafficClass.control,
          );
    } catch (e) {
      _log.warning('Error sending speech wave mode $value: $e');
    }
  }

  /// Resets the display state machine for a fresh session.
  ///
  /// Called on session teardown (_tearDownCaptureSession) and at
  /// initialize() start.
  /// Prevents stale _displayState (imageLocked / agentSpeaking) and a stale
  /// _currentLayout cache from leaking into the next session and silently
  /// blocking all setLayout / sendRasterized* calls.
  @override
  void resetForNewSession() {
    _revertTimer?.cancel();
    _displayState = _DisplayState.idle;
    _currentLayout = null;
    // Keep speechLayout as the base when resetting mid-voice-session (e.g.
    // silence timeout followed immediately by another WW fire). textLayout
    // is the correct default only when starting completely fresh.
    // Preserving speechLayout avoids the 'Set layout to textLayout' glass
    // flicker visible between timeout → return-to-listening → WW-refire.
    final wasInSpeechSession = _speechLayoutPinned || _conversingRainbowHold;
    _baseLayout = wasInSpeechSession
        ? HaloLayout.speechLayout
        : HaloLayout.textLayout;
    _speechLayoutPinned = false;
    _conversingRainbowHold = false;
    _imageOverSpeech = false;
    _ttsDisplayPowerSaveActive = false;
    _deferredHud = null;
    _deferredHudAt = null;
    _layoutReplayDue = false;
    _dropPendingImageReplay('session reset');
    _cancelTxReleaseReplay();
    _currentKind = null;
    _hudCoalesce.clear();
    _conversingCardGen++;
    _conversingCardTimer?.cancel();
    _conversingCardAckTimer?.cancel();
    _conversingCardAckTimer = null;
    _conversingCardTimer = null;
    _gameInviteCardTimer?.cancel();
    _gameInviteCardTimer = null;
    _log.info('[Display] resetForNewSession: state cleared');
  }

  /// An overlay (mini app, encounter) owns the glass: speech and the
  /// conversing look stop holding it. State only — the overlay draws, and
  /// [stopSpeechWave] is skipped while an overlay is up, so without this the
  /// pin outlives the reply and must-show work waits out its timeout.
  void releaseSpeechHoldsForOverlay() {
    if (!_speechLayoutPinned &&
        !_conversingRainbowHold &&
        _displayState != _DisplayState.agentSpeaking) {
      return;
    }
    _speechLayoutPinned = false;
    _conversingRainbowHold = false;
    if (_displayState == _DisplayState.agentSpeaking) {
      _displayState = _DisplayState.idle;
    }
    _log.info('[Display] speech holds released for overlay');
  }
}
