import 'dart:async';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/tx/image_sprite_block.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/services/halo_device_bus.dart';

final _log = Logger('DisplayImagePipeline');

/// The bus skipped part of an image (display yields to Halo Audio TX). Not a
/// device fault: no recovery, the caller replays once TX releases.
class DisplayImageSkippedException implements Exception {
  const DisplayImageSkippedException();

  @override
  String toString() => 'DisplayImageSkippedException: bus yielded to Audio TX';
}

/// ISB header + strip transmission with ISB:ok / ISB:miss gate.
abstract final class DisplayImagePipeline {
  static const isbOkGraceFloor = Duration(seconds: 5);
  static const isbOkGracePerStrip = Duration(milliseconds: 1000);
  static const isbOkGraceCeiling = Duration(seconds: 20);
  static const isbOkGraceFloorMic = Duration(seconds: 8);
  static const isbOkGracePerStripMic = Duration(milliseconds: 1250);
  static const isbOkGraceCeilingMic = Duration(seconds: 25);

  /// Busy retries per strip sent beside Audio TX: Android refuses a write
  /// (201) while the LC3 pacer has one in flight, and 3 retries ran out on
  /// one strip of eight in field logs. Backoff is linear (40 ms × attempt).
  static const int busyRetriesBesideAudio = 8;

  static Duration isbOkGracePeriod(
    int stripCount, {
    required bool micContention,
  }) {
    final perStrip = micContention ? isbOkGracePerStripMic : isbOkGracePerStrip;
    final floor = micContention ? isbOkGraceFloorMic : isbOkGraceFloor;
    final ceiling = micContention ? isbOkGraceCeilingMic : isbOkGraceCeiling;
    final proportional = perStrip * stripCount;
    if (proportional < floor) {
      return floor;
    }
    if (proportional > ceiling) {
      return ceiling;
    }
    return proportional;
  }

  /// Returns true when Lua prints ISB:ok, false on miss/timeout/wrong layout,
  /// and null when the bus skipped the header or a strip (Audio TX) — the
  /// remaining strips are not sent and nothing should be recovered.
  ///
  /// [flag] is the wire flag for every packet (default: the live image ISB);
  /// [okToken] is the Lua line that confirms the last strip rendered.
  /// [trafficClass] [BleTrafficClass.control] sends the strips while Halo
  /// Audio TX plays (the 15 ms link carries both) with
  /// [busyRetriesBesideAudio]; null yields to it.
  static Future<bool?> transmitOnce({
    required BrilliantDevice device,
    required HaloDeviceBus bus,
    required TxImageSpriteBlock isb,
    required bool micContention,
    int flag = DeviceProtocolFlags.imageSpriteFlag,
    String okToken = 'ISB:ok',
    BleTrafficClass? trafficClass,
  }) async {
    final stripCount = isb.spriteLines.length;
    final busyRetries = trafficClass == BleTrafficClass.control
        ? busyRetriesBesideAudio
        : null;

    _log.info(
      '[Display] ISB transmit: flag=0x${flag.toRadixString(16)} '
      'strips=$stripCount micContention=$micContention '
      'class=${trafficClass?.name ?? 'default'}',
    );

    final completer = Completer<bool>();
    final sub = device.stringResponse
        .where(
          (line) =>
              line.contains(okToken) ||
              line.contains('ISB:miss') ||
              line.contains('Warning: Received ISB_MSG'),
        )
        .take(1)
        .listen(
          (line) {
            if (line.contains('ISB:miss')) {
              _log.warning('[Display] layer=lua ISB:miss — $line');
              if (!completer.isCompleted) {
                completer.complete(false);
              }
            } else if (line.contains('Warning: Received ISB_MSG')) {
              _log.warning('[Display] layer=layout ISB ignored — $line');
              if (!completer.isCompleted) {
                completer.complete(false);
              }
            } else {
              _log.info('[Display] layer=lua $okToken (${line.trim()})');
              if (!completer.isCompleted) {
                completer.complete(true);
              }
            }
          },
          onError: (Object e) {
            if (!completer.isCompleted) {
              completer.complete(false);
            }
          },
          cancelOnError: true,
        );

    try {
      if (!await bus.send(
        device,
        flag,
        isb.pack(),
        trafficClass: trafficClass,
        busyRetries: busyRetries,
      )) {
        _log.info('[Display] ISB header skipped by bus — deferring image');
        return null;
      }

      for (final (i, spr) in isb.spriteLines.indexed) {
        final stripNum = i + 1;
        final packed = spr.pack();
        final stripSw = Stopwatch()..start();
        if (!await bus.send(
          device,
          flag,
          packed,
          trafficClass: trafficClass,
          busyRetries: busyRetries,
        )) {
          _log.info(
            '[Display] ISB strip $stripNum/$stripCount skipped by bus — '
            'deferring image',
          );
          return null;
        }
        _log.info(
          '[Display] layer=ble strip $stripNum/$stripCount '
          '${packed.length}B ack=${stripSw.elapsedMilliseconds}ms',
        );
      }

      final gracePeriod = isbOkGracePeriod(
        stripCount,
        micContention: micContention,
      );
      try {
        return await completer.future.timeout(gracePeriod);
      } on TimeoutException {
        _log.warning(
          '[Display] layer=lua ISB:ok timeout after ${gracePeriod.inMilliseconds}ms',
        );
        return false;
      }
    } finally {
      await sub.cancel();
    }
  }
}
