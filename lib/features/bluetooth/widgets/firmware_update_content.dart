import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/firmware_versions.dart';
import 'package:noa/core/theme/app_theme.dart';
import 'package:noa/core/utils/halo_ota_battery_gate.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/widgets/firmware_update_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/services/dfu_service.dart';

final _log = Logger('FirmwareUpdateContent');

/// Content widget for firmware update state in bluetooth modal
/// Shows firmware update progress with detailed status information and smooth animations
class FirmwareUpdateContent extends ConsumerStatefulWidget {
  final BluetoothControllerState bluetoothState;
  final Function() onUpdateComplete;
  final Function(String error) onUpdateError;

  const FirmwareUpdateContent({
    super.key,
    required this.bluetoothState,
    required this.onUpdateComplete,
    required this.onUpdateError,
  });

  @override
  ConsumerState<FirmwareUpdateContent> createState() =>
      _FirmwareUpdateContentState();
}

class _FirmwareUpdateContentState extends ConsumerState<FirmwareUpdateContent>
    with TickerProviderStateMixin {
  late AnimationController _progressController;
  late Animation<double> _progressAnimation;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  late AnimationController _rotationController;
  late Animation<double> _rotationAnimation;
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  double _lastProgress = 0.0;
  bool _isCompleted = false;

  /// Update tapped while waiting on the battery rule; cleared when the wait ends.
  bool _batteryUpdateRequested = false;
  String _lastPhase = "";

  // Animation debouncing
  DateTime _lastProgressUpdate = DateTime.now();
  static const Duration _progressDebounce = Duration(milliseconds: 100);

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    // The Halo update is not optional: once the battery rule clears while the
    // battery screen is up, start it without waiting for a tap.
    ref.listenManual<bool>(
      deviceControllerProvider.select(
        (s) =>
            s.haloOtaWaitingForBattery &&
            canStartHaloFirmwareUpdate(s.batteryPercent, s.isCharging),
      ),
      (previous, ready) {
        if (previous != false || !ready || _batteryUpdateRequested) {
          return;
        }
        _log.info('[OTA] battery ok — starting Halo update automatically');
        unawaited(_handleBatteryUpdate());
      },
    );
  }

  @override
  void dispose() {
    _progressController.dispose();
    _pulseController.dispose();
    _rotationController.dispose();
    _scaleController.dispose();
    super.dispose();
  }

  void _setupAnimations() {
    // Smooth progress animation
    _progressController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _progressAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _progressController, curve: Curves.linear),
    );

    // Pulse animation for active state
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Rotation animation for firmware icon
    _rotationController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );

    _rotationAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _rotationController, curve: Curves.linear),
    );

    // Scale animation for completion
    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.elasticOut),
    );

    // Start animations
    _pulseController.repeat(reverse: true);
    _rotationController.repeat();
  }

  void _updateProgressWithDebounce(double newProgress) {
    final now = DateTime.now();
    if (now.difference(_lastProgressUpdate) < _progressDebounce) {
      return; // Debounce progress updates
    }
    _lastProgressUpdate = now;

    if ((newProgress - _lastProgress).abs() > 0.01) {
      // Only update if change > 1%
      _lastProgress = newProgress;
      _progressController.animateTo(newProgress);
    }
  }

  void _handleCompletion() {
    if (!_isCompleted) {
      setState(() {
        _isCompleted = true;
      });
      _pulseController.stop();
      _rotationController.stop();
      _scaleController.forward();

      // Complete after showing success animation
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          widget.onUpdateComplete();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final (
      progress: progress,
      phase: currentPhaseRaw,
      connectionState: connectionState,
    ) = ref.watch(
      bluetoothControllerProvider.select(
        (s) => (
          progress: s.firmwareUpdateProgress,
          phase: s.currentFirmwarePhase,
          connectionState: s.connectionState,
        ),
      ),
    );
    ref.watch(
      deviceControllerProvider.select(
        (s) => (s.device?.type, s.currentFirmwareVersion, s.firmwareStatus),
      ),
    );
    final (
      waiting: waitingForBattery,
      percent: batteryPercent,
      charging: isCharging,
    ) = ref.watch(
      deviceControllerProvider.select(
        (s) => (
          waiting: s.haloOtaWaitingForBattery,
          percent: s.batteryPercent,
          charging: s.isCharging,
        ),
      ),
    );
    final deviceState = ref.read(deviceControllerProvider);
    if (!waitingForBattery) {
      _batteryUpdateRequested = false;
    }

    final currentPhase = waitingForBattery
        ? 'Halo update ready'
        : FirmwareUpdateUi.displayPhase(currentPhaseRaw);

    // Handle phase changes with smooth transitions
    if (currentPhase != _lastPhase) {
      _lastPhase = currentPhase;
    }

    // Handle progress updates with debouncing
    _updateProgressWithDebounce(progress);

    // Handle completion - allow completion when progress reaches 100% OR when phase indicates complete
    // Don't require both connected state AND 100% progress simultaneously due to race conditions
    if (!waitingForBattery &&
        (progress >= 1.0 || FirmwareUpdateUi.isCompletePhase(currentPhase)) &&
        connectionState != BluetoothConnectionState.error) {
      _handleCompletion();
    }

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Update icon with animation
          _buildUpdateIcon(context),

          const SizedBox(height: 24),

          // Progress percentage (large)
          _buildProgressDisplay(context),

          const SizedBox(height: 16),

          // Current phase text with smooth transitions
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            transitionBuilder: (Widget child, Animation<double> animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.0, 0.2),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: Text(
              currentPhase,
              key: ValueKey(currentPhase),
              style: AppTheme.textTitleMedium.copyWith(
                color: _isCompleted
                    ? AppColors.successColor
                    : AppColors.primaryColor,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ),

          const SizedBox(height: 24),

          // Progress bar
          _buildProgressBar(context, progress),

          const SizedBox(height: 24),

          // Status information
          _buildStatusInfo(
            context,
            deviceState,
            progress,
            currentPhase,
            waitingForBattery: waitingForBattery,
          ),

          const SizedBox(height: 20),

          // Battery rule: < 20 % and not charging blocks the Halo update.
          if (waitingForBattery)
            _buildBatteryGate(context, batteryPercent, isCharging)
          // Warning message (only show if not failed)
          else if (!_isCompleted && !_isUpdateFailed(currentPhase))
            _buildWarningMessage(context),

          // Cancel/Retry buttons (show when update fails)
          if (_isUpdateFailed(currentPhase)) _buildErrorActions(context),
        ],
      ),
    );
  }

  /// Check if the update has failed based on phase text
  bool _isUpdateFailed(String phase) {
    final lowerPhase = phase.toLowerCase();
    return lowerPhase.contains('failed') ||
        lowerPhase.contains('error') ||
        lowerPhase.contains('timeout');
  }

  /// Build error action buttons (Cancel and Retry)
  Widget _buildErrorActions(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 40),
              const SizedBox(height: 12),
              Text(
                'Firmware update failed',
                style: AppTheme.textTitleMedium.copyWith(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Please try again. Make sure your device is charged and nearby.',
                style: AppTheme.textBodyMedium.copyWith(
                  color: AppColors.textColorGrey,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _handleCancel(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textColorGrey,
                        side: const BorderSide(color: AppColors.textColorGrey),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _handleRetry(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Retry'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Battery screen: leaves the update by dropping the link (setup stays
  /// paused on old firmware), so a low-battery Halo can charge first.
  void _handleCancel(BuildContext context) {
    // Clear DFU state first
    DfuService.clearDfuTransition();
    // Then reset modal/connection
    ref
        .read(bluetoothControllerProvider.notifier)
        .disconnect(userInitiated: true, clearPairing: false);
  }

  void _handleRetry(BuildContext context) {
    // Clear DFU state first
    DfuService.clearDfuTransition();
    // Clear state and start a new scan to retry
    ref
        .read(bluetoothControllerProvider.notifier)
        .disconnect(userInitiated: true, clearPairing: false);
    // Small delay then start scanning again
    Future.delayed(const Duration(milliseconds: 500), () {
      if (context.mounted) {
        ref.read(bluetoothControllerProvider.notifier).startScanning();
      }
    });
  }

  /// Build animated firmware update icon with multiple animation layers
  Widget _buildUpdateIcon(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _pulseAnimation,
        _rotationAnimation,
        _scaleAnimation,
      ]),
      builder: (context, child) {
        return Transform.scale(
          scale: _isCompleted ? _scaleAnimation.value : _pulseAnimation.value,
          child: Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              gradient: _isCompleted
                  ? RadialGradient(
                      colors: [
                        AppColors.successColor.withValues(alpha: 0.3),
                        AppColors.successColor.withValues(alpha: 0.1),
                      ],
                    )
                  : RadialGradient(
                      colors: [
                        AppColors.primaryColor.withValues(alpha: 0.3),
                        AppColors.primaryColor.withValues(alpha: 0.1),
                      ],
                    ),
              shape: BoxShape.circle,
              border: Border.all(
                color: _isCompleted
                    ? AppColors.successColor
                    : AppColors.primaryColor,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color:
                      (_isCompleted
                              ? AppColors.successColor
                              : AppColors.primaryColor)
                          .withValues(alpha: 0.3),
                  blurRadius: 12,
                  spreadRadius: _isCompleted ? 0 : _pulseAnimation.value * 2,
                ),
              ],
            ),
            child: Transform.rotate(
              angle: _isCompleted ? 0 : _rotationAnimation.value * 2 * 3.14159,
              child: Icon(
                _isCompleted
                    ? Icons.check_circle_rounded
                    : Icons.memory_rounded,
                size: 45,
                color: _isCompleted
                    ? AppColors.successColor
                    : AppColors.primaryColor,
              ),
            ),
          ),
        );
      },
    );
  }

  /// Build large progress percentage display with smooth number transitions
  Widget _buildProgressDisplay(BuildContext context) {
    return Column(
      children: [
        AnimatedBuilder(
          animation: _progressAnimation,
          builder: (context, child) {
            final value = _progressAnimation.value.clamp(0.0, 1.0);
            return Text(
              '${(value * 100).round()}%',
              style: AppTheme.textDisplayLarge.copyWith(
                color: _isCompleted
                    ? AppColors.successColor
                    : AppColors.primaryColor,
                fontFamily: 'monospace',
                fontSize: 48,
                fontWeight: FontWeight.w700,
                shadows: [
                  Shadow(
                    color:
                        (_isCompleted
                                ? AppColors.successColor
                                : AppColors.primaryColor)
                            .withValues(alpha: 0.3),
                    blurRadius: 8,
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            );
          },
        ),
        if (_isCompleted) ...[
          const SizedBox(height: 8),
          Text(
            'Complete!',
            style: AppTheme.textBodyMedium.copyWith(
              color: AppColors.textColorGrey,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  /// Build enhanced progress bar with smooth animations
  Widget _buildProgressBar(BuildContext context, double progress) {
    return Container(
      width: double.infinity,
      height: 12,
      decoration: BoxDecoration(
        color: AppColors.textColorGrey.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: AnimatedBuilder(
        animation: _progressAnimation,
        builder: (context, child) {
          return Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(6)),
            child: LinearProgressIndicator(
              value: _progressAnimation.value,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation<Color>(
                _isCompleted ? AppColors.successColor : AppColors.primaryColor,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
          );
        },
      ),
    );
  }

  /// Build status information section
  Widget _buildStatusInfo(
    BuildContext context,
    DeviceState deviceState,
    double progress,
    String currentPhase, {
    required bool waitingForBattery,
  }) {
    // Get device type from device or DFU state during update
    final deviceType =
        deviceState.device?.type ?? DfuService.currentState.originalDeviceType;

    // Get current firmware version — only show when valid semver
    final rawVersion = deviceState.currentFirmwareVersion.isNotEmpty
        ? deviceState.currentFirmwareVersion
        : DfuService.currentState.originalFirmwareVersion ?? '';
    final deviceTypeForVersion =
        deviceState.device?.type ?? DfuService.currentState.originalDeviceType;
    final currentVersion =
        deviceTypeForVersion != null &&
            DeviceFirmwareVersions.isValidFirmwareVersion(
              deviceTypeForVersion,
              rawVersion,
            )
        ? rawVersion
        : (rawVersion.isEmpty ? 'Checking…' : 'Unknown');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Update Details',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          _buildStatusRow(
            context,
            'Device Type',
            deviceType?.name.toUpperCase() ?? 'Unknown',
          ),
          _buildStatusRow(context, 'Current Version', currentVersion),
          _buildStatusRow(
            context,
            'Target Version',
            FirmwareUpdateUi.targetVersion(deviceType),
          ),
          _buildStatusRow(
            context,
            'Time Remaining',
            _getEstimatedTime(progress),
          ),
          _buildStatusRow(
            context,
            'Status',
            waitingForBattery
                ? 'Waiting for battery'
                : _isCompleted
                ? _getStatusText(deviceState.firmwareStatus)
                : 'Updating',
          ),
        ],
      ),
    );
  }

  /// Build status row
  Widget _buildStatusRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.7),
            ),
          ),
          Flexible(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  /// Battery reason + Update button. Follows live `0x0C` reports: the button
  /// enables as soon as Halo reaches 20 % or goes on the charger.
  Widget _buildBatteryGate(
    BuildContext context,
    int? batteryPercent,
    bool isCharging,
  ) {
    final canStart = canStartHaloFirmwareUpdate(batteryPercent, isCharging);
    final blockedMessage = HaloOtaBatteryGate.blockedMessage(
      batteryPercent,
      isCharging,
    );
    final String message;
    if (blockedMessage != null) {
      message = blockedMessage;
    } else if (isCharging) {
      message = batteryPercent != null
          ? 'Halo is charging ($batteryPercent%). Ready to update.'
          : 'Halo is charging. Ready to update.';
    } else {
      message = 'Halo is at $batteryPercent%. Ready to update.';
    }
    final color = canStart ? AppColors.successColor : AppColors.accentColor;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                isCharging
                    ? Icons.battery_charging_full_rounded
                    : canStart
                    ? Icons.battery_std_rounded
                    : Icons.battery_alert_rounded,
                color: color,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    message,
                    key: ValueKey(message),
                    style: AppTheme.textBodyMedium.copyWith(
                      color: AppColors.textColorGrey,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _handleCancel(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textColorGrey,
                    side: const BorderSide(color: AppColors.textColorGrey),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Disconnect'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: canStart && !_batteryUpdateRequested
                      ? _handleBatteryUpdate
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Update'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _handleBatteryUpdate() async {
    setState(() {
      _batteryUpdateRequested = true;
    });
    await ref
        .read(bluetoothControllerProvider.notifier)
        .retryHaloFirmwareUpdateAfterBatteryGate();
    if (mounted) {
      setState(() {
        _batteryUpdateRequested = false;
      });
    }
  }

  /// Build warning message with enhanced styling
  Widget _buildWarningMessage(BuildContext context) {
    return AnimatedOpacity(
      opacity: _isCompleted ? 0.5 : 1.0,
      duration: const Duration(milliseconds: 400),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.accentColor.withValues(alpha: 0.1),
              AppColors.accentColor.withValues(alpha: 0.05),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.accentColor.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.accentColor.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_rounded,
                color: AppColors.accentColor,
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Important Notice',
                    style: AppTheme.textBodyLarge.copyWith(
                      color: AppColors.accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Do not disconnect your Halo during the update process. The device will automatically reconnect when complete.',
                    style: AppTheme.textBodyMedium.copyWith(
                      color: AppColors.textColorGrey,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Get estimated time remaining based on progress
  String _getEstimatedTime(double progress) {
    if (progress <= 0) {
      return 'Calculating...';
    }
    if (progress >= 1.0) {
      return 'Complete';
    }

    // Rough estimation: firmware update typically takes 2-5 minutes
    const estimatedTotalSeconds = 180; // 3 minutes average
    final remainingSeconds = (estimatedTotalSeconds * (1 - progress)).round();

    if (remainingSeconds > 60) {
      final minutes = (remainingSeconds / 60).ceil();
      return '~$minutes min remaining';
    } else if (remainingSeconds > 0) {
      return '~$remainingSeconds sec remaining';
    } else {
      return 'Almost done...';
    }
  }

  String _getStatusText(DeviceUpdateStatus status) {
    switch (status) {
      case DeviceUpdateStatus.unknown:
        return 'Unknown';
      case DeviceUpdateStatus.checking:
        return 'Checking';
      case DeviceUpdateStatus.upToDate:
        return 'Up to Date';
      case DeviceUpdateStatus.updateAvailable:
        return 'Update Available';
      case DeviceUpdateStatus.updating:
        return 'Updating';
      case DeviceUpdateStatus.error:
        return 'Error';
    }
  }
}
