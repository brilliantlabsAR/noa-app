import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/features/bluetooth/utils/halo_device_status_label.dart';

void main() {
  group('HaloDeviceStatusLabel', () {
    test('connected awake is Online / Connected', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
      );
      expect(v.compactLabel, 'Online');
      expect(v.fullLabel, 'Connected');
      expect(v.color, Colors.green);
    });

    test('connected + voice standby is Standby', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        isInStandby: true,
      );
      expect(v.compactLabel, 'Standby');
      expect(v.fullLabel, 'Standby');
      expect(v.color, Colors.orange);
    });

    test('connected + charging standby is Charging', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        isInStandby: true,
        isCharging: true,
      );
      expect(v.compactLabel, 'Charging');
      expect(v.fullLabel, 'Charging');
      expect(v.color, Colors.orange);
    });

    test(
      'connected + charging sleep is Charging even if not voice standby',
      () {
        final v = HaloDeviceStatusLabel.resolve(
          connectionState: BluetoothConnectionState.connected,
          isChargingSleep: true,
        );
        expect(v.compactLabel, 'Charging');
        expect(v.fullLabel, 'Charging');
      },
    );

    test('connected + awaiting Halo button after unplug', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        awaitingTapToWake: true,
      );
      expect(v.compactLabel, 'Press button');
      expect(v.fullLabel, 'Press button on Halo to wake');
      expect(v.locksDeviceTap, isTrue);
      expect(v.color, Colors.orange);
    });

    test('press-button-on-Halo wins over charging label', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        isCharging: true,
        isChargingSleep: true,
        awaitingTapToWake: true,
      );
      expect(v.fullLabel, 'Press button on Halo to wake');
      expect(v.locksDeviceTap, isTrue);
    });

    test('connected + charging but awake stays Online', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        isCharging: true,
      );
      expect(v.compactLabel, 'Online');
    });

    test('sleeping is Sleeping', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.sleeping,
      );
      expect(v.compactLabel, 'Sleeping');
      expect(v.fullLabel, 'Sleeping');
      expect(v.color, Colors.grey);
    });

    test('disconnected compact is Offline', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.disconnected,
      );
      expect(v.compactLabel, 'Offline');
      expect(v.fullLabel, 'Ready to connect');
    });

    test('connected faults is Limited with reason', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        faults: {'Display'},
      );
      expect(v.compactLabel, 'Limited');
      expect(v.fullLabel, contains('display'));
      expect(v.reasonLabel, 'Display not working');
    });

    test('connected multi-fault reason lists both', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
        faults: {'Display', 'Camera'},
      );
      expect(v.compactLabel, 'Limited');
      expect(v.reasonLabel, 'Display & Camera not working');
    });

    test('online has no reasonLabel', () {
      final v = HaloDeviceStatusLabel.resolve(
        connectionState: BluetoothConnectionState.connected,
      );
      expect(v.reasonLabel, isNull);
    });
  });
}
