import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/aec_bridge_service.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/voice/session/voice_session_behavior.dart';
import 'package:noa/services/voice_activity_service.dart';

final _log = Logger('ListeningVoiceSessionBehavior');

/// Shared overlay hooks for hybrid and full on-device listening modes.
///
/// Overlay enter freezes inference in software; overlay exit resumes to
/// capturing (wake-word) rather than conversing.
abstract class ListeningVoiceSessionBehavior extends VoiceSessionBehavior {
  const ListeningVoiceSessionBehavior(super.ref);

  @override
  Future<void> onOverlayEnter(LiveKitController lk) async {
    // Freeze VAD/WW inference without touching BLE. Buffers are cleared so
    // stale overlay audio doesn't flood the models on resume.
    try {
      ref.read(voiceActivityServiceProvider.notifier).suspendInference();
      _log.info('[${mode.name}] VAS inference suspended for overlay');
    } catch (e) {
      _log.warning('[${mode.name}] suspendInference for overlay failed: $e');
    }
  }

  @override
  Future<void> onOverlayExit(LiveKitController lk) async {
    // NOTE: resumeInference() semantics are owned by VAS; its own AOM listener
    // handles TTS-bias forceResetForOverlayEnd. Do not duplicate here.
    _log.info(
      '[${mode.name}] overlay exit — software resume (warm ANE preserved)',
    );

    if (ref.read(appOverlayManagerProvider)) {
      _log.info(
        '[${mode.name}] overlay exit — new overlay already active, skipping',
      );
      return;
    }

    lk.clearLc3Buffer();

    // Never ref.read(liveKitControllerProvider) — this Ref is LiveKit's own
    // (dependency != origin). cycleHaloMic / enterCapturingPhase no-op when
    // glassless / unbound.
    await lk.cycleHaloMicAfterOverlayExit();
    await lk.enterCapturingPhase();

    // Phone (glassless) path is handled inside VAS: ensureCapturingListening
    // routes device == null sessions through _ensureGlasslessListening.
    await ref
        .read(voiceActivityServiceProvider.notifier)
        .resumeListeningAfterOverlayExit();

    // Re-apply AEC after long overlays so the native session is never stale.
    await ref.read(aecBridgeServiceProvider.notifier).syncNativeMode();
  }
}
