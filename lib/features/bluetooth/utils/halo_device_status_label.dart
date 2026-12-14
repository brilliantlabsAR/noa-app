import 'package:material_ui/material_ui.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';

class HaloDeviceStatusVisual {
  const HaloDeviceStatusVisual({
    required this.compactLabel,
    required this.fullLabel,
    required this.color,
    this.reasonLabel,
    this.locksDeviceTap = false,
  });

  final String compactLabel;
  final String fullLabel;
  final Color color;
  final String? reasonLabel;
  final bool locksDeviceTap;
}

abstract final class HaloDeviceStatusLabel {
  HaloDeviceStatusLabel._();

  static HaloDeviceStatusVisual resolve({
    required BluetoothConnectionState connectionState,
    Set<String> faults = const {},
    bool isInStandby = false,
    bool isCharging = false,
    bool isChargingSleep = false,
    bool awaitingTapToWake = false,
  }) {
    switch (connectionState) {
      case BluetoothConnectionState.connected:
        if (awaitingTapToWake) {
          return const HaloDeviceStatusVisual(
            compactLabel: 'Press button',
            fullLabel: 'Press button on Halo to wake',
            color: Colors.orange,
            locksDeviceTap: true,
          );
        }
        if (isChargingSleep || (isInStandby && isCharging)) {
          return const HaloDeviceStatusVisual(
            compactLabel: 'Charging',
            fullLabel: 'Charging',
            color: Colors.orange,
          );
        }
        if (isInStandby) {
          return const HaloDeviceStatusVisual(
            compactLabel: 'Standby',
            fullLabel: 'Standby',
            color: Colors.orange,
          );
        }
        if (faults.isNotEmpty) {
          return HaloDeviceStatusVisual(
            compactLabel: 'Limited',
            fullLabel: 'Connected, ${_faultPhrase(faults)} not working',
            reasonLabel: _reasonLabel(faults),
            color: Colors.orange,
          );
        }
        return const HaloDeviceStatusVisual(
          compactLabel: 'Online',
          fullLabel: 'Connected',
          color: Colors.green,
        );
      case BluetoothConnectionState.sleeping:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Sleeping',
          fullLabel: 'Sleeping',
          color: Colors.grey,
        );
      case BluetoothConnectionState.offline:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Offline',
          fullLabel: 'Offline',
          color: Colors.orange,
        );
      case BluetoothConnectionState.disconnected:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Offline',
          fullLabel: 'Ready to connect',
          color: Colors.green,
        );
      case BluetoothConnectionState.connecting:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Connecting…',
          fullLabel: 'Connecting...',
          color: Colors.orange,
        );
      case BluetoothConnectionState.checking:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Connecting…',
          fullLabel: 'Setting up...',
          color: Colors.orange,
        );
      case BluetoothConnectionState.scanning:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Connecting…',
          fullLabel: 'Scanning...',
          color: Colors.orange,
        );
      case BluetoothConnectionState.uploading:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Connecting…',
          fullLabel: 'Uploading...',
          color: Colors.orange,
        );
      case BluetoothConnectionState.firmwareUpdating:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Connecting…',
          fullLabel: 'Updating...',
          color: Colors.orange,
        );
      case BluetoothConnectionState.error:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Error',
          fullLabel: 'Error',
          color: Colors.red,
        );
      case BluetoothConnectionState.deviceReset:
        return const HaloDeviceStatusVisual(
          compactLabel: 'Error',
          fullLabel: 'Device reset',
          color: Colors.red,
        );
    }
  }

  static String _faultPhrase(Set<String> faults) {
    final parts = faults
        .map((f) => f.trim().toLowerCase())
        .where((f) => f.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'some features';
    }
    if (parts.length == 1) {
      return parts.first;
    }
    final last = parts.removeLast();
    return '${parts.join(', ')} & $last';
  }

  static String _reasonLabel(Set<String> faults) {
    final parts = faults
        .map((f) => f.trim())
        .where((f) => f.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'Some features not working';
    }
    if (parts.length == 1) {
      return '${parts.first} not working';
    }
    final last = parts.removeLast();
    return '${parts.join(', ')} & $last not working';
  }
}
