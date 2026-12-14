import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/features/bluetooth/widgets/connection_status_row.dart';
import 'package:noa/features/bluetooth/widgets/voice_session_status.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/profile/widgets/settings_connected_device_row.dart';
import 'package:noa/features/profile/widgets/settings_usage_breakdown.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/components/base_button.dart' as base;
import 'package:noa/features/profile/widgets/halo_battery_gauge.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Compact Halo connection block for [SettingsPage] (not the full pairing modal UI).
class SettingsConnectionPanel extends ConsumerWidget {
  const SettingsConnectionPanel({
    super.key,
    required this.bluetoothState,
    required this.onScanPressed,
    required this.onReconnectPressed,
    required this.onForgetPressed,
  });

  final BluetoothControllerState bluetoothState;
  final VoidCallback onScanPressed;
  final VoidCallback onReconnectPressed;
  final VoidCallback onForgetPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoReconnectEnabled = ref.watch(
      bluetoothStatusProvider.select((s) => s.autoReconnectEnabled),
    );
    final modalNotifier = ref.read(bluetoothStatusProvider.notifier);
    final hasSavedDevice = bluetoothState.pairedDeviceId.isNotEmpty;
    final deviceName = bluetoothState.deviceName.isNotEmpty
        ? bluetoothState.deviceName
        : null;
    final showReconnectButton =
        hasSavedDevice &&
        bluetoothState.connectionState != BluetoothConnectionState.connected &&
        bluetoothState.connectionState != BluetoothConnectionState.connecting &&
        bluetoothState.connectionState != BluetoothConnectionState.checking &&
        bluetoothState.connectionState !=
            BluetoothConnectionState.firmwareUpdating &&
        bluetoothState.connectionState != BluetoothConnectionState.uploading;
    final isConnected =
        bluetoothState.connectionState == BluetoothConnectionState.connected;
    final batteryPercent = ref.watch(
      deviceControllerProvider.select((s) => s.batteryPercent),
    );
    final isCharging = ref.watch(
      deviceControllerProvider.select((s) => s.isCharging),
    );
    final noaReadiness = ref.watch(noaSessionReadinessProvider);
    final phase = ref.watch(conversationCoordinatorProvider);
    final agentSpeaking = ref.watch(agentSpeakingProvider);
    final toolActivityLabel = ref.watch(agentToolActivityProvider);
    final liveKitStatus = ref.watch(liveKitRoomStatusProvider);
    final theme = Theme.of(context);
    final coachKeys = ref.watch(coachMarkKeysProvider);
    final showVoiceStatus =
        isConnected &&
        noaReadiness.isSessionReady &&
        !noaReadiness.isStarting &&
        liveKitStatus == RoomConnectionStatus.connected;
    final isNoteTakingActive = ref.watch(isNoteTakingActiveProvider);
    final voiceStatus = showVoiceStatus
        ? voiceSessionVisualFor(
            phase: phase,
            agentSpeaking: agentSpeaking,
            toolActivityLabel: toolActivityLabel,
            isNoteTakingActive: isNoteTakingActive,
          )
        : null;
    // Play → note (same as a Halo click while idle). Stop → end the note
    // (→ idle) or end the conversation (UI toggle → idle capturing).
    final voiceAction = showVoiceStatus
        ? voiceSessionActionFor(
            phase: phase,
            agentSpeaking: agentSpeaking,
            isNoteTakingActive: isNoteTakingActive,
            onStartCapture: () => unawaited(
              ref
                  .read(voiceActivityServiceProvider.notifier)
                  .startNoteTakingFromButton(reason: 'settings_play'),
            ),
            onStopCapture: () => unawaited(
              ref
                  .read(voiceActivityServiceProvider.notifier)
                  .finishNoteTakingFromButton(),
            ),
            onEndConversation: () => unawaited(
              ref
                  .read(deviceControllerProvider.notifier)
                  .toggleAssistantAudioFromUi(),
            ),
          )
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (deviceName != null) ...[
            SettingsConnectedDeviceRow(deviceName: deviceName),
            const SizedBox(height: 10),
          ],
          ConnectionStatusRow(
            bluetoothState: bluetoothState.connectionState,
            useCompactStatusLabels: true,
            outlined: false,
          ),
          if (voiceStatus != null) ...[
            const SizedBox(height: 10),
            VoiceSessionStatusBanner(status: voiceStatus, action: voiceAction),
          ],
          const SizedBox(height: 10),
          const SettingsUsageGauge(),
          if (isConnected) ...[
            const SizedBox(height: 10),
            HaloBatteryGauge(
              percent: batteryPercent,
              isCharging: isCharging,
              outlined: false,
            ),
          ],
          if (bluetoothState.errorMessage != null &&
              bluetoothState.errorMessage!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              bluetoothState.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                height: 1.3,
              ),
            ),
            if (BluetoothConstants.isBluetoothPermissionMessage(
              bluetoothState.errorMessage!,
            )) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: base.BaseButton(
                  text: 'Open Settings',
                  icon: Icons.settings,
                  onPressed: () => openAppSettings(),
                  primaryColor: AppColors.primaryColor,
                  width: double.infinity,
                  height: 44,
                ),
              ),
            ],
          ],
          const SizedBox(height: 14),
          if (showReconnectButton) ...[
            SizedBox(
              width: double.infinity,
              child: base.BaseButton(
                text: 'Reconnect',
                icon: Icons.refresh,
                onPressed: onReconnectPressed,
                primaryColor: AppColors.primaryColor,
                width: double.infinity,
                height: 50,
              ),
            ),
            const SizedBox(height: 12),
          ],
          KeyedSubtree(
            key: coachKeys.scanButtonKey,
            child: SizedBox(
              width: double.infinity,
              child: base.BaseButton(
                text: hasSavedDevice
                    ? 'Scan for New Device'
                    : 'Scan for Devices',
                icon: Icons.bluetooth_searching,
                onPressed: onScanPressed,
                primaryColor: hasSavedDevice
                    ? Colors.blue[600]!
                    : AppColors.primaryColor,
                width: double.infinity,
                height: hasSavedDevice ? 40 : 50,
              ),
            ),
          ),
          if (hasSavedDevice) ...[
            const SizedBox(height: 12),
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
          const SizedBox(height: 6),
          Divider(
            height: 1,
            thickness: 0.5,
            color: theme.dividerColor.withValues(alpha: 0.5),
          ),
          SharedWidgetTheme.listTileSurface(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
              title: Text(
                'Auto-reconnect',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                'Reconnect to this Halo when the app opens',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  fontSize: 11,
                ),
              ),
              value: autoReconnectEnabled,
              onChanged: (_) => modalNotifier.toggleAutoReconnect(),
              activeThumbColor: AppColors.primaryColor,
            ),
          ),
        ],
      ),
    );
  }
}
