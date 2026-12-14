import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

final _log = Logger("ScanningContent");

/// Content widget for scanning state in bluetooth modal
/// Shows discovered devices and allows selection
class ScanningContent extends ConsumerStatefulWidget {
  final BluetoothControllerState bluetoothState;
  final Function(BrilliantScannedDevice) onDeviceSelected;
  final VoidCallback onStopScanning;

  const ScanningContent({
    super.key,
    required this.bluetoothState,
    required this.onDeviceSelected,
    required this.onStopScanning,
  });

  @override
  ConsumerState<ScanningContent> createState() => _ScanningContentState();
}

class _ScanningContentState extends ConsumerState<ScanningContent>
    with TickerProviderStateMixin {
  late AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _startAnimationIfScanning();

    // Listen for real-time changes to modal scanning state
    ref.listenManual(
      bluetoothStatusProvider.select((state) => state.displayState),
      (previous, next) {
        if (mounted) {
          // Animation should run whenever modal is in scanning state
          final shouldAnimate = next == ModalDisplayState.scanning;
          _log.fine(
            "Modal state changed: $previous -> $next, shouldAnimate: $shouldAnimate",
          );
          _updateAnimationForScanState(shouldAnimate);
        }
      },
    );
  }

  @override
  void didUpdateWidget(ScanningContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startAnimationIfScanning();
  }

  void _startAnimationIfScanning() {
    // Get the modal state to determine if we should animate
    final modalState = ref.read(bluetoothStatusProvider).displayState;
    final shouldAnimate = modalState == ModalDisplayState.scanning;
    _updateAnimationForScanState(shouldAnimate);
  }

  void _updateAnimationForScanState(bool shouldAnimate) {
    if (!mounted) return;

    if (shouldAnimate && !_rotationController.isAnimating) {
      _log.fine("Starting scanning animation");
      _rotationController.repeat();
    } else if (!shouldAnimate && _rotationController.isAnimating) {
      _log.fine("Stopping scanning animation");
      _rotationController.stop();
    }
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final discoveredDevices = widget.bluetoothState.discoveredDevices;
    final scanTimedOut =
        !widget.bluetoothState.isScanning &&
        widget.bluetoothState.errorMessage != null &&
        discoveredDevices.isEmpty;
    // Permission denial is not a "no devices found" problem — the only fix
    // is granting Bluetooth in system Settings.
    final permissionDenied =
        scanTimedOut &&
        BluetoothConstants.isBluetoothPermissionMessage(
          widget.bluetoothState.errorMessage!,
        );

    // Ensure animation state is synchronized with modal state on every build
    final modalState = ref.watch(
      bluetoothStatusProvider.select((state) => state.displayState),
    );
    final shouldAnimate = modalState == ModalDisplayState.scanning;

    // Update animation state if needed
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateAnimationForScanState(shouldAnimate);
      }
    });

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Scanning indicator or timeout message
          if (scanTimedOut)
            _buildScanTimeoutPanel(context, permissionDenied: permissionDenied)
          else
            _buildScanningIndicator(context),

          const SizedBox(height: 24),

          // Device list
          if (discoveredDevices.isNotEmpty) ...[
            Text('Found Devices', style: AppTypography.statLabel(context)),
            const SizedBox(height: 12),
            _buildDeviceList(context, discoveredDevices),
            const SizedBox(height: 20),
          ],

          // Permission denied → Settings; timeout → retry; else stop scanning.
          SizedBox(
            width: double.infinity,
            child: BaseButton(
              text: permissionDenied
                  ? 'Open Settings'
                  : scanTimedOut
                  ? 'Retry Scan'
                  : 'Stop Scanning',
              icon: permissionDenied
                  ? Icons.settings
                  : scanTimedOut
                  ? Icons.refresh
                  : Icons.stop,
              onPressed: permissionDenied
                  ? () => openAppSettings()
                  : scanTimedOut
                  ? () {
                      ref
                          .read(bluetoothControllerProvider.notifier)
                          .startScanning();
                    }
                  : widget.onStopScanning,
              primaryColor: scanTimedOut
                  ? AppColors.primary
                  : Colors.grey[600]!,
              width: double.infinity,
              height: 44,
            ),
          ),
        ],
      ),
    );
  }

  /// Build scan timeout panel with retry / Settings guidance
  Widget _buildScanTimeoutPanel(
    BuildContext context, {
    required bool permissionDenied,
  }) {
    final message =
        widget.bluetoothState.errorMessage ??
        'No devices found. Keep your Halo close and powered on.';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(
            permissionDenied
                ? Icons.bluetooth_disabled
                : Icons.bluetooth_searching,
            size: 48,
            color: Colors.orange,
          ),
          const SizedBox(height: 12),
          Text(
            permissionDenied
                ? 'Bluetooth permission needed'
                : 'No devices found',
            style: AppTypography.statLabel(context),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: AppTypography.bodySmall(context),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// Build scanning indicator with animation
  Widget _buildScanningIndicator(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          // Animated scanning icon
          RotationTransition(
            turns: _rotationController,
            child: const Icon(Icons.radar, size: 48, color: AppColors.primary),
          ),
          const SizedBox(height: 12),
          Text(
            'Looking for your Halo…',
            style: AppTypography.statLabel(context),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Checking saved Bluetooth connections, then scanning nearby. '
            'Keep your Halo close and powered on.',
            style: AppTypography.bodySmall(context),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// Build list of discovered devices
  Widget _buildDeviceList(
    BuildContext context,
    List<BrilliantScannedDevice> devices,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: devices
            .map((device) => _buildDeviceItem(context, device))
            .toList(),
      ),
    );
  }

  /// Build individual device item
  Widget _buildDeviceItem(BuildContext context, BrilliantScannedDevice device) {
    final isFirst =
        widget.bluetoothState.discoveredDevices.indexOf(device) == 0;
    final isLast =
        widget.bluetoothState.discoveredDevices.indexOf(device) ==
        widget.bluetoothState.discoveredDevices.length - 1;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => widget.onDeviceSelected(device),
        borderRadius: BorderRadius.vertical(
          top: isFirst ? const Radius.circular(12) : Radius.zero,
          bottom: isLast ? const Radius.circular(12) : Radius.zero,
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: isLast
                ? null
                : Border(
                    bottom: BorderSide(
                      color: Theme.of(context).colorScheme.outline
                          .withValues(alpha: 0.2),
                    ),
                  ),
          ),
          child: Row(
            children: [
              // Device icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.smartphone,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              // Device info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.device.advName.isNotEmpty
                          ? device.device.advName
                          : 'Unknown Halo',
                      style: AppTypography.statLabel(context, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID: ${device.device.remoteId.toString().substring(0, 8)}...',
                      style: AppTypography.caption(context)
                          .copyWith(fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
              // Signal strength indicator
              _buildSignalStrength(context, device.rssi ?? -100),
              const SizedBox(width: 8),
              // Connect arrow
              Icon(
                Icons.chevron_right,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Build signal strength indicator based on RSSI
  Widget _buildSignalStrength(BuildContext context, int rssi) {
    // Convert RSSI to signal strength (0-4 bars)
    int strength;
    if (rssi >= -50) {
      strength = 4; // Excellent
    } else if (rssi >= -70) {
      strength = 3; // Good
    } else if (rssi >= -80) {
      strength = 2; // Fair
    } else if (rssi >= -90) {
      strength = 1; // Poor
    } else {
      strength = 0; // Very poor
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(4, (index) {
        final isActive = index < strength;
        return Container(
          margin: const EdgeInsets.only(right: 2),
          width: 3,
          height: 8 + (index * 3).toDouble(),
          decoration: BoxDecoration(
            color: isActive
                ? (strength >= 3
                      ? Colors.green
                      : strength >= 2
                      ? Colors.orange
                      : Colors.red)
                : Colors.grey.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(1),
          ),
        );
      }),
    );
  }
}
