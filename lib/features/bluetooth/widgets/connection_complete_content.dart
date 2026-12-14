import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/features/bluetooth/widgets/connection_status_row.dart';
import 'package:noa/widgets/quota_usage_gauge.dart';
import 'package:noa/features/bluetooth/theme/bluetooth_theme.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/widgets/components/base_button.dart';

/// Content widget for connection complete state in bluetooth modal
/// Shows success message and device information
class ConnectionCompleteContent extends ConsumerStatefulWidget {
  final BluetoothControllerState bluetoothState;
  final VoidCallback onDismiss;
  final VoidCallback? onDisconnect;
  final VoidCallback? onForgetDevice;

  const ConnectionCompleteContent({
    super.key,
    required this.bluetoothState,
    required this.onDismiss,
    this.onDisconnect,
    this.onForgetDevice,
  });

  @override
  ConsumerState<ConnectionCompleteContent> createState() =>
      _ConnectionCompleteContentState();
}

class _ConnectionCompleteContentState
    extends ConsumerState<ConnectionCompleteContent>
    with TickerProviderStateMixin {
  late AnimationController _successController;
  late Animation<double> _successScale;
  late Animation<double> _successOpacity;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _playSuccessAnimation();
  }

  @override
  void dispose() {
    _successController.dispose();
    super.dispose();
  }

  void _setupAnimations() {
    _successController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _successScale = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _successController, curve: Curves.elasticOut),
    );

    _successOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _successController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
      ),
    );
  }

  void _playSuccessAnimation() {
    _successController.forward();
  }

  @override
  Widget build(BuildContext context) {
    // Use deviceName, fall back to originalDeviceName (preserved during DFU), then generic fallback
    final deviceName = widget.bluetoothState.deviceName.isNotEmpty
        ? widget.bluetoothState.deviceName
        : widget.bluetoothState.originalDeviceName?.isNotEmpty == true
        ? widget.bluetoothState.originalDeviceName!
        : 'Halo';

    // Watch hardware faults from the device controller
    final hardwareFaults = ref.watch(
      deviceControllerProvider.select((s) => s.hardwareFaults),
    );
    final hasFaults = hardwareFaults.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Success animation
          _buildSuccessAnimation(context, hasFaults: hasFaults),

          const SizedBox(height: 24),

          // Success message
          _buildSuccessMessage(context, deviceName, hasFaults: hasFaults),

          // Hardware fault banner (if any)
          if (hasFaults) ...[
            const SizedBox(height: 16),
            _buildHardwareFaultBanner(context, hardwareFaults),
          ],

          const SizedBox(height: 24),

          // Device information
          _buildDeviceInfo(context, deviceName, hasFaults: hasFaults),

          const SizedBox(height: 16),

          // Connection status indicators (Bluetooth + LiveKit)
          ConnectionStatusRow(
            bluetoothState: widget.bluetoothState.connectionState,
          ),

          const SizedBox(height: 10),
          const QuotaUsageGauge(compact: true),

          const SizedBox(height: 24),

          // Next steps
          _buildNextSteps(context),

          const SizedBox(height: 24),

          // Action buttons
          _buildActionButtons(context),
        ],
      ),
    );
  }

  /// Build animated success indicator
  Widget _buildSuccessAnimation(
    BuildContext context, {
    bool hasFaults = false,
  }) {
    final color = hasFaults ? Colors.orange : Colors.green;
    return AnimatedBuilder(
      animation: _successController,
      builder: (context, child) {
        return Opacity(
          opacity: _successOpacity.value,
          child: Transform.scale(
            scale: _successScale.value,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 3),
              ),
              child: Icon(
                hasFaults ? Icons.warning_amber_rounded : Icons.check,
                size: 40,
                color: color,
              ),
            ),
          ),
        );
      },
    );
  }

  /// Build success message
  Widget _buildSuccessMessage(
    BuildContext context,
    String deviceName, {
    bool hasFaults = false,
  }) {
    final title = hasFaults ? 'Connected (Limited)' : 'Connection Successful!';
    final subtitle = hasFaults
        ? '$deviceName is connected but some features may be unavailable'
        : '$deviceName is now connected and ready to use';
    return Column(
      children: [
        Text(
          title,
          style: BluetoothTheme.connectionSuccessTitle(
            context,
            hasFaults: hasFaults,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: BluetoothTheme.connectionSuccessSubtitle(context),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  /// Build device information section
  Widget _buildDeviceInfo(
    BuildContext context,
    String deviceName, {
    bool hasFaults = false,
  }) {
    final mtu = widget.bluetoothState.currentMTU;
    final connectionTime = widget.bluetoothState.lastConnectionTime;
    final statusColor = hasFaults ? Colors.orange : Colors.green;
    final statusText = hasFaults ? 'Connected (Limited)' : 'Connected & Ready';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.smartphone, color: statusColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deviceName,
                      style: BluetoothTheme.connectionDeviceName(context),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: BluetoothTheme.connectionStatusLabel(
                        context,
                        statusColor: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                hasFaults ? Icons.warning_amber_rounded : Icons.check_circle,
                color: statusColor,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Connection details
          Row(
            children: [
              Expanded(
                child: _buildConnectionDetail(
                  context,
                  'MTU Size',
                  '$mtu bytes',
                  Icons.speed,
                ),
              ),
              Container(
                width: 1,
                height: 40,
                color: Theme.of(context).colorScheme.outline
                    .withValues(alpha: 0.3),
              ),
              Expanded(
                child: _buildConnectionDetail(
                  context,
                  'Connected',
                  _formatConnectionTime(connectionTime),
                  Icons.access_time,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Build hardware fault banner showing which components are faulty
  Widget _buildHardwareFaultBanner(BuildContext context, Set<String> faults) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: Colors.orange,
              ),
              const SizedBox(width: 8),
              Text(
                'Hardware Issues \nDetected',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: faults.map((fault) {
              final icon = _getFaultIcon(fault);
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: Colors.orange),
                    const SizedBox(width: 4),
                    Text(
                      '$fault faulty',
                      style: BluetoothTheme.connectionFaultChip(context),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  /// Get icon for a given hardware fault type
  IconData _getFaultIcon(String fault) {
    switch (fault.toLowerCase()) {
      case 'display':
        return Icons.desktop_windows_outlined;
      case 'camera':
        return Icons.camera_alt_outlined;
      case 'mic':
      case 'microphone':
        return Icons.mic_off_outlined;
      case 'speaker':
        return Icons.volume_off_outlined;
      default:
        return Icons.error_outline;
    }
  }

  /// Build connection detail item
  Widget _buildConnectionDetail(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) {
    return Column(
      children: [
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  /// Build next steps section
  Widget _buildNextSteps(BuildContext context) {
    // Get device name for dynamic messaging
    final deviceName = widget.bluetoothState.deviceName.isNotEmpty
        ? widget.bluetoothState.deviceName
        : widget.bluetoothState.originalDeviceName?.isNotEmpty == true
        ? widget.bluetoothState.originalDeviceName!
        : 'Halo';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryColor.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.rocket_launch,
                size: 20,
                color: AppColors.primaryColor,
              ),
              const SizedBox(width: 8),
              Text(
                'What\'s Next?',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildNextStepItem(
            context,
            'Start chatting with Noa on your $deviceName',
          ),
          const SizedBox(height: 6),
          _buildNextStepItem(
            context,
            'Explore apps and features in the Tune section',
          ),
          const SizedBox(height: 6),
          _buildNextStepItem(
            context,
            'Your $deviceName will auto-reconnect when nearby',
          ),
        ],
      ),
    );
  }

  /// Build next step item
  Widget _buildNextStepItem(BuildContext context, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 4,
          height: 4,
          margin: const EdgeInsets.only(top: 6),
          decoration: const BoxDecoration(
            color: AppColors.primaryColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.primaryColor.withValues(alpha: 0.8),
            ),
          ),
        ),
      ],
    );
  }

  /// Build action buttons (Done, Disconnect, Forget)
  Widget _buildActionButtons(BuildContext context) {
    return Column(
      children: [
        // Primary Done button
        SizedBox(
          width: double.infinity,
          child: BaseButton(
            text: 'Done',
            icon: Icons.check,
            onPressed: widget.onDismiss,
            primaryColor: Colors.green,
            width: double.infinity,
            height: 50,
          ),
        ),

        if (widget.onDisconnect != null || widget.onForgetDevice != null)
          const SizedBox(height: 12),

        // Secondary action buttons - each on separate rows
        if (widget.onDisconnect != null)
          SizedBox(
            width: double.infinity,
            child: _buildSecondaryButton(
              context,
              'Disconnect',
              Icons.bluetooth_disabled,
              Colors.orange,
              widget.onDisconnect!,
            ),
          ),

        if (widget.onDisconnect != null && widget.onForgetDevice != null)
          const SizedBox(height: 8),

        if (widget.onForgetDevice != null)
          SizedBox(
            width: double.infinity,
            child: _buildSecondaryButton(
              context,
              'Forget Device',
              Icons.delete,
              Colors.red,
              () => _showForgetDeviceConfirmation(context),
            ),
          ),
      ],
    );
  }

  /// Build secondary action button
  Widget _buildSecondaryButton(
    BuildContext context,
    String label,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return SizedBox(
      height: 44,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label, style: BluetoothTheme.secondaryActionLabel(context)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.1),
          foregroundColor: color,
          elevation: 0,
          side: BorderSide(color: color.withValues(alpha: 0.3), width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  /// Show confirmation dialog for forget device action
  void _showForgetDeviceConfirmation(BuildContext context) {
    final deviceName = widget.bluetoothState.deviceName.isNotEmpty
        ? widget.bluetoothState.deviceName
        : 'Halo';

    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Forget $deviceName?'),
        content: Text(
          'This will permanently remove $deviceName from your saved devices. You\'ll need to pair it again to reconnect.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(true);
              widget.onForgetDevice?.call();
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Forget Device'),
          ),
        ],
      ),
    );
  }

  /// Format connection time for display
  String _formatConnectionTime(DateTime? connectionTime) {
    if (connectionTime == null) return 'Just now';

    final now = DateTime.now();
    final difference = now.difference(connectionTime);

    if (difference.inSeconds < 60) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }
}
