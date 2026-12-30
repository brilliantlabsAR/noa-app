import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/audio_rms.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/core/utils/quota_display.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/utils/subscription_access.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/ai_models/services/smart_turn_detector.dart';
import 'package:noa/features/ai_models/services/smart_turn_policy.dart';
import 'package:noa/features/ai_models/services/turn_patience.dart';
import 'package:noa/features/audio/lc3/lc3_decoder_provider.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/features/speaker_segmentation/providers/speaker_lab_trace_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/aec_bridge_service.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/game/npc_challenge_activity_reporter.dart';
import 'package:noa/services/mic_muting_service.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/standby_wake_recorder.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/vas_mic_pipeline_monitor.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/vlm_capturing_idle_policy.dart';
import 'package:noa/services/voice/adaptive_rms_step_gate.dart';
import 'package:noa/services/voice/notes/cloud_note_live.dart';
import 'package:noa/services/voice/captured_speech_publisher.dart';
import 'package:noa/services/voice/duck_controller.dart';
import 'package:noa/services/voice/form_reply_speech_provider.dart';
import 'package:noa/services/voice/glassless_mic_focus_policy.dart';
import 'package:noa/services/voice/barge_onset_trace.dart';
import 'package:noa/services/voice/barge_rejected_carry.dart';
import 'package:noa/services/voice/hybrid_barge_uplink_seed.dart';
import 'package:noa/services/voice/hybrid_manual_turn_authority.dart';
import 'package:noa/services/voice/hybrid_transcript_stale_eot.dart';
import 'package:noa/services/voice/hybrid_uplink_catchup.dart';
import 'package:noa/services/voice/local_turn_eot_fallback.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice/pause_resume_turn_split.dart';
import 'package:noa/services/voice/post_commit_carry.dart';
import 'package:noa/services/voice/post_tts_echo_gate.dart';
import 'package:noa/services/voice/smart_turn_local_endpointing.dart';
import 'package:noa/services/voice/vas/vas_public_state.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'package:noa/services/voice/vas/vas_public_state.dart';

part 'voice/vas/vas_state_mixin.dart';
part 'voice/vas/vas_operations_mixin.dart';
part 'voice/vas/vas_audio_ingress_mixin.dart';
part 'voice/vas/vas_vad_mixin.dart';
part 'voice/vas/vas_smart_turn_mixin.dart';
part 'voice/vas/vas_hybrid_turn_mixin.dart';
part 'voice/vas/vas_speaker_verify_mixin.dart';
part 'voice/vas/vas_barge_in_mixin.dart';
part 'voice/vas/vas_barge_confirm_mixin.dart';
part 'voice/vas/vas_transitions_mixin.dart';
part 'voice/vas/vas_halo_session_mixin.dart';
part 'voice/vas/vas_standby_mixin.dart';
part 'voice/vas/vas_glassless_mixin.dart';
part 'voice/vas/vas_note_taking_mixin.dart';
part 'voice/vas/vas_form_fill_mixin.dart';
part 'voice_activity_service.g.dart';

// ──────────────────────────────────────────────────────────────────────────────
// Public state
// ──────────────────────────────────────────────────────────────────────────────

/// On-device VAD + Wake Word service integrated into the LiveKit session.
///
/// While agent audio is playing and real-time interruption (barge-in) is
/// disabled, or while inference is suspended for on-device TTS, mic chunks
/// still update STT / [_recentAudio] but Silero VAD and wake-word are not run
/// ([_shouldSkipVadWwInfer]) to save NPU time and heat.
///
/// Wake-word infer runs only after VAD opens the gate ([_speechOnsetConfirmed]
/// in listening, or barge-in during agent speech). The WW buffer is not fed before
/// that gate opens. Standby wake uses the same path once LC3 decode resumes:
/// LC3 → decode → [_ingestMicPcm] → VAD → (on speech) → WW.
///
/// ### State machine
/// ```
/// [listening]    → VAD onset + wake word → [conversing]
///                  (calls toggleConversing: capturing → conversing)
///
/// [conversing]   → VAD runs only during ConversationPhase.postResponse
///                  (ConversationCoordinator owns all silence timers)
///
/// [conversing]   → coordinator timedOut → [listening]
///                  (calls toggleConversing: conversing → capturing)
/// ```

@Riverpod(keepAlive: true)
class VoiceActivityService extends _$VoiceActivityService
    with
        VasStateMixin,
        VasOperationsMixin,
        _VasAudioIngressMixin,
        _VasVadMixin,
        _VasSmartTurnMixin,
        _VasHybridTurnMixin,
        _VasSpeakerVerifyMixin,
        _VasBargeInMixin,
        _VasBargeConfirmMixin,
        _VasTransitionsMixin,
        VasFormFillMixin,
        VasNoteTakingMixin,
        VasGlasslessMixin,
        VasStandbyMixin,
        VasHaloSessionMixin {
  /// Riverpod requires [build] on the annotated class (not only on mixins).
  @override
  VoiceActivityState build() => buildVoiceActivityState();

  /// Convert Halo 16kHz 16-bit signed LE PCM → float [-1, +1].
  static List<double> pcm16ToFloat(Uint8List bytes) {
    final sampleCount = bytes.lengthInBytes ~/ 2;
    if (sampleCount == 0) {
      return const [];
    }
    final view = ByteData.sublistView(bytes, 0, sampleCount * 2);
    final samples = List<double>.filled(sampleCount, 0.0);
    for (int i = 0; i < sampleCount; i++) {
      samples[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return samples;
  }
}
