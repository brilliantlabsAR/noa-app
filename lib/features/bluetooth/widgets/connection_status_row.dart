import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/bluetooth/utils/halo_device_status_label.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/session_teardown_coordinator.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// A reusable widget that displays both Bluetooth device and LiveKit (NOA) connection status
/// side by side with colored status indicators.
class ConnectionStatusRow extends ConsumerWidget {
  /// The current Bluetooth connection state
  final BluetoothConnectionState bluetoothState;

  /// When true, shows short Online/Offline and On/Off labels (settings panel).
  final bool useCompactStatusLabels;

  /// Phone mode — left column shows mic status; LiveKit works without Halo BLE.
  final bool glasslessMode;

  /// False in Settings: no outline, a thin shadow on a light surface instead.
  final bool outlined;

  const ConnectionStatusRow({
    super.key,
    required this.bluetoothState,
    this.useCompactStatusLabels = false,
    this.glasslessMode = false,
    this.outlined = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveKitStatus = ref.watch(liveKitRoomStatusProvider);
    final noaReadiness = ref.watch(noaSessionReadinessProvider);
    final hardwareFaults = ref.watch(
      deviceControllerProvider.select((s) => s.hardwareFaults),
    );
    final isInStandby = ref.watch(
      standbyCoordinatorProvider.select((s) => s.isInStandby),
    );
    final isCharging = ref.watch(
      deviceControllerProvider.select((s) => s.isCharging),
    );
    final chargingSleep = ref.watch(haloChargingSleepProvider);
    final deviceVisual = HaloDeviceStatusLabel.resolve(
      connectionState: bluetoothState,
      faults: hardwareFaults,
      isInStandby: isInStandby,
      isCharging: isCharging,
      isChargingSleep: chargingSleep.isOnCharger,
      awaitingTapToWake: chargingSleep.awaitingTap,
    );
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: outlined
          ? BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.3,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.2),
              ),
            )
          : BoxDecoration(
              color: AppColors.islandSurface(context),
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Bluetooth (Device) status - tappable
            Expanded(
              child: _buildTappableStatusIndicator(
                context,
                ref: ref,
                label: glasslessMode ? 'Halo' : 'Device',
                statusText: glasslessMode
                    ? (useCompactStatusLabels ? 'Offline' : 'Paused')
                    : useCompactStatusLabels
                    ? deviceVisual.compactLabel
                    : deviceVisual.fullLabel,
                statusReason: glasslessMode || !useCompactStatusLabels
                    ? null
                    : deviceVisual.reasonLabel,
                color: glasslessMode ? Colors.grey : deviceVisual.color,
                onTap: () => _handleBluetoothTap(
                  ref,
                  bluetoothState,
                  locksDeviceTap: deviceVisual.locksDeviceTap,
                ),
                isInteractive: glasslessMode
                    ? false
                    : _isBluetoothInteractive(bluetoothState),
              ),
            ),
            // Divider
            Container(
              width: 1,
              color: theme.colorScheme.outline.withValues(alpha: 0.3),
            ),
            // LiveKit (NOA) status - tappable
            Expanded(
              child: _buildTappableStatusIndicator(
                context,
                ref: ref,
                label: 'NOA',
                statusText: useCompactStatusLabels
                    ? noaReadiness.compactLabel
                    : noaReadiness.fullLabel,
                color: noaReadiness.color,
                onTap: () => _handleLiveKitTap(
                  ref,
                  liveKitStatus,
                  noaReadiness: noaReadiness,
                  bluetoothState: bluetoothState,
                  glasslessMode: glasslessMode,
                ),
                isInteractive: _isLiveKitInteractive(
                  liveKitStatus,
                  bluetoothState,
                  noaReadiness: noaReadiness,
                  glasslessMode: glasslessMode,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build a tappable status indicator with dot, label, and status text
  Widget _buildTappableStatusIndicator(
    BuildContext context, {
    required WidgetRef ref,
    required String label,
    required String statusText,
    String? statusReason,
    required Color color,
    required VoidCallback onTap,
    required bool isInteractive,
  }) {
    final theme = Theme.of(context);

    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Status dot
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.5),
                blurRadius: 4,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Label and status
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              Text(
                statusText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: color,
                  fontSize: 10,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 4,
              ),
              if (statusReason != null && statusReason.isNotEmpty) ...[
                Text(
                  statusReason,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: color.withValues(alpha: 0.85),
                    fontSize: 9,
                    height: 1.25,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ],
            ],
          ),
        ),
      ],
    );

    if (!isInteractive) {
      return content;
    }

    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: content,
      ),
    );
  }

  /// Determine if Bluetooth indicator should be interactive
  bool _isBluetoothInteractive(BluetoothConnectionState state) {
    return state == BluetoothConnectionState.connected ||
        state == BluetoothConnectionState.offline ||
        state == BluetoothConnectionState.disconnected ||
        state == BluetoothConnectionState.connecting ||
        state == BluetoothConnectionState.checking ||
        state == BluetoothConnectionState.error;
  }

  /// Determine if LiveKit indicator should be interactive
  bool _isLiveKitInteractive(
    RoomConnectionStatus liveKitStatus,
    BluetoothConnectionState btState, {
    required NoaSessionReadiness noaReadiness,
    bool glasslessMode = false,
  }) {
    if (glasslessMode) {
      return noaReadiness.isSessionReady ||
          noaReadiness.isStarting ||
          liveKitStatus == RoomConnectionStatus.disconnected ||
          liveKitStatus == RoomConnectionStatus.failed ||
          liveKitStatus == RoomConnectionStatus.noInternet ||
          liveKitStatus == RoomConnectionStatus.preparing ||
          liveKitStatus == RoomConnectionStatus.connecting ||
          liveKitStatus == RoomConnectionStatus.reconnecting;
    }

    // Interactive when Device connected, or when starting (cancel), or Off to prompt.
    if (btState == BluetoothConnectionState.connected ||
        noaReadiness.isStarting ||
        noaReadiness.isSessionReady) {
      return true;
    }

    // Off / Failed with no device — still tappable so we can toast.
    return liveKitStatus == RoomConnectionStatus.disconnected ||
        liveKitStatus == RoomConnectionStatus.failed ||
        liveKitStatus == RoomConnectionStatus.noInternet;
  }

  /// Handle tap on Bluetooth status indicator
  void _handleBluetoothTap(
    WidgetRef ref,
    BluetoothConnectionState state, {
    required bool locksDeviceTap,
  }) {
    if (locksDeviceTap) {
      LocalNotification.showInfo(
        'Press the button on your Halo glasses to wake — not this row.',
      );
      return;
    }

    final btController = ref.read(bluetoothControllerProvider.notifier);

    switch (state) {
      case BluetoothConnectionState.connected:
        unawaited(btController.disconnectDeviceUserInitiated());
        break;
      case BluetoothConnectionState.connecting:
      case BluetoothConnectionState.checking:
        unawaited(btController.cancelDeviceConnecting());
        break;
      case BluetoothConnectionState.offline:
      case BluetoothConnectionState.error:
        unawaited(btController.reconnectDeviceUserInitiated());
        break;
      case BluetoothConnectionState.disconnected:
        unawaited(btController.startDevicePairingScan());
        break;
      default:
        break;
    }
  }

  bool _checkConnectivity(WidgetRef ref) {
    final isConnected = ref.read(isConnectedProvider);
    if (!isConnected) {
      LocalNotification.showWarning("Please enable internet connection");
      return false;
    }
    return true;
  }

  /// Handle tap on LiveKit (NOA) status indicator
  void _handleLiveKitTap(
    WidgetRef ref,
    RoomConnectionStatus status, {
    required NoaSessionReadiness noaReadiness,
    required BluetoothConnectionState bluetoothState,
    bool glasslessMode = false,
  }) {
    final liveKitController = ref.read(liveKitControllerProvider.notifier);

    if (glasslessMode) {
      if (noaReadiness.isStarting ||
          status == RoomConnectionStatus.preparing ||
          status == RoomConnectionStatus.connecting ||
          status == RoomConnectionStatus.reconnecting) {
        unawaited(liveKitController.cancelNoaConnecting());
        return;
      }
      if (noaReadiness.isSessionReady ||
          status == RoomConnectionStatus.connected) {
        unawaited(
          sessionTeardown(
            ref,
            reason: SessionTeardownReason.phoneUserDisconnect,
          ),
        );
        return;
      }
      if (!_checkConnectivity(ref)) {
        return;
      }
      unawaited(() async {
        await liveKitController.ensureReadyForGlasslessInit();
        await liveKitController.initializeGlassless();
      }());
      return;
    }

    if (noaReadiness.isStarting ||
        status == RoomConnectionStatus.preparing ||
        status == RoomConnectionStatus.connecting ||
        status == RoomConnectionStatus.reconnecting) {
      unawaited(liveKitController.cancelNoaConnecting());
      return;
    }

    if (noaReadiness.isSessionReady ||
        status == RoomConnectionStatus.connected) {
      unawaited(liveKitController.disconnectNoaKeepDevice());
      return;
    }

    // Off / Failed / No network → try join
    if (!_checkConnectivity(ref)) {
      return;
    }
    if (bluetoothState != BluetoothConnectionState.connected) {
      LocalNotification.showWarning('Connect Halo first');
      return;
    }
    unawaited(() async {
      final ok = await liveKitController.connectNoaIfDeviceReady();
      if (!ok) {
        LocalNotification.showWarning('Connect Halo first');
      }
    }());
  }
}
