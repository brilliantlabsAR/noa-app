import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/services/bluetooth_restoration_service.dart';

class IosBtManager {
  Future<bool> ensurePermissions() async {
    return true;
  }

  Stream<BrilliantScannedDevice> startScan() {
    return BrilliantBluetooth.scan();
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
  }

  Future<void> savePeripheralIdentifier(
    String uuid, {
    required String name,
  }) async {
    await BluetoothRestorationService.instance.savePeripheralIdentifier(
      uuid,
      name: name,
    );
  }

  Future<String?> getSavedPeripheralIdentifier() async =>
      (await BluetoothRestorationService.instance
              .getSavedPeripheralIdentifier())
          ?.uuid;

  Future<void> initializeRestoration({
    required Future<void> Function(String uuid) onRestore,
  }) async {
    const frameChannel = MethodChannel(
      BluetoothConstants.frameBluetoothChannel,
    );
    frameChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onPeripheralRestored':
          final args = call.arguments;
          if (args is Map) {
            final uuid = args['uuid'] as String?;
            if (uuid != null && uuid.isNotEmpty) {
              await onRestore(uuid);
            }
          } else if (args is String && args.isNotEmpty) {
            await onRestore(args);
          }
          break;
        default:
          break;
      }
    });
  }

  Future<BrilliantDevice> connect(BrilliantScannedDevice scanned) async {
    return BrilliantBluetooth.connect(scanned);
  }

  Future<void> disconnect(BrilliantDevice device) async {
    await device.disconnect();
  }

  /// iOS-specific reconnect backoff schedule
  ///
  /// Returns generator yielding delays: 2s, 10s, 20s, 30s
  /// iOS can retry faster than Android because CoreBluetooth handles
  /// state cleanup automatically.
  ///
  /// See BluetoothConstants.iosReconnectDelays for source values.
  Iterable<Duration> reconnectBackoff() sync* {
    yield const Duration(seconds: 2);
    yield const Duration(seconds: 10);
    yield const Duration(seconds: 20);
    yield const Duration(seconds: 30);
  }
}
