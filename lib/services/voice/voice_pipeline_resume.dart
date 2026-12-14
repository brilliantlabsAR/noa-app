import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/mic_muting_service.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

final _log = Logger('VoicePipelineResume');

/// Single production entry-point for resuming the NOA voice pipeline after
/// **any** overlay exit (Encounter complete/close/X, Genesis dismiss, MiniApp
/// complete/stop, universal overlay dispose).
///
/// Sequence (immediate — never blocked on mini-app TTS drains or model waits):
/// 1. Force-open BOTH mic gates ([MicMutingService.forceOpenForVoiceResume])
///    — clears the overlay gate, cancels the 1 s phone-speaker tail, and
///    opens a stuck agent-speaking gate so [MicMutingService.isMuted] can
///    never stay `true` when the user needs the mic.
/// 2. Reset agent-speaking display state + drop stale buffered uplink PCM.
/// 3. Mode-routed pipeline resume via `VoiceSessionBehavior.onOverlayExit`
///    (50 ms back-to-back debounce + connection guards live inside
///    [LiveKitController.resumeNoaPipelineAfterOverlay]).
/// 4. Arm the 2 s mic watchdog — recovers a stuck `_inferSuspended` or mic
///    gate if any race slips through.
///
/// Called from the [LiveKitController] `appOverlayManagerProvider` listener.
/// **Not** for BLE-drop teardown (`_resetOverlayStates`) — that path is a
/// disconnect cleanup, not a voice resume.
Future<void> resumeNoaVoiceAfterOverlay(
  Ref ref, {
  String reason = 'overlay_exit',
}) async {
  _log.info('[RESUME] NOA voice resume after overlay ($reason)');

  // container.read: called from LiveKitController's overlay listener with
  // LiveKit's own Ref — ref.read(liveKitControllerProvider*) self-depends.
  final micMuting = ref.container.read(micMutingServiceProvider.notifier);
  micMuting.forceOpenForVoiceResume(reason: reason);

  ref.container
      .read(conversationCoordinatorProvider.notifier)
      .clearStaleAgentSpeaking();
  final lk = ref.container.read(liveKitControllerProvider.notifier);
  lk.resetAgentSpeakingGate();
  lk.clearAudioBuffer();

  ref.container
      .read(voiceActivityServiceProvider.notifier)
      .armPostOverlayMicWatchdog();

  await lk.resumeNoaPipelineAfterOverlay();
}
