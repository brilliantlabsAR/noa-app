import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/utils/connect_modal_display_policy.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/profile/widgets/settings_ai_models_download_section.dart';
import 'package:noa/features/profile/widgets/settings_ai_models_status_banner.dart';
import 'package:noa/features/profile/widgets/settings_connect_model_download_section.dart';
import 'package:noa/features/profile/widgets/settings_connect_model_load_section.dart';
import 'package:noa/features/profile/widgets/settings_connection_panel.dart';
import 'package:noa/features/profile/widgets/settings_glassless_connection_panel.dart';
import 'package:noa/features/bluetooth/widgets/connection_status_row.dart';
import 'package:noa/features/bluetooth/widgets/firmware_update_content.dart';
import 'package:noa/features/bluetooth/widgets/pairing_content.dart';
import 'package:noa/features/bluetooth/widgets/scanning_content.dart';
import 'package:noa/features/bluetooth/widgets/speaker_enrollment_content.dart';
import 'package:noa/features/bluetooth/widgets/upload_progress_content.dart';
import 'package:noa/features/bluetooth/widgets/version_check_content.dart';
import 'package:noa/services/bluetooth_forget_device.dart';
import 'package:noa/features/bluetooth/widgets/device_mode_segmented_control.dart';

/// Inline Bluetooth panel that mirrors the modal's content, but embeds
/// directly in a page (e.g., Settings). No overlay, no sheet — just the
/// dynamic content block.
class BluetoothInlinePanel extends ConsumerWidget {
  const BluetoothInlinePanel({super.key});

  void _startScanning(WidgetRef ref) {
    ref.read(micSessionFlowProvider.notifier).yieldToManual();
    ref.read(bluetoothControllerProvider.notifier).startScanning();
  }

  void _reconnectDevice(WidgetRef ref) {
    ref.read(micSessionFlowProvider.notifier).yieldToManual();
    ref.read(bluetoothControllerProvider.notifier).reconnectImmediately();
  }

  void _onVersionCheckComplete(
    WidgetRef ref, {
    bool needsFirmware = false,
    bool needsScripts = false,
  }) {
    if (needsFirmware || needsScripts) {
      return;
    }
    final device = ref.read(bluetoothControllerProvider).connectedDevice;
    advanceModalAfterDeviceSetupReady(
      btStatus: ref.read(bluetoothStatusProvider.notifier),
      promoteToFullyConnected: shouldPromoteModalToConnectedAfterDeviceSetup(
        connectedDevice: device,
        manuallyDisconnected: ref
            .read(liveKitControllerProvider)
            .manuallyDisconnected,
        roomStatus: ref.read(liveKitControllerProvider).roomStatus,
        voiceSessionMode: ref.read(liveKitControllerProvider).voiceSessionMode,
        registry: ref.read(modelRegistryProvider),
      ),
      isVasHaloDevice: device != null && VasCapability.isSupported(device),
    );
  }

  void _onProgressComplete(WidgetRef ref) {
    if (!ref.read(connectSessionSettledProvider)) {
      return;
    }
    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.connected);
  }

  Future<void> _forgetDevice(BuildContext context, WidgetRef ref) async {
    await confirmAndForgetPairedDevice(context, ref);
  }

  void _stopScanning(WidgetRef ref) {
    ref.read(bluetoothControllerProvider.notifier).stopScanning();
  }

  void _selectDevice(WidgetRef ref, BrilliantScannedDevice d) {
    ref.read(bluetoothControllerProvider.notifier).connect(d);
  }

  /// Connect-time model UI — status row for disconnect only, not the full Halo panel.
  Widget _connectModelContent({
    required BluetoothControllerState btState,
    required Widget modelSection,
    bool glasslessMode = false,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConnectionStatusRow(
            bluetoothState: btState.connectionState,
            useCompactStatusLabels: true,
            glasslessMode: glasslessMode,
            outlined: false,
          ),
          // Anchor for the first-run download-wait spotlight.
          Consumer(
            builder: (context, ref, child) => KeyedSubtree(
              key: ref.read(coachMarkKeysProvider).modelDownloadListKey,
              child: child!,
            ),
            child: modelSection,
          ),
        ],
      ),
    );
  }

  Widget _haloContent({
    required ModalDisplayState displayState,
    required BluetoothControllerState btState,
    required WidgetRef ref,
    required BuildContext context,
  }) {
    if (btState.connectionState == BluetoothConnectionState.connecting) {
      return PairingContent(bluetoothState: btState, onPairingComplete: () {});
    }

    switch (displayState) {
      case ModalDisplayState.idle:
      case ModalDisplayState.disconnected:
      case ModalDisplayState.offline:
        return SettingsConnectionPanel(
          bluetoothState: btState,
          onScanPressed: () => _startScanning(ref),
          onReconnectPressed: () => _reconnectDevice(ref),
          onForgetPressed: () => _forgetDevice(context, ref),
        );
      case ModalDisplayState.scanning:
        return ScanningContent(
          bluetoothState: btState,
          onDeviceSelected: (d) => _selectDevice(ref, d),
          onStopScanning: () => _stopScanning(ref),
        );
      case ModalDisplayState.connecting:
        return PairingContent(
          bluetoothState: btState,
          onPairingComplete: () {},
        );
      case ModalDisplayState.checking:
        return VersionCheckContent(
          bluetoothState: btState,
          onVersionCheckComplete:
              ({bool needsFirmware = false, bool needsScripts = false}) =>
                  _onVersionCheckComplete(
                    ref,
                    needsFirmware: needsFirmware,
                    needsScripts: needsScripts,
                  ),
        );
      case ModalDisplayState.updating:
        return FirmwareUpdateContent(
          bluetoothState: btState,
          onUpdateComplete: () => _onProgressComplete(ref),
          onUpdateError: (_) {},
        );
      case ModalDisplayState.scriptUploading:
        return UploadProgressContent(
          bluetoothState: btState,
          onUploadComplete: () => _onProgressComplete(ref),
        );
      case ModalDisplayState.speakerEnrollment:
        return KeyedSubtree(
          key: ref.read(coachMarkKeysProvider).speakerEnrollmentKey,
          child: SpeakerEnrollmentContent(
            bluetoothState: btState,
            onEnrollmentComplete: () => _onProgressComplete(ref),
          ),
        );
      case ModalDisplayState.aiModelLoading:
        // Fallback when visibility providers briefly lag. If voice is already
        // settled, do not reopen "Getting Voice AI Ready" (e.g. stale state
        // left after background vision warm).
        if (ref.read(connectSessionSettledProvider)) {
          return SettingsConnectionPanel(
            bluetoothState: btState,
            onScanPressed: () => _startScanning(ref),
            onReconnectPressed: () => _reconnectDevice(ref),
            onForgetPressed: () => _forgetDevice(context, ref),
          );
        }
        return _connectModelContent(
          btState: btState,
          glasslessMode: ref.read(glasslessModeNotifierProvider),
          modelSection: const SettingsConnectModelLoadSection(),
        );
      case ModalDisplayState.connected:
      case ModalDisplayState.error:
        return SettingsConnectionPanel(
          bluetoothState: btState,
          onScanPressed: () => _startScanning(ref),
          onReconnectPressed: () => _reconnectDevice(ref),
          onForgetPressed: () => _forgetDevice(context, ref),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayState = ref.watch(
      bluetoothStatusProvider.select((s) => s.displayState),
    );
    // Rebuild only on connect-UI fields; skip DFU/reconnect bookkeeping churn.
    ref.watch(
      bluetoothControllerProvider.select(
        (s) => (
          s.connectionState,
          s.pairedDeviceId,
          s.deviceName,
          s.errorMessage,
          s.discoveredDevices,
          s.isScanning,
          s.selectedDevice,
          s.uploadProgress,
          s.connectedDevice,
          s.firmwareUpdateProgress,
          s.currentFirmwarePhase,
        ),
      ),
    );
    final btState = ref.read(bluetoothControllerProvider);
    final glasslessEnabled = ref.watch(glasslessModeNotifierProvider);

    final showConnectDownload = ref.watch(
      settingsConnectDownloadSectionVisibleProvider,
    );
    final showConnectLoad = ref.watch(
      settingsConnectLoadSectionVisibleProvider,
    );
    final showPostSettleDownload = ref.watch(
      settingsModelDownloadSectionVisibleProvider,
    );

    final bool connectModelUiActive = showConnectDownload || showConnectLoad;
    final needsSpeakerEnrollmentUi =
        displayState == ModalDisplayState.speakerEnrollment;

    // Phone + Halo: download/load chrome replaces the connection panel while
    // session models fetch/warm; Phone returns to glassless panel after.
    // Firmware / Lua / pairing must keep their own screens.
    final Widget content;
    if (needsSpeakerEnrollmentUi) {
      content = KeyedSubtree(
        key: ref.read(coachMarkKeysProvider).speakerEnrollmentKey,
        child: SpeakerEnrollmentContent(
          bluetoothState: btState,
          onEnrollmentComplete: () => _onProgressComplete(ref),
        ),
      );
    } else if (!glasslessEnabled && isModalInDeviceConnectFlow(displayState)) {
      content = _haloContent(
        displayState: displayState,
        btState: btState,
        ref: ref,
        context: context,
      );
    } else if (showConnectDownload) {
      content = _connectModelContent(
        btState: btState,
        glasslessMode: glasslessEnabled,
        modelSection: const SettingsConnectModelDownloadSection(),
      );
    } else if (showConnectLoad) {
      content = _connectModelContent(
        btState: btState,
        glasslessMode: glasslessEnabled,
        modelSection: const SettingsConnectModelLoadSection(),
      );
    } else if (glasslessEnabled) {
      if (displayState == ModalDisplayState.speakerEnrollment) {
        content = KeyedSubtree(
          key: ref.read(coachMarkKeysProvider).speakerEnrollmentKey,
          child: SpeakerEnrollmentContent(
            bluetoothState: btState,
            onEnrollmentComplete: () => _onProgressComplete(ref),
          ),
        );
      } else {
        content = const SettingsGlasslessConnectionPanel();
      }
    } else {
      content = _haloContent(
        displayState: displayState,
        btState: btState,
        ref: ref,
        context: context,
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(0, 0, 0, 16),
      // Same as the other settings sections: no outline, a thin shadow.
      decoration: BoxDecoration(
        color: AppColors.retroGreenLight,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: DeviceModeSegmentedControl(compact: true, outlined: false),
          ),
          const SizedBox(height: 8),
          content,
          if (!connectModelUiActive && showPostSettleDownload)
            Padding(
              key: ref.read(coachMarkKeysProvider).aiModelsSectionKey,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: const SettingsAiModelsDownloadSection(),
            ),
          if (!connectModelUiActive)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SettingsAiModelsStatusBanner(),
            ),
        ],
      ),
    );
  }
}
