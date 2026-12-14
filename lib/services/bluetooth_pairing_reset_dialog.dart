import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/services/settings_livekit_shutdown.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Shows the reset Bluetooth pairing confirmation dialog (settings + inline panel).
Future<void> showBluetoothPairingResetDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Reset Bluetooth Pairing'),
      content: const Text(
        'This will completely reset all Bluetooth pairing data and disconnect '
        'your current device. You will need to pair your device again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await gracefulLivekitShutdownForSettings(ref);
              await ref
                  .read(bluetoothControllerProvider.notifier)
                  .resetBluetoothPairing();
              if (context.mounted) {
                LocalNotification.showSuccess(
                  'Bluetooth pairing reset successfully',
                );
              }
            } catch (e) {
              if (context.mounted) {
                LocalNotification.showError('Failed to reset pairing: $e');
              }
            }
          },
          child: Text(
            'Reset',
            style: SettingsTheme.destructiveAction(dialogContext),
          ),
        ),
      ],
    ),
  );
}
