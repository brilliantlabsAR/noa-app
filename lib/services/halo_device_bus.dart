import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart' show TxCode;
import 'package:brilliant_msg/tx/capture_settings.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart'
    show DeviceProtocolFlags;
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/services/ble_gatt_busy_retry.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'halo_device_bus.g.dart';

final _log = Logger('HaloDeviceBus');

/// BLE write priority relative to native Halo LC3 Audio TX.
///
/// Order (high → low): [control] ≫ [displayLight] ≫ [displayHeavy] ≫ [photo].
enum BleTrafficClass {
  /// Mic start/stop, playback, volume, standby.
  control,

  /// Layout, speech wave, small text/control display.
  displayLight,

  /// Image sprite blocks / large text strips.
  displayHeavy,

  /// Camera capture trigger.
  photo,
}

/// Serializes async BLE operations so [BrilliantDevice.dataResponse] ACKs cannot
/// be consumed by concurrent [sendMessage] callers.
@visibleForTesting
class BleSendQueue {
  Future<void> _chain = Future.value();

  Future<T> enqueue<T>(Future<T> Function() operation) {
    final result = _chain.then((_) => operation());
    _chain = result.then((_) => null).catchError((Object _) {});
    return result;
  }
}

/// Single source of truth for all BLE writes to the Halo/Frame device.
///
/// **Rules:**
/// - Only this file may call `device.sendMessage()`.
/// - Every method is device-null-safe: returns immediately if [device] is null.
/// - BLE exceptions are logged and **rethrown** — callers handle retry / recovery.
/// - All writes are serialized on [BleSendQueue] so concurrent callers cannot
///   race on [BrilliantDevice.dataResponse] ACK matching.
/// - Display/photo writes are dropped while Audio TX is live so LC3
///   never shares GATT with HUD, layout, or sprites. Callers may pass
///   [BleTrafficClass.control] for tiny session chrome (SpeechLayout /
///   0x70) so conversing can wake OLED during the listening cue.
///
/// **Domain ownership:**
/// - `DisplayController` owns WHAT to render (layout state, sprite building, sequencing).
/// - `HaloDeviceBus` owns HOW to write to the device (the BLE primitive).
@Riverpod(keepAlive: true)
class HaloDeviceBus extends _$HaloDeviceBus {
  final BleSendQueue _queue = BleSendQueue();

  /// Writes that draw over the whole Halo screen. Held while a live text
  /// step owns it (its own script / cursor / captions flags still go out;
  /// mic, speaker, standby and photo traffic is untouched).
  static const Set<int> _drawsOverLiveText = {
    DeviceProtocolFlags.setLayoutFlag,
    DeviceProtocolFlags.lightStatusFlag,
    DeviceProtocolFlags.speechWaveFlag,
    DeviceProtocolFlags.messageResponseFlag,
    DeviceProtocolFlags.textSpriteFlag,
    DeviceProtocolFlags.clearTextSpriteFlag,
    DeviceProtocolFlags.imageSpriteFlag,
    DeviceProtocolFlags.clearImageSpriteFlag,
    DeviceProtocolFlags.showAvatarFlag,
    DeviceProtocolFlags.xpBurstFlag,
  };

  /// Heavy/photo wait while speech TX is shallow (longer under pressure).
  static const Duration heavyDeferMax = Duration(milliseconds: 1200);
  static const Duration heavyDeferStep = Duration(milliseconds: 20);

  /// Layout / speech-wave writes during TTS — shorter than heavy, still
  /// yields when the native queue is under underrun pressure.
  static const Duration lightDeferMax = Duration(milliseconds: 400);

  /// Conversing-cue window: speechLayout + listening ping share GATT with
  /// mic/uplink — yield light display a bit longer so writes do not starve.
  static const Duration conversingCueLightDeferMax = Duration(
    milliseconds: 700,
  );

  DateTime? _conversingCueYieldUntil;

  /// Message code the app's `main.lua` handles inside its receive callback:
  /// payload `[flag]` discards the half-built message for `flag` on the glasses.
  /// Older Lua just prints "No parser for flag" and ignores it.
  static const int accumResetFlag = 0x7E;

  /// After a write times out, the SDK keeps sending its remaining chunks. Let
  /// that orphan finish (bounded) before the next queued write, so chunks of
  /// two messages never interleave into one Lua accumulator.
  static const Duration timedOutWriteDrain = Duration(seconds: 3);

  /// On-demand (agent / RPC) capture waits at most this long for a gap in real
  /// speech frames, then sends anyway as a tiny control write — never skipped.
  static const Duration forcedCaptureSpeechGapMax = Duration(
    milliseconds: 2500,
  );
  static const Duration forcedCaptureSpeechGapStep = Duration(milliseconds: 20);

  // ─── QoS counters ───────────────────────────────────────────────────────────

  int _busSkippedTotal = 0;
  final Map<BleTrafficClass, int> _busSkippedByClass = {};

  /// Total packets dropped since last [resetBusSkipCounters] (or app start).
  int get busSkippedTotal => _busSkippedTotal;

  /// Packets dropped per traffic class since last [resetBusSkipCounters].
  Map<BleTrafficClass, int> get busSkippedByClass =>
      Map.unmodifiable(_busSkippedByClass);

  /// Resets all bus-skip counters (call from Dev Tools or tests).
  void resetBusSkipCounters() {
    _busSkippedTotal = 0;
    _busSkippedByClass.clear();
  }

  @override
  void build() {}

  /// Widen light-display defer while the conversing cue / speechLayout TX
  /// shares GATT with Halo mic start.
  void beginConversingCueYield() {
    _conversingCueYieldUntil = DateTime.now().add(conversingCueLightDeferMax);
  }

  bool get _isConversingCueYieldActive {
    final until = _conversingCueYieldUntil;
    if (until == null) {
      return false;
    }
    if (DateTime.now().isAfter(until)) {
      _conversingCueYieldUntil = null;
      return false;
    }
    return true;
  }

  // ─── Raw transport ──────────────────────────────────────────────────────────

  /// Sends [payload] with [flag] to [device].
  ///
  /// Returns true when the write went out, false when it was skipped: no
  /// device, or display/photo traffic yielding to Halo Audio TX. While a
  /// live text step holds Halo ([haloTextHoldProvider]), [_drawsOverLiveText]
  /// flags are dropped and reported as sent. Callers that
  /// must not lose a frame re-send on false. Rethrows on BLE failure.
  /// Optional [trafficClass] defaults from [trafficClassForFlag].
  /// [busyRetries] overrides [BleGattBusyRetry.maxRetries] for writes that
  /// share the link with Audio TX for many packets in a row.
  Future<bool> send(
    BrilliantDevice? device,
    int flag,
    Uint8List payload, {
    BleTrafficClass? trafficClass,
    int? busyRetries,
  }) async {
    if (device == null) {
      return false;
    }
    final cls = trafficClass ?? trafficClassForFlag(flag);
    return _queue.enqueue(() async {
      // A live text step (Teleprompter, Live Captions) owns the glass: a
      // layout switch, speech wave, status text, image or XP coin from the
      // rest of the app would replace its screen. Dropped, reported as
      // shown; the step's end resets the layout cache and restores Halo.
      if (_drawsOverLiveText.contains(flag) && ref.read(haloTextHoldProvider)) {
        _log.info(
          '[BUS] held 0x${flag.toRadixString(16).padLeft(2, '0')} — '
          'live text step owns Halo',
        );
        return true;
      }
      // Soft-yield while native Halo Audio TX is pacing — display/photo/control
      // share the same Android GATT stack; yielding cuts busy-requeue stretch.
      // Heavy/photo also wait for a healthy TX window (see [_awaitGattTurnOrSkip]).
      final proceed = await _awaitGattTurnOrSkip(cls);
      if (!proceed) {
        _busSkippedTotal++;
        _busSkippedByClass[cls] = (_busSkippedByClass[cls] ?? 0) + 1;
        _log.info(
          '[BUS] skip 0x${flag.toRadixString(16).padLeft(2, '0')} '
          '(${payload.length}B) class=$cls — TTS owns GATT '
          '(total=$_busSkippedTotal)',
        );
        return false;
      }
      _log.fine(
        '[BUS] 0x${flag.toRadixString(16).padLeft(2, '0')} '
        '(${payload.length}B) class=$cls',
      );
      try {
        // Bound every GATT write — unbounded control awaits (gain/budget/
        // startPlayback/volume) can stall Halo speaker arm forever and leave
        // hybrid WebRTC→Halo silent after attach times out.
        //
        // Android rejects a write with 201 (BUSY) when the native LC3 pacer
        // has one in flight. Retry briefly instead of losing the speech
        // wave / gain / budget for this reply.
        final multiChunk = spansSeveralChunks(device, payload);
        final maxRetries = busyRetries ?? BleGattBusyRetry.maxRetries;
        var attempt = 0;
        await BleGattBusyRetry.run(
          () async {
            attempt++;
            // A retry re-sends the whole message from its first chunk. If an
            // earlier attempt landed some chunks, Lua would count the new
            // first chunk as a continuation and never complete that flag
            // again — clear the half-built message first.
            if (attempt > 1 && multiChunk) {
              await _resetDeviceAccumulator(device, flag);
            }
            await _writeBounded(device, flag, payload, multiChunk: multiChunk);
          },
          maxRetries: maxRetries,
          onRetry: (attempt, error) => _log.fine(
            '[BUS] 0x${flag.toRadixString(16).padLeft(2, '0')} GATT busy — '
            'retry $attempt/${maxRetries + 1}',
          ),
        );
        return true;
      } catch (e, stack) {
        _log.warning(
          '[BUS] send(0x${flag.toRadixString(16).padLeft(2, '0')}): $e',
          e,
          stack,
        );
        rethrow;
      }
    });
  }

  /// True when [payload] needs more than one BLE chunk (SDK framing: first
  /// chunk carries flag + u16 length, so it holds `maxDataLength - 3` bytes).
  /// Unknown MTU counts as multi-chunk — the extra care is harmless.
  @visibleForTesting
  static bool spansSeveralChunks(BrilliantDevice device, Uint8List payload) {
    final maxData = device.maxDataLength;
    if (maxData == null) {
      return true;
    }
    return payload.length > maxData - 3;
  }

  /// One bounded `sendMessage`. On timeout the SDK write keeps running, so a
  /// multi-chunk write is drained (bounded) and its half-built message cleared
  /// on the glasses before the queue moves on; the timeout still rethrows.
  Future<void> _writeBounded(
    BrilliantDevice device,
    int flag,
    Uint8List payload, {
    required bool multiChunk,
  }) async {
    final write = device.sendMessage(flag, payload);
    try {
      await write.timeout(StandbyConfig.displayBleWriteTimeout);
    } on TimeoutException {
      if (multiChunk) {
        try {
          await write.timeout(timedOutWriteDrain);
        } catch (_) {
          // Orphan still stuck or failed — the reset below covers both.
        }
        await _resetDeviceAccumulator(device, flag);
      }
      rethrow;
    }
  }

  /// Queued, best-effort clear of a half-built [flag] message on the glasses
  /// (image recovery). A control write: tiny and never skipped.
  Future<void> resetDeviceAccumulator(BrilliantDevice? device, int flag) async {
    if (device == null) {
      return;
    }
    await _queue.enqueue(() => _resetDeviceAccumulator(device, flag));
  }

  /// Tells `main.lua` to drop any partial message for [flag]. Best effort: a
  /// failure is logged, never thrown, so the caller's own retry still runs.
  Future<void> _resetDeviceAccumulator(BrilliantDevice device, int flag) async {
    try {
      await device
          .sendMessage(accumResetFlag, Uint8List.fromList([flag & 0xFF]))
          .timeout(StandbyConfig.displayBleWriteTimeout);
      _log.info(
        '[BUS] cleared partial 0x${flag.toRadixString(16).padLeft(2, '0')} '
        'on the glasses before resending',
      );
    } catch (e) {
      _log.warning(
        '[BUS] accumulator reset for '
        '0x${flag.toRadixString(16).padLeft(2, '0')} failed: $e',
      );
    }
  }

  /// Maps protocol [flag] to a traffic class (callers may override).
  static BleTrafficClass trafficClassForFlag(int flag) {
    if (flag == DeviceProtocolFlags.captureFlag) {
      return BleTrafficClass.photo;
    }
    if (flag == DeviceProtocolFlags.imageSpriteFlag ||
        flag == DeviceProtocolFlags.clearImageSpriteFlag ||
        flag == DeviceProtocolFlags.textSpriteFlag ||
        flag == DeviceProtocolFlags.avatarCacheFlag ||
        flag == DeviceProtocolFlags.teleprompterScriptFlag) {
      return BleTrafficClass.displayHeavy;
    }
    if (flag == DeviceProtocolFlags.speechWaveFlag ||
        flag == DeviceProtocolFlags.setLayoutFlag ||
        flag == DeviceProtocolFlags.clearTextSpriteFlag ||
        flag == DeviceProtocolFlags.lightStatusFlag ||
        flag == DeviceProtocolFlags.displayPowerSaveFlag ||
        flag == DeviceProtocolFlags.hudFontFlag ||
        flag == DeviceProtocolFlags.showAvatarFlag ||
        flag == DeviceProtocolFlags.xpBurstFlag ||
        flag == DeviceProtocolFlags.teleprompterCursorFlag ||
        flag == DeviceProtocolFlags.captionsScreenFlag ||
        flag == DeviceProtocolFlags.panXBaseFlag ||
        flag == DeviceProtocolFlags.panYBaseFlag) {
      return BleTrafficClass.displayLight;
    }
    if (flag == DeviceProtocolFlags.messageResponseFlag) {
      return BleTrafficClass.displayHeavy;
    }
    return BleTrafficClass.control;
  }

  /// Display and photo must never share GATT with in-flight LC3 Audio TX.
  static bool defersToAudioTx(BleTrafficClass cls) {
    return cls == BleTrafficClass.displayLight ||
        cls == BleTrafficClass.displayHeavy ||
        cls == BleTrafficClass.photo;
  }

  /// Returns false when display/photo must not steal GATT from in-flight TTS.
  Future<bool> _awaitGattTurnOrSkip(BleTrafficClass cls) async {
    if (cls == BleTrafficClass.displayLight && _isConversingCueYieldActive) {
      return false;
    }
    final defer = defersToAudioTx(cls);
    if (defer && HaloAudioTxBridge.playbackOwnsGatt) {
      return false;
    }

    await HaloAudioTxBridge.yieldForAudioTxIfNeeded();

    if (defer && HaloAudioTxBridge.playbackOwnsGatt) {
      return false;
    }
    return true;
  }

  // ─── Typed helpers ──────────────────────────────────────────────────────────

  static BleTrafficClass trafficClassForTxCode(int txCode) {
    if (txCode == DeviceProtocolFlags.getPanFlag) {
      return BleTrafficClass.displayLight;
    }
    if (txCode >= DeviceProtocolFlags.panXBaseFlag &&
        txCode <= DeviceProtocolFlags.panXBaseFlag + 20) {
      return BleTrafficClass.displayLight;
    }
    if (txCode >= DeviceProtocolFlags.panYBaseFlag &&
        txCode <= DeviceProtocolFlags.panYBaseFlag + 20) {
      return BleTrafficClass.displayLight;
    }
    return BleTrafficClass.control;
  }

  Future<void> sendCommand(BrilliantDevice? device, int txCode) => send(
    device,
    DeviceProtocolFlags.singleDataFlag,
    TxCode(value: txCode).pack(),
    trafficClass: trafficClassForTxCode(txCode),
  );

  /// Starts the Halo mic (sends [startListeningFlag]).
  Future<void> startListening(BrilliantDevice? device) =>
      sendCommand(device, DeviceProtocolFlags.startListeningFlag);

  /// Stops the Halo mic (sends [stopListeningFlag]).
  Future<void> stopListening(BrilliantDevice? device) =>
      sendCommand(device, DeviceProtocolFlags.stopListeningFlag);

  /// Triggers a photo capture on the device with the given settings.
  ///
  /// Interval captures ([force] false) stay [BleTrafficClass.photo] and are
  /// skipped while Audio TX owns GATT (deliberate, c02fb5ee). On-demand
  /// captures ([force] true — agent `request_photo` RPC) are never skipped:
  /// they wait up to [forcedCaptureSpeechGapMax] for a gap in real speech
  /// frames, then go as a tiny control write. Returns false when skipped.
  Future<bool> triggerCapture(
    BrilliantDevice? device, {
    required int resolution,
    required int qualityIndex,
    bool force = false,
  }) async {
    if (force) {
      await _waitForSpeechFrameGap();
    }
    return send(
      device,
      DeviceProtocolFlags.captureFlag,
      TxCaptureSettings(
        resolution: resolution,
        qualityIndex: qualityIndex,
        raw: false,
      ).pack(),
      trafficClass: force ? BleTrafficClass.control : BleTrafficClass.photo,
    );
  }

  Future<void> _waitForSpeechFrameGap() async {
    final deadline = DateTime.now().add(forcedCaptureSpeechGapMax);
    while (HaloAudioTxBridge.isSpeechTransmitting &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(forcedCaptureSpeechGapStep);
    }
    if (HaloAudioTxBridge.isSpeechTransmitting) {
      _log.info(
        '[BUS] on-demand capture sent during speech frames '
        '(no gap in ${forcedCaptureSpeechGapMax.inMilliseconds}ms)',
      );
    }
  }

  /// Sends [cmdFlag] + [payload] and awaits a response packet with [expectFlag].
  Future<List<int>> sendAndExpect(
    BrilliantDevice? device, {
    required int cmdFlag,
    required List<int> payload,
    required int expectFlag,
    Duration timeout = const Duration(seconds: 2),
    BleTrafficClass trafficClass = BleTrafficClass.control,
  }) async {
    if (device == null) {
      throw StateError('[BUS] sendAndExpect: device is null');
    }
    return _queue.enqueue(() async {
      final proceed = await _awaitGattTurnOrSkip(trafficClass);
      if (!proceed) {
        throw StateError('[BUS] sendAndExpect skipped — TTS owns GATT');
      }
      _log.fine(
        '[BUS] sendAndExpect 0x${cmdFlag.toRadixString(16).padLeft(2, '0')} '
        '→ expect 0x${expectFlag.toRadixString(16).padLeft(2, '0')} class=$trafficClass',
      );
      final responseFuture = device.dataResponse
          .where((data) => data.isNotEmpty && data[0] == expectFlag)
          .first
          .timeout(timeout);
      try {
        await BleGattBusyRetry.run<void>(
          () => device.sendMessage(cmdFlag, Uint8List.fromList(payload)),
        );
      } catch (e, stack) {
        _log.warning('[BUS] sendAndExpect send failed: $e', e, stack);
        rethrow;
      }
      final full = await responseFuture;
      return full.sublist(1);
    });
  }

  /// Runs one line of [lua] on the device and returns the first printed line
  /// that [isReply] accepts.
  ///
  /// Queued with every other write: a raw string write that lands next to an
  /// image or speech write fails as GATT busy. The SDK's own
  /// `sendString(awaitResponse: true)` takes the first notification as the
  /// reply, which can be a mic packet or another script's print — so the
  /// reply is matched here instead.
  Future<String> runLua(
    BrilliantDevice? device,
    String lua, {
    required bool Function(String line) isReply,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (device == null) {
      throw StateError('[BUS] runLua: device is null');
    }
    return _queue.enqueue(() async {
      final proceed = await _awaitGattTurnOrSkip(BleTrafficClass.control);
      if (!proceed) {
        throw StateError('[BUS] runLua skipped — TTS owns GATT');
      }
      _log.fine('[BUS] runLua (${lua.length}c)');
      final reply = device.stringResponse
          .map((line) => line.trim())
          .where(isReply)
          .first
          .timeout(timeout);
      try {
        await BleGattBusyRetry.run<void>(
          () => device.sendString(lua, awaitResponse: false, log: false),
        );
      } catch (e, stack) {
        // The reply never comes; keep its timeout from surfacing unhandled.
        unawaited(reply.then((_) {}, onError: (Object _) {}));
        _log.warning('[BUS] runLua send failed: $e', e, stack);
        rethrow;
      }
      return reply;
    });
  }

  /// Sends [flag] + [payload] to the Lua app and returns the first printed
  /// line that [isReply] accepts.
  ///
  /// Halo runs `main.lua` on its REPL thread, so a REPL string ([runLua])
  /// is never read while the Noa app is on the glass: a reading the phone
  /// needs from Halo goes as a data message the script answers with a
  /// `print`. The reply clock starts once the write has landed.
  ///
  /// Halo sends one `print` as one notification, split at the MTU when it
  /// is longer: with [isComplete] the chunks after the first match are
  /// joined until it accepts the line.
  Future<String> requestLine(
    BrilliantDevice? device,
    int flag,
    Uint8List payload, {
    required bool Function(String line) isReply,
    bool Function(String line)? isComplete,
    Duration timeout = const Duration(seconds: 3),
    BleTrafficClass trafficClass = BleTrafficClass.control,
  }) async {
    if (device == null) {
      throw StateError('[BUS] requestLine: device is null');
    }
    return _queue.enqueue(() async {
      final proceed = await _awaitGattTurnOrSkip(trafficClass);
      if (!proceed) {
        throw StateError('[BUS] requestLine skipped — TTS owns GATT');
      }
      _log.fine(
        '[BUS] requestLine 0x${flag.toRadixString(16).padLeft(2, '0')} '
        '(${payload.length}B)',
      );
      final completer = Completer<String>();
      var reply = '';
      final sub = device.stringResponse.listen((chunk) {
        if (completer.isCompleted) {
          return;
        }
        // The firmware sends one print's chunks back to back; a chunk that
        // is itself a reply start is a newer answer, not a continuation.
        if (reply.isEmpty || isReply(chunk.trim())) {
          if (!isReply(chunk.trim())) {
            return;
          }
          reply = chunk;
        } else {
          reply += chunk;
        }
        final line = reply.trim();
        if (isComplete == null || isComplete(line)) {
          completer.complete(line);
        }
      });
      try {
        await BleGattBusyRetry.run<void>(
          () => device.sendMessage(flag, payload),
        );
        return await completer.future.timeout(timeout);
      } finally {
        await sub.cancel();
      }
    });
  }
}
