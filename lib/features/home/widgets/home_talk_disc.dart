import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/features/home/services/mic_session_orchestrator.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';

/// Talk To Noa's voice state, shared by the Home dock's 👋 and the text bar's
/// disc so both always show the same thing.
typedef HomeVoiceState = ({bool conversing, bool connecting, bool error});

/// [enabled] false (forms, MiniApps search): nothing watched, all false.
HomeVoiceState watchHomeVoice(WidgetRef ref, {bool enabled = true}) {
  if (!enabled) {
    return (conversing: false, connecting: false, error: false);
  }
  // Same rule as the Settings stop button: a turn still open (thinking,
  // replying, follow-up window) counts as conversing even when the frame
  // already sits in capturing — otherwise the disc shows a mic while
  // Settings shows stop, and the tap starts a new turn instead of ending.
  final frameConversing = ref.watch(
    liveKitControllerProvider.select(
      (s) => s.sessionPhase == SessionPhase.conversing,
    ),
  );
  final turnOpen = ref.watch(
    conversationCoordinatorProvider.select(
      (p) => p != ConversationPhase.idle && p != ConversationPhase.timedOut,
    ),
  );
  final agentSpeaking = ref.watch(agentSpeakingProvider);
  final micPhase = ref.watch(micSessionFlowProvider);
  return (
    conversing: frameConversing || turnOpen || agentSpeaking,
    connecting: micPhase == MicSessionPhase.connecting,
    error: micPhase == MicSessionPhase.error,
  );
}

/// Starts or stops Talk To Noa (same as the Halo button).
void tapHomeVoice(BuildContext context, WidgetRef ref) {
  FocusScope.of(context).unfocus();
  unawaited(ref.read(micSessionOrchestratorProvider).handleMicTap());
}
