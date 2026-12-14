import 'dart:convert';

import 'package:brilliant_ble/brilliant_bluetooth_exception.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:logging/logging.dart';

/// Safe Lua script upload that is cross-platform (iOS + Android).
///
/// [BrilliantDevice.uploadScript] in frame_ble sizes chunks from the negotiated
/// MTU (`mtu - 3 - 22`). On Android, FBP hard-caps with-response GATT writes
/// at 512 bytes regardless of the negotiated MTU (e.g. 517), which means a
/// computed chunk of 513 chars gets rejected with a PlatformException.
///
/// This helper uses the *lower* of the device's negotiated `maxStringLength`
/// and [androidMaxCommandBytes], so it is safe on:
/// - Android (MTU 517 → FBP 512-byte cap)
/// - iOS low-MTU firmware (maxStringLength may be as low as 160)
class BrilliantScriptUpload {
  BrilliantScriptUpload._();

  static final _log = Logger('BrilliantScriptUpload');

  /// Android GATT with-response payload hard limit (independent of MTU).
  static const int androidMaxCommandBytes = 512;

  /// Length of `f:write('');print(2)` excluding the chunk content.
  static const int writeCommandOverhead = 22;

  /// Compute the safe max chunk character count for [device].
  ///
  /// Uses the lower of [androidMaxCommandBytes] and the device's negotiated
  /// [BrilliantDevice.maxStringLength] so the resulting command stays within
  /// the GATT write limit on every platform.
  static int _effectiveChunkChars(BrilliantDevice device) {
    final negotiated = device.maxStringLength;
    final effectiveMax = negotiated != null
        ? negotiated.clamp(0, androidMaxCommandBytes)
        : androidMaxCommandBytes;
    return (effectiveMax - writeCommandOverhead - 1).clamp(
      1,
      androidMaxCommandBytes,
    );
  }

  /// Clears device files and waits for Lua ack `2`.
  static Future<void> clearDeviceFiles(BrilliantDevice device) async {
    final resp = await device.sendString(
      'frame.file.remove_all();print(2)',
      awaitResponse: true,
      log: false,
    );
    if (resp != '2') {
      throw BrilliantBluetoothException('remove_all failed: $resp');
    }
  }

  /// Uploads [fileName] / [fileContents] with cross-platform-safe chunk sizes.
  ///
  /// Chunk size is derived from [_effectiveChunkChars], which respects both the
  /// device-negotiated MTU and the Android GATT write cap.
  static Future<void> upload(
    BrilliantDevice device,
    String fileName,
    String fileContents,
  ) async {
    final maxChunk = _effectiveChunkChars(device);
    _log.info(
      'Uploading script: $fileName '
      '(maxChunk=$maxChunk, deviceMax=${device.maxStringLength})',
    );

    final file = _escapeForLua(fileContents);

    var resp = await device.sendString(
      'f=frame.file.open("$fileName", "w");print(2)',
      awaitResponse: true,
      log: false,
    );
    if (resp != '2') {
      throw BrilliantBluetoothException('Error opening file: $resp');
    }

    var index = 0;
    while (index < file.length) {
      var chunkSize = maxChunk;
      if (index + chunkSize > file.length) {
        chunkSize = file.length - index;
      }

      // Do not split on a trailing backslash (escape character boundary).
      while (chunkSize > 0 && file[index + chunkSize - 1] == '\\') {
        chunkSize -= 1;
      }

      if (chunkSize <= 0) {
        throw BrilliantBluetoothException(
          'Cannot chunk file at index $index (escape boundary)',
        );
      }

      final byteLimit = _commandByteLimit(device);
      String command;
      while (true) {
        if (chunkSize <= 0) {
          throw BrilliantBluetoothException(
            'Cannot chunk file at index $index (escape boundary)',
          );
        }

        final chunk = file.substring(index, index + chunkSize);
        command = "f:write('$chunk');print(2)";
        if (_commandFits(command, byteLimit)) {
          break;
        }

        chunkSize -= 1;
        while (chunkSize > 0 && file[index + chunkSize - 1] == '\\') {
          chunkSize -= 1;
        }
      }

      resp = await device.sendString(command, awaitResponse: true, log: false);
      if (resp != '2') {
        throw BrilliantBluetoothException('Error writing file: $resp');
      }

      index += chunkSize;
    }

    resp = await device.sendString(
      'f:close();print(2)',
      awaitResponse: true,
      log: false,
    );
    if (resp != '2') {
      throw BrilliantBluetoothException('Error closing file: $resp');
    }

    _log.fine('Upload complete: $fileName');
  }

  static String _escapeForLua(String contents) {
    return contents
        .replaceAll('\\', '\\\\')
        .replaceAll('\r\n', '\\n')
        .replaceAll('\n', '\\n')
        .replaceAll("'", "\\'")
        .replaceAll('"', '\\"');
  }

  /// GATT write byte limit for [device] (negotiated MTU cap, Android 512 max).
  static int _commandByteLimit(BrilliantDevice device) {
    final negotiated = device.maxStringLength;
    if (negotiated != null) {
      return negotiated.clamp(1, androidMaxCommandBytes);
    }
    return androidMaxCommandBytes;
  }

  /// Returns true when [command] fits within [limit] bytes (char length and UTF-8).
  static bool _commandFits(String command, int limit) {
    if (command.length > limit) {
      return false;
    }
    return utf8.encode(command).length <= limit;
  }
}
