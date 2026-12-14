import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/services/session_teardown_coordinator.dart';

final _log = Logger('BluetoothForgetDevice');

/// Shows a confirmation dialog, gracefully shuts down LiveKit/VAS, then forgets
/// the paired device. Returns true when the device was forgotten.
Future<bool> confirmAndForgetPairedDevice(
  BuildContext context,
  WidgetRef ref, {
  bool fullReset = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Forget Device'),
      content: const Text(
        'This will disconnect your Halo, stop any active session, and clear '
        'all pairing data. You will need to pair again to reconnect.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Forget Device'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) {
    return false;
  }

  return forgetPairedDeviceWithGracefulShutdown(ref, fullReset: fullReset);
}

/// Gracefully shuts down LiveKit then forgets/resets the paired device.
Future<bool> forgetPairedDeviceWithGracefulShutdown(
  WidgetRef ref, {
  bool fullReset = true,
}) async {
  // Capture before awaits — forget UI / connection row may unmount mid-flow.
  final btController = ref.read(bluetoothControllerProvider.notifier);
  final btStatus = ref.read(bluetoothStatusProvider.notifier);
  final appState = ref.read(appStateManagerProvider.notifier);
  final pairedId = ref.read(bluetoothControllerProvider).pairedDeviceId;

  try {
    await sessionTeardown(ref, reason: SessionTeardownReason.forgetDevice);

    if (fullReset) {
      await btController.resetBluetoothPairing();
    } else {
      await btController.forgetDevice();
    }

    if (pairedId.isNotEmpty) {
      try {
        await appState.unregisterDeviceId(pairedId);
      } catch (e) {
        _log.warning('Device unregister failed (non-fatal): $e');
      }
    }

    btStatus.setState(ModalDisplayState.disconnected);

    return true;
  } catch (e) {
    _log.warning('Forget device flow failed: $e');
    try {
      await btController.forgetDevice();
    } catch (_) {}
    return false;
  }
}
