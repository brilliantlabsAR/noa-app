import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_ui.dart';

/// Lua script upload progress — stable layout matching setup / firmware UI.
class UploadProgressContent extends ConsumerWidget {
  final BluetoothControllerState bluetoothState;
  final VoidCallback onUploadComplete;

  const UploadProgressContent({
    super.key,
    required this.bluetoothState,
    required this.onUploadComplete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<BluetoothControllerState>(bluetoothControllerProvider, (
      previous,
      next,
    ) {
      if (previous == null) {
        return;
      }
      if (next.connectionState != BluetoothConnectionState.connected) {
        return;
      }

      final hadExplicitUploadingTransition =
          previous.connectionState == BluetoothConnectionState.uploading;
      final fellThroughWithoutUploadingState =
          next.uploadProgress >= 1.0 && previous.uploadProgress >= 1.0;

      if (!hadExplicitUploadingTransition &&
          !fellThroughWithoutUploadingState) {
        return;
      }

      final device = next.connectedDevice;
      if (device != null && VasCapability.isSupported(device)) {
        return;
      }

      Future.delayed(const Duration(milliseconds: 500), () {
        onUploadComplete();
      });
    });

    ref.watch(
      deviceControllerProvider.select(
        (s) => (
          s.firmwareStatus,
          s.scriptStatus,
          s.lastError,
          s.isLuaRunning,
          s.device,
          s.currentFirmwareVersion,
          s.scriptProgress,
          s.currentUploadingScript,
        ),
      ),
    );
    final deviceState = ref.read(deviceControllerProvider);
    final uploadProgress = bluetoothState.uploadProgress;
    final progress = HaloSetupUi.overallProgress(
      deviceState,
      uploadProgress: uploadProgress,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      child: HaloSetupProgressPanel(
        title: HaloSetupUi.setupTitle,
        subtitle: HaloSetupUi.subtitleFor(deviceState),
        steps: HaloSetupUi.stepsFor(deviceState),
        progress: progress,
        progressLabel: HaloSetupUi.progressLabelFor(deviceState),
        showActivity: HaloSetupUi.isSetupBusy(deviceState),
        activityStyle: HaloSetupActivityStyle.upload,
        reserveFooterSlot:
            deviceState.scriptStatus == ScriptUploadStatus.uploading,
        footer: deviceState.scriptStatus == ScriptUploadStatus.uploading
            ? _buildKeepCloseHint(context)
            : null,
      ),
    );
  }

  Widget _buildKeepCloseHint(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest
              .withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline
                .withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline,
              size: 18,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.6),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Keep your Halo nearby until the upload finishes.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  height: 1.3,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
