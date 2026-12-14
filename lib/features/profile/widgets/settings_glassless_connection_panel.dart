import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/features/bluetooth/widgets/connection_status_row.dart';
import 'package:noa/features/bluetooth/widgets/voice_session_status.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/features/onboarding/providers/coach_target_action_request_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/profile/widgets/settings_glassless_device_row.dart';
import 'package:noa/features/profile/widgets/settings_usage_breakdown.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/components/base_button.dart' as base;
import 'package:noa/widgets/local_notification_overlay.dart';

/// Glassless (Phone) connection block — same layout as [SettingsConnectionPanel].
class SettingsGlasslessConnectionPanel extends ConsumerWidget {
  const SettingsGlasslessConnectionPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bluetoothConnectionState = ref.watch(
      bluetoothControllerProvider.select((s) => s.connectionState),
    );
    final liveKitStatus = ref.watch(liveKitRoomStatusProvider);
    final noaReadiness = ref.watch(noaSessionReadinessProvider);
    final phase = ref.watch(conversationCoordinatorProvider);
    final agentSpeaking = ref.watch(agentSpeakingProvider);
    final toolActivityLabel = ref.watch(agentToolActivityProvider);
    final isNoteTakingActive = ref.watch(isNoteTakingActiveProvider);
    final theme = Theme.of(context);

    final isStarting =
        noaReadiness.isStarting ||
        liveKitStatus == RoomConnectionStatus.connecting ||
        liveKitStatus == RoomConnectionStatus.preparing ||
        liveKitStatus == RoomConnectionStatus.reconnecting;
    final isSessionActive =
        noaReadiness.isSessionReady &&
        !noaReadiness.isStarting &&
        liveKitStatus == RoomConnectionStatus.connected;

    final VoiceSessionVisual voiceStatus;
    VoiceSessionAction? voiceAction;
    if (isSessionActive) {
      voiceStatus = voiceSessionVisualFor(
        phase: phase,
        agentSpeaking: agentSpeaking,
        toolActivityLabel: toolActivityLabel,
        isNoteTakingActive: isNoteTakingActive,
      );
      // Phone mode: same play/stop semantics as Halo; conversing ends via
      // the LiveKit toggle the home mic tap uses.
      voiceAction = voiceSessionActionFor(
        phase: phase,
        agentSpeaking: agentSpeaking,
        isNoteTakingActive: isNoteTakingActive,
        onStartCapture: () => unawaited(
          ref
              .read(voiceActivityServiceProvider.notifier)
              .startNoteTakingFromButton(reason: 'settings_play_phone'),
        ),
        onStopCapture: () => unawaited(
          ref
              .read(voiceActivityServiceProvider.notifier)
              .finishNoteTakingFromButton(),
        ),
        onEndConversation: () => unawaited(
          ref.read(liveKitControllerProvider.notifier).toggleConversing(),
        ),
      );
    } else if (isStarting) {
      voiceStatus = (
        label: 'Starting…',
        icon: Icons.hourglass_top_rounded,
        color: Colors.orange,
      );
    } else {
      voiceStatus = voiceSessionVisualFor(
        phase: phase,
        agentSpeaking: agentSpeaking,
        isSessionOffline: true,
      );
    }

    final showStartButton =
        liveKitStatus == RoomConnectionStatus.disconnected ||
        liveKitStatus == RoomConnectionStatus.failed ||
        liveKitStatus == RoomConnectionStatus.noInternet;
    // The tutorial spotlight's tap on this button presses it (one tap, not
    // two: the coach overlay would otherwise swallow the first).
    ref.listen<int>(phoneStartVoiceRequestProvider, (previous, next) {
      if (previous != next && showStartButton && !isStarting) {
        _startVoiceSession(ref);
      }
    });

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SettingsGlasslessDeviceRow(),
          const SizedBox(height: 10),
          ConnectionStatusRow(
            bluetoothState: bluetoothConnectionState,
            useCompactStatusLabels: true,
            glasslessMode: true,
            outlined: false,
          ),
          const SizedBox(height: 10),
          VoiceSessionStatusBanner(status: voiceStatus, action: voiceAction),
          const SizedBox(height: 10),
          const SettingsUsageGauge(),
          if (showStartButton || isStarting) ...[
            const SizedBox(height: 14),
            SizedBox(
              key: ref.watch(coachMarkKeysProvider).startVoiceSessionKey,
              width: double.infinity,
              child: base.BaseButton(
                text: isStarting ? 'Starting…' : 'Start Voice Session',
                icon: isStarting ? Icons.hourglass_top : Icons.mic,
                // While starting, a tap says so instead of doing nothing.
                onPressed: isStarting
                    ? () => LocalNotification.showInfo(
                        'Still starting — loading voice models…',
                      )
                    : () => _startVoiceSession(ref),
                primaryColor: AppColors.primaryColor,
                width: double.infinity,
                height: 50,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Using your phone microphone. Halo stays offline in Phone mode — switch to Halo above when ready.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              fontSize: 11,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  void _startVoiceSession(WidgetRef ref) {
    // Manual Start Voice wins over any in-flight mic connect wait.
    ref.read(micSessionFlowProvider.notifier).yieldToManual();
    final isConnected = ref.read(isConnectedProvider);
    if (!isConnected) {
      LocalNotification.showWarning('Please enable internet connection');
      return;
    }
    unawaited(_startVoiceSessionAsync(ref));
  }

  Future<void> _startVoiceSessionAsync(WidgetRef ref) async {
    final lk = ref.read(liveKitControllerProvider.notifier);
    await lk.ensureReadyForGlasslessInit();
    await lk.initializeGlassless();
  }
}
