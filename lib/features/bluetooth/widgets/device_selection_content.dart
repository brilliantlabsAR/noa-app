import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart'
    show FbpErrorCode, FlutterBluePlus, FlutterBluePlusException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/features/bluetooth/widgets/connection_status_row.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/components/base_button.dart' as base;
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

final _log = Logger('DeviceSelectionContent');

/// Content widget for device selection state in bluetooth modal
/// Shows saved device with reconnect/forget options, or connect button if no device
class DeviceSelectionContent extends ConsumerWidget {
  final BluetoothControllerState bluetoothState;
  final VoidCallback onScanPressed;
  final VoidCallback onReconnectPressed;
  final VoidCallback onForgetPressed;

  const DeviceSelectionContent({
    super.key,
    required this.bluetoothState,
    required this.onScanPressed,
    required this.onReconnectPressed,
    required this.onForgetPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoReconnectEnabled = ref.watch(
      bluetoothStatusProvider.select((s) => s.autoReconnectEnabled),
    );
    final modalNotifier = ref.read(bluetoothStatusProvider.notifier);

    final hasSavedDevice = bluetoothState.pairedDeviceId.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Auto-reconnect toggle
          _buildAutoReconnectToggle(
            context,
            autoReconnectEnabled,
            modalNotifier,
          ),
          const SizedBox(height: 24),
          // Recoverable status / hint — avoids heavy red “error slab”
          if (bluetoothState.errorMessage != null &&
              bluetoothState.errorMessage!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _BluetoothInlineNotice(
                message: bluetoothState.errorMessage!,
              ),
            ),
          if (hasSavedDevice) ...[
            // Saved device section
            _buildSavedDeviceSection(context),
            const SizedBox(height: 12),
            // Connection status indicators (Bluetooth + LiveKit)
            ConnectionStatusRow(bluetoothState: bluetoothState.connectionState),
            const SizedBox(height: 20),
            // Action buttons for saved device
            _buildSavedDeviceButtons(context),
          ] else ...[
            // No device section
            _buildNoDeviceSection(context),
            const SizedBox(height: 20),
            // Connect button
            _buildConnectButton(context),
          ],
        ],
      ),
    );
  }

  /// Build auto-reconnect toggle section
  Widget _buildAutoReconnectToggle(
    BuildContext context,
    bool autoReconnectEnabled,
    BluetoothStatus modalNotifier,
  ) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.3),
          style: BorderStyle.solid,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-Reconnect',
                  style: AppTypography.statLabel(context, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  'Automatically scan and connect to your device',
                  style: AppTypography.bodySmall(context),
                ),
              ],
            ),
          ),
          Switch(
            value: autoReconnectEnabled,
            onChanged: (_) => modalNotifier.toggleAutoReconnect(),
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }

  /// Build saved device information section
  Widget _buildSavedDeviceSection(BuildContext context) {
    final deviceName = bluetoothState.deviceName.isNotEmpty
        ? bluetoothState.deviceName
        : 'Saved Device';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              bluetoothState.connectionState == BluetoothConnectionState.offline
              ? Colors.orange.withValues(alpha: 0.5)
              : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          // Device icon
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.smartphone,
              color: Theme.of(context).colorScheme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          // Device info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deviceName,
                  style: AppTypography.statLabel(context, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  _getBluetoothStatusText(bluetoothState.connectionState),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _getBluetoothStatusColor(
                      bluetoothState.connectionState,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Build action buttons for saved device
  Widget _buildSavedDeviceButtons(BuildContext context) {
    return Column(
      children: [
        // Reconnect button
        SizedBox(
          width: double.infinity,
          child: base.BaseButton(
            text: 'Reconnect',
            icon: Icons.refresh,
            onPressed: onReconnectPressed,
            primaryColor: AppColors.primary,
            width: double.infinity,
            height: 50,
          ),
        ),
        const SizedBox(height: 12),
        // Scan for new device button
        SizedBox(
          width: double.infinity,
          child: base.BaseButton(
            text: 'Scan for New Device',
            icon: Icons.search,
            onPressed: onScanPressed,
            primaryColor: Colors.blue[600]!,
            width: double.infinity,
            height: 40,
          ),
        ),
        const SizedBox(height: 12),
        // Forget device button
        SizedBox(
          width: double.infinity,
          child: base.BaseButton(
            text: 'Forget Device',
            icon: Icons.delete_outline,
            onPressed: onForgetPressed,
            primaryColor: Colors.grey[600]!,
            width: double.infinity,
            height: 40,
          ),
        ),
      ],
    );
  }

  /// Build no device section
  Widget _buildNoDeviceSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.bluetooth_searching,
            size: 32,
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          Text(
            'No Device Connected',
            style: AppTypography.statLabel(context, fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Scan for nearby devices to get started',
            style: AppTypography.bodySmall(context),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// Build connect button for no device state
  Widget _buildConnectButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: base.BaseButton(
        text: 'Scan for Devices',
        icon: Icons.bluetooth_searching,
        onPressed: onScanPressed,
        primaryColor: AppColors.primary,
        width: double.infinity,
        height: 50,
      ),
    );
  }

  /// Get human-readable status text for Bluetooth connection state
  String _getBluetoothStatusText(BluetoothConnectionState state) {
    switch (state) {
      case BluetoothConnectionState.connected:
        return 'Connected';
      case BluetoothConnectionState.connecting:
        return 'Connecting...';
      case BluetoothConnectionState.checking:
        return 'Setting up...';
      case BluetoothConnectionState.scanning:
        return 'Scanning...';
      case BluetoothConnectionState.uploading:
        return 'Uploading...';
      case BluetoothConnectionState.firmwareUpdating:
        return 'Updating...';
      case BluetoothConnectionState.offline:
        return 'Offline';
      case BluetoothConnectionState.sleeping:
        return 'Sleeping';
      case BluetoothConnectionState.error:
        return 'Error';
      case BluetoothConnectionState.deviceReset:
        return 'Device reset';
      case BluetoothConnectionState.disconnected:
        return 'Ready to connect';
    }
  }

  /// Get status color for Bluetooth connection state
  Color _getBluetoothStatusColor(BluetoothConnectionState state) {
    switch (state) {
      case BluetoothConnectionState.connected:
        return Colors.green;
      case BluetoothConnectionState.connecting:
      case BluetoothConnectionState.checking:
      case BluetoothConnectionState.scanning:
      case BluetoothConnectionState.uploading:
      case BluetoothConnectionState.firmwareUpdating:
      case BluetoothConnectionState.offline:
        return Colors.orange;
      case BluetoothConnectionState.sleeping:
        return Colors.grey;
      case BluetoothConnectionState.error:
      case BluetoothConnectionState.deviceReset:
        return Colors.red;
      case BluetoothConnectionState.disconnected:
        return Colors.green;
    }
  }
}

/// Compact status line — readable without a heavy red error panel.
class _BluetoothInlineNotice extends StatelessWidget {
  final String message;

  const _BluetoothInlineNotice({required this.message});

  /// Android shows the system "turn on Bluetooth" dialog; the adapter-state
  /// listener clears this notice once the adapter is on. If the dialog can't
  /// be shown (for example the Nearby devices permission was denied), or on
  /// iOS where apps can't open Bluetooth settings directly, open this app's
  /// Settings page instead.
  static Future<void> _turnOnBluetooth() async {
    if (Platform.isAndroid) {
      try {
        await FlutterBluePlus.turnOn();
        return;
      } on FlutterBluePlusException catch (e) {
        if (e.code == FbpErrorCode.userRejected.index) {
          _log.info('Bluetooth turn-on declined by the user');
          return;
        }
        _log.warning('Bluetooth turn-on failed, opening app settings: $e');
      } catch (e) {
        _log.warning('Bluetooth turn-on failed, opening app settings: $e');
      }
    }
    await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final lower = message.toLowerCase();
    final bluetoothOff =
        lower.contains('off') ||
        lower.contains('turned off') ||
        lower.contains('could not be enabled');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                bluetoothOff
                    ? Icons.bluetooth_disabled_outlined
                    : Icons.info_outline,
                size: 20,
                color: cs.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.35,
                    color: AppColors.textPrimary(context),
                  ),
                ),
              ),
            ],
          ),
          if (bluetoothOff) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => unawaited(_turnOnBluetooth()),
              icon: Icon(Icons.settings_outlined, size: 18, color: cs.primary),
              label: Text(
                Platform.isIOS ? 'Open Settings' : 'Turn on Bluetooth',
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
