import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/bluetooth/services/bluetooth_reconnector.dart';

void main() {
  group('BluetoothReconnector shouldContinue', () {
    test('skips reconnect when shouldContinue is false', () async {
      var continueCalls = 0;
      final reconnector = BluetoothReconnector(
        onCheckSystemDevice: (_) async => false,
        onScanForDevice: (_) async => null,
        onConnect: (_) async => false,
        onReconnectStateChanged: (_, _) {},
        onReconnectComplete: (_, _) {},
      );

      final started = await reconnector.attemptReconnect(
        pairedDeviceId: 'aa:bb',
        autoReconnectEnabled: true,
        userInitiatedDisconnect: false,
        shouldContinue: () {
          continueCalls++;
          return false;
        },
      );

      expect(started, isFalse);
      expect(continueCalls, 1);
    });

    test('skips when userInitiatedDisconnect is true', () async {
      final reconnector = BluetoothReconnector(
        onCheckSystemDevice: (_) async => fail('should not check'),
        onScanForDevice: (_) async => fail('should not scan'),
        onConnect: (_) async => fail('should not connect'),
        onReconnectStateChanged: (_, _) {},
        onReconnectComplete: (_, _) {},
      );

      final started = await reconnector.attemptReconnect(
        pairedDeviceId: 'aa:bb',
        autoReconnectEnabled: true,
        userInitiatedDisconnect: true,
      );

      expect(started, isFalse);
    });

    test('skips when autoReconnectEnabled is false', () async {
      final reconnector = BluetoothReconnector(
        onCheckSystemDevice: (_) async => fail('should not check'),
        onScanForDevice: (_) async => null,
        onConnect: (_) async => false,
        onReconnectStateChanged: (_, _) {},
        onReconnectComplete: (_, _) {},
      );

      final started = await reconnector.attemptReconnect(
        pairedDeviceId: 'aa:bb',
        autoReconnectEnabled: false,
        userInitiatedDisconnect: false,
      );

      expect(started, isFalse);
    });
  });
}
