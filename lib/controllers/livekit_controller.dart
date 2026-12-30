import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brilliant_ble/brilliant_connection_state.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show Helper;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/services/voice_models_storage_gate.dart';
import 'package:noa/services/voice/low_power_voice_hold.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/ble_connection_sound_service.dart';
import 'package:noa/controllers/livekit/agent_image_presenter.dart';
import 'package:noa/controllers/livekit/livekit_agent_identity.dart';
import 'package:noa/controllers/livekit/cloud_user_bubble_assembler.dart';
import 'package:noa/controllers/livekit/livekit_agent_tts_streamer.dart';
import 'package:noa/controllers/livekit/livekit_rejoin_policy.dart';
import 'package:noa/controllers/livekit/pending_chat_resend.dart';
import 'package:noa/controllers/livekit/vas_transcription_stream_adapter.dart';
import 'package:noa/controllers/livekit_tools_controller.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/livekit_repository.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/livekit_agent_constants.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart'
    show PhoneMicService, glasslessModeNotifierProvider;
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/utils/audio_focus_recovery.dart';
import 'package:noa/core/utils/audio_resampler.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/core/utils/image_scene_gate_capability.dart';
import 'package:noa/core/utils/ios_audio_session.dart';
import 'package:noa/core/utils/livekit_assistant_error.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';
import 'package:noa/core/utils/livekit_token.dart';
import 'package:noa/core/utils/location_consent.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/phone_call_audio_gate.dart';
import 'package:noa/core/utils/quota_display.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/core/utils/subscription_access.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/ai_models/services/smart_turn_detector.dart';
import 'package:noa/features/audio/lc3/lc3_decoder_provider.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/chat/models/chat_message.dart' as overlaychat;
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/cloud_ai_consent/providers/cloud_ai_consent_provider.dart';
import 'package:noa/features/chat/providers/user_send_status_provider.dart';
import 'package:noa/features/chat/providers/transcription_providers.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/notifications/services/local_notification_service.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/features/programs/providers/program_index_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/models/transcription_log.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/aec_bridge_service.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/audio_management_service.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/listening_cue_sound_service.dart';
import 'package:noa/services/mic_muting_service.dart';
import 'package:noa/services/noa_api.dart' show ConnectionDetails;
import 'package:noa/services/profile/profile_prefs_sync.dart';
import 'package:noa/services/session_teardown_coordinator.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/vas_mic_pipeline_monitor.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/voice/cloud_rms_barge_gate.dart';
import 'package:noa/services/voice/captured_speech_publisher.dart';
import 'package:noa/services/voice/notes/cloud_note_lines.dart';
import 'package:noa/services/voice/notes/cloud_note_live.dart';
import 'package:noa/services/voice/conversation_captions.dart';
import 'package:noa/services/voice/capturing_audio_uplink_policy.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice/notes/glinerel_conversation_wire.dart';
import 'package:noa/services/voice/notes/glinerel_conversing_probe.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/glassless_session_identity.dart';
import 'package:noa/services/voice/halo_mic_session_arm.dart';
import 'package:noa/services/voice/hybrid_agent_tts_echo_gate.dart';
import 'package:noa/services/voice/hybrid_manual_turn_authority.dart';
import 'package:noa/services/voice/hybrid_uplink_catchup.dart';
import 'package:noa/services/voice/image_captioning_rpc_policy.dart';
import 'package:noa/services/voice/pending_reply_audio_primer.dart';
import 'package:noa/services/voice/session/voice_session_behavior.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';
import 'package:noa/services/voice/voice_pipeline_resume.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:noa/services/halo_wake_fault.dart';

part 'livekit/livekit_audio_handler.dart';
part 'livekit/livekit_chat_handler.dart';
// ── Part files (same Dart library — share all private symbols) ────────────────
part 'livekit/livekit_config.dart';
part 'livekit/livekit_error_handler.dart';
part 'livekit/livekit_glassless_handler.dart';
part 'livekit/livekit_location_handler.dart';
part 'livekit/livekit_photo_handler.dart';
part 'livekit/livekit_room_manager.dart';
part 'livekit/livekit_transcription_handler.dart';
part 'livekit_controller.freezed.dart';
part 'livekit_controller.g.dart';

final _log = Logger('LiveKitController');

// =============================================================================
// Freezed models
// =============================================================================

@freezed
sealed class AgentParticipant with _$AgentParticipant {
  const factory AgentParticipant({
    required String identity,
    RemoteParticipant? participant,
    RemoteTrackPublication<RemoteTrack>? audioPublication,
    @Default(false) bool isSubscribed,
  }) = _AgentParticipant;
}

// LiveKit State - manages all LiveKit/Room operations
@freezed
sealed class LiveKitState with _$LiveKitState {
  const factory LiveKitState({
    @Default(RoomConnectionStatus.disconnected) RoomConnectionStatus roomStatus,
    @Default(SessionPhase.disconnected) SessionPhase sessionPhase,
    ConnectionDetails? connectionDetails,
    AgentParticipant? agent,
    @Default(false) bool isCaptureSessionActive,
    @Default(false) bool isMicUplinkActive,
    @Default(false) bool isPhotoTimerRunning,
    @Default(false) bool isTranscriptionEnabled,
    @Default(0) int audioBytesSent,
    @Default(0) int imageBytesSent,
    DateTime? streamStartTime,
    String? lastError,
    @Default(true) bool photosEnabled,
    BrilliantDevice? device,
    @Default(false) bool isInitialStartup,
    @Default(false) bool manuallyDisconnected,
    @Default(0) int consecutiveFailures,
    DateTime? lastFailureTime,

    /// Resolved once at session join / device bind — single source of truth
    /// for pipeline routing (see [VoiceSessionMode.resolve]).
    @Default(VoiceSessionMode.hybridListening)
    VoiceSessionMode voiceSessionMode,
  }) = _LiveKitState;
}

// =============================================================================
// Controller — orchestrator: fields, build(), public API, and dispose.
// Private logic is split across the mixin part files in livekit/.
// =============================================================================

@Riverpod(keepAlive: true)
class LiveKitController extends _$LiveKitController
    with
        _LiveKitRoomManager,
        _LiveKitAudioHandler,
        _LiveKitChatHandler,
        _LiveKitPhotoHandler,
        _LiveKitTranscriptionHandler,
        _LiveKitErrorHandler,
        _LiveKitGlasslessHandler,
        _LiveKitLocationHandler {
  // ── Fields (shared across all mixins via same-library part files) ──────────
  StreamSubscription? _dataResponseStream;

  /// Strategy bound once at session join (`_bindDeviceForSession` /
  /// `initializeGlassless`). Read through [_sessionBehavior] only.
  @override
  VoiceSessionBehavior? _boundSessionBehavior;
  @override
  bool _captureStopped = false;

  /// Halo charging-hold: LiveKit room is down (or room-only) until unplug/button.
  /// Must not set [LiveKitState.manuallyDisconnected] — that blocks auto-rejoin.
  @override
  bool _liveKitPausedForCharging = false;
  @override
  bool _chargingRoomRejoinInFlight = false;

  @override
  late UserPrefs _userPrefs;

  /// Set when agent/language/voice prefs change during an active turn; cleared
  /// after [_executeProfilePrefsReconnect] runs once the session is idle.
  bool _pendingProfilePrefsReconnect = false;

  /// Coalesces deferred reconnect checks into a single microtask per frame.
  bool _profilePrefsReconnectCheckScheduled = false;

  /// Serializes profile-prefs / BYOK reconnects so overlapping calls cannot
  /// tear down a join mid-flight and leave [roomStatus] stuck on Starting….
  Future<void>? _profilePrefsReconnectInFlight;

  /// Coalesces post-enroll pipeline waits so TTS cold-compile cannot stack
  /// dozens of deferred capture resumes.
  bool _enrollCapturePipelineWaitArmed = false;

  // ── Room accessor (for migration compatibility) ────────────────────────────
  Room? get room => _room;

  /// Trigger an immediate one-off photo capture and send it to the LiveKit room
  /// via the existing [_LiveKitPhotoHandler] pipeline.
  ///
  /// Returns null once the JPEG has arrived from the device, otherwise why
  /// there is no photo (no camera, capture blocked, or nothing within
  /// [LiveKitConfig.photoRpcTimeout]). A capture that timed out keeps running
  /// and still uploads if its JPEG lands later.
  Future<String?> requestPhotoNow() async {
    final device = state.device;
    if (device == null) {
      return 'no Halo camera in this session';
    }
    final requestedAt = DateTime.now();
    try {
      await _shootPhotoRespectingStandby(
        device,
        force: true,
        allowDuringVoiceHold: true,
      ).timeout(LiveKitConfig.photoRpcTimeout);
    } on TimeoutException {
      return 'no photo from the glasses within '
          '${LiveKitConfig.photoRpcTimeout.inSeconds}s';
    }
    final receivedAt = _lastJpegReceivedAt;
    if (receivedAt == null || receivedAt.isBefore(requestedAt)) {
      return 'capture did not run '
          '(${_lastPhotoDeferReason ?? 'no JPEG received'})';
    }
    return null;
  }

  /// Suspends VAD + WakeWord inference during synchronous voice-model load on
  /// the NPU. Not used by [VisionLanguageService] — VLM runs in parallel.
  void suspendVadInference() {
    if (!VasCapability.isSupported()) {
      return;
    }
    try {
      ref.read(voiceActivityServiceProvider.notifier).suspendInference();
    } catch (e) {
      _log.warning('[LK] suspendVadInference failed: $e');
    }
  }

  /// Resumes VAD + WakeWord inference after a suspend window.
  /// See [suspendVadInference] for usage notes.
  void resumeVadInference({
    bool preserveRecentAudio = false,
    bool preserveWwBuffer = false,
  }) {
    if (!VasCapability.isSupported()) {
      return;
    }
    try {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .resumeInference(
            preserveRecentAudio: preserveRecentAudio,
            preserveWwBuffer: preserveWwBuffer,
          );
    } catch (e) {
      _log.warning('[LK] resumeVadInference failed: $e');
    }
  }

  /// Sends a text payload on a LiveKit text-stream topic.
  ///
  /// Used by [ImageSceneGateService] to forward VLM captions (and optional
  /// embeddings) to Narrative. The agent registers a text-stream handler on the
  /// topic and reads the payload whole via `read_all()`, so the message is
  /// delivered all-at-once rather than as an incremental byte stream.
  /// False (not connected, or the send threw) means the payload did not go
  /// out; callers that must not lose it queue and retry after the next join.
  Future<bool> sendTextStream({
    required String topic,
    required String text,
  }) async {
    final room = _room;
    if (room == null ||
        room.connectionState != ConnectionState.connected ||
        room.localParticipant == null) {
      _log.warning('[LK] sendTextStream: not connected — topic=$topic');
      return false;
    }
    try {
      await room.localParticipant!.sendText(
        text,
        options: SendTextOptions(topic: topic, compress: false),
      );
      return true;
    } catch (e) {
      _log.warning('[LK] sendTextStream error (topic=$topic): $e');
      return false;
    }
  }

  /// Dev Tools GLiNEREL mode changed: tells the agent at once whether this
  /// phone sends `user_nlp` batches (set at join otherwise). Phones that never
  /// sent "true" send nothing.
  void syncGlinerelBatchAttribute() {
    final room = _room;
    final participant = room?.localParticipant;
    if (room == null ||
        room.connectionState != ConnectionState.connected ||
        participant == null) {
      return;
    }
    final batching = _glinerelBatching;
    if (!batching && !_glinerelBatchSent) {
      return;
    }
    _glinerelBatchSent = batching;
    unawaited(
      participant
          .setAttributes({
            GlinerelConversationWire.batchParticipantAttribute: batching
                ? 'true'
                : 'false',
          })
          .catchError((Object e) {
            _log.warning('[NLP_CONV] nlp_batch attribute not set: $e');
          }),
    );
  }

  // ===========================================================================
  // build
  // ===========================================================================

  @override
  LiveKitState build() {
    _userPrefs = UserPrefs();

    ref.onDispose(_dispose);

    // Phone notification / call focus loss → resume WebRTC / Halo playout.
    AudioFocusRecovery.liveKitRecoverHook = recoverAfterAudioFocusInterruption;
    AudioFocusRecovery.onMediaFocusLost = _onMediaFocusLost;
    PhoneCallAudioGate.onCallBegan = _onPhoneCallBegan;
    PhoneCallAudioGate.onCallEnded = _onPhoneCallEnded;
    ref.onDispose(() {
      if (identical(
        AudioFocusRecovery.liveKitRecoverHook,
        recoverAfterAudioFocusInterruption,
      )) {
        AudioFocusRecovery.liveKitRecoverHook = null;
      }
      if (identical(AudioFocusRecovery.onMediaFocusLost, _onMediaFocusLost)) {
        AudioFocusRecovery.onMediaFocusLost = null;
      }
      if (identical(PhoneCallAudioGate.onCallBegan, _onPhoneCallBegan)) {
        PhoneCallAudioGate.onCallBegan = null;
      }
      if (identical(PhoneCallAudioGate.onCallEnded, _onPhoneCallEnded)) {
        PhoneCallAudioGate.onCallEnded = null;
      }
    });

    // React to audio-output route changes
    ref.listen(audioOutputProvider, (_, next) => _handleAudioRouteChange(next));

    // Keep services alive immediately
    ref.read(conversationCoordinatorProvider);
    ref.read(micMutingServiceProvider);

    // RIVERPOD: VAS may listen(LK) in its build(); LK must not watch VAS or a
    // provider that listens(LK) — use ref.read(voiceActivityService) in methods only.
    //
    // Logout teardown is handled by BluetoothController.releaseSessionOnLogout()
    // and AppStateManager._runLogoutCleanup — do NOT ref.listen(appStateManager)
    // here; that creates a circular dependency when restoreSession reads LK.

    ref.listen(agentSpeakingProvider, (_, next) {
      _log.fine('[AGENT_SPEAKING] $next');
      if (next) {
        _holdPhotoForTts(reason: 'agent_speaking_start');
      } else {
        unawaited(_flushPendingPhotoIfReady(reason: 'agent_speaking_end'));
      }
      if (ref.read(appOverlayManagerProvider)) {
        if (!next) {
          ref
              .read(displayControllerProvider.notifier)
              .releaseSpeechHoldsForOverlay();
        }
        return;
      }
      // Halo: wave-ON early; wave-OFF after TX drains (avoids GATT contention).
      final haloBle = LiveKitConfig.isHaloBleAudioRoute(
        ref.read(audioOutputProvider),
      );
      if (next) {
        _cancelHaloSpeechWaveOff();
        if (haloBle) {
          unawaited(
            ref
                .read(displayControllerProvider.notifier)
                .armSpeechPresentationBeforeTx(),
          );
        } else {
          unawaited(
            ref.read(displayControllerProvider.notifier).showNoaSpeaking(),
          );
        }
      } else {
        if (haloBle) {
          _scheduleHaloSpeechWaveOff();
        } else {
          unawaited(
            ref
                .read(displayControllerProvider.notifier)
                .stopSpeechWave(
                  conversationEnding: ref
                      .read(conversationCoordinatorProvider.notifier)
                      .isEndingAfterGoodbye,
                ),
          );
        }
        if (_pendingProfilePrefsReconnect) {
          _schedulePendingProfilePrefsReconnectCheck();
        }
      }
    });

    // User talking does not hold photos. Retry after TTS ends / quiet phases.
    ref.listen(conversationCoordinatorProvider, (prev, next) {
      if (next == ConversationPhase.agentSpeaking) {
        _holdPhotoForTts(reason: 'phase_$next');
        return;
      }
      if (next == ConversationPhase.userSpeaking ||
          next == ConversationPhase.awaitingUserSpeech ||
          next == ConversationPhase.awaitingAgent ||
          next == ConversationPhase.postResponse ||
          next == ConversationPhase.timedOut ||
          next == ConversationPhase.idle) {
        unawaited(_flushPendingPhotoIfReady(reason: 'phase_$next'));
      }
      // ── Halo display synchronization ──────────────────────────────────────────
      // When the conversation coordinator enters awaitingAgent, the user has
      // finished speaking. Drive the "Thinking" display immediately from the
      // coordinator transition so the Halo OLED doesn't lag on "Listening"
      // waiting for the network lk.agent.state attribute packet.
      if (state.sessionPhase == SessionPhase.conversing &&
          !ref.read(appOverlayManagerProvider)) {
        if (next == ConversationPhase.awaitingAgent &&
            (prev == ConversationPhase.userSpeaking ||
                prev == ConversationPhase.awaitingUserSpeech)) {
          final isSpeaking = ref.read(agentSpeakingProvider);
          if (!ref.read(isNoteTakingActiveProvider) && !isSpeaking) {
            _log.info('[DISPLAY] Coordinator → Thinking (awaitingAgent)');
            unawaited(
              ref
                  .read(displayControllerProvider.notifier)
                  .showConversingThinking(),
            );
          }
        }
      }
    });

    // React to connectivity changes (debounce loss — bg/fg flaps are common).
    ref.listen(isConnectedProvider, (previous, next) {
      if (next == false) {
        _connectivityLossDebounce?.cancel();
        _log.warning(
          '[CONNECTIVITY] Internet lost — grace '
          '${LiveKitConfig.connectivityLossGrace.inSeconds}s before teardown',
        );
        _connectivityLossDebounce = Timer(
          LiveKitConfig.connectivityLossGrace,
          () {
            if (!ref.mounted || ref.read(isConnectedProvider)) {
              return;
            }
            _log.warning('[CONNECTIVITY] Internet lost — updating state');
            state = state.copyWith(roomStatus: RoomConnectionStatus.noInternet);
            if (_room != null &&
                _room!.connectionState != ConnectionState.disconnected) {
              _handleNetworkDisconnection(
                'internet loss',
                'Connectivity changed',
                state.device,
              );
            }
          },
        );
      } else if (previous == false && next == true) {
        _connectivityLossDebounce?.cancel();
        _connectivityLossDebounce = null;
        _log.info('[CONNECTIVITY] Internet restored — scheduling reconnect');
        _reconnectionTimer?.cancel();
        Future.delayed(LiveKitConfig.connectivityRestoreDelay, () {
          if (!ref.mounted || state.device == null) {
            return;
          }
          // Soft drop (VAS, LC3 decoder, Halo mic kept live) rejoins the
          // same way; anything else re-initializes.
          unawaited(
            rejoinAfterConnectivityRestored().then((handled) {
              if (handled || !ref.mounted || state.device == null) {
                return;
              }
              final roomAlive =
                  _room != null &&
                  (_room!.connectionState == ConnectionState.connected ||
                      _sdkReconnectInFlight);
              if (roomAlive &&
                  state.roomStatus != RoomConnectionStatus.noInternet) {
                // Flap shorter than the loss grace: nothing was torn down and
                // the SDK resumes the Room itself. initialize() would start a
                // second join that kicks the resuming one.
                _log.info(
                  '[CONNECTIVITY] Restored within grace, room '
                  '${_room!.connectionState.name} — leaving it to the SDK',
                );
                return;
              }
              _log.info('[CONNECTIVITY] Triggering re-initialization');
              initialize(state.device!);
            }),
          );
        });
      }
    });

    // Sync agent output mode when chat overlay expands/collapses (non-overlay logic).
    ref.listen(chatOverlayNotifierProvider, (previous, next) {
      final wasExpanded =
          previous?.state == ChatOverlayState.expanded ||
          previous?.state == ChatOverlayState.transitioning;
      final isExpanded =
          next.state == ChatOverlayState.expanded ||
          next.state == ChatOverlayState.transitioning;
      if (wasExpanded != isExpanded) {
        _restoreAgentOutputModeOnChatClose(isExpanded);
      }
      if (_pendingProfilePrefsReconnect &&
          previous?.isTyping == true &&
          !next.isTyping) {
        _schedulePendingProfilePrefsReconnectCheck();
      }
    });

    // ── Unified overlay bridge ─────────────────────────────────────────────────
    // Single provider watches encounter + genesis + mini-app together.
    // All modes use this path: mic gate, killSpeechWave, and resume are safe
    // on all platforms. Mode-specific work is delegated to the resolved
    // VoiceSessionBehavior via _interruptConversingForOverlay and
    // resumeNoaPipelineAfterOverlay.
    ref.listen<bool>(appOverlayManagerProvider, (wasActive, isNowActive) {
      if (wasActive == false && isNowActive == true) {
        // ── Any overlay became active ──────────────────────────────────────
        // Raise mic gate (zero BLE ops, drops PCM before LiveKit).
        ref.read(micMutingServiceProvider.notifier).setOverlayActive(true);
        // Kill the Halo speech-wave rainbow so the overlay can own the display.
        // Must happen even when already in capturing state.
        if (state.device != null) {
          ref
              .read(displayControllerProvider.notifier)
              .killSpeechWaveForOverlay();
        }
        _interruptConversingForOverlay();
      } else if (wasActive == true && isNowActive == false) {
        // ── All overlays ended ─────────────────────────────────────────────
        // Single production entry: force-opens BOTH mic gates (overlay +
        // agent-speaking, incl. pending 1s speaker tail), resets buffers,
        // resumes the mode-routed pipeline, and arms the 2s mic watchdog.
        unawaited(resumeNoaVoiceAfterOverlay(ref));
      }
    });

    // Keep the `programs` participant attribute up-to-date whenever the catalog
    // changes (mini-app added, deleted, or name/description edited).
    // The attribute is first set at session start in _joinRoom; this listener
    // ensures the agent always has the latest list without requiring a reconnect.
    // Every app the user owns (the index, not just the loaded page).
    ref.listen<List<ProgramIndexEntry>>(allProgramEntriesProvider, (
      previous,
      next,
    ) {
      // Cheap structural diff: build comparable sorted key-sets.
      String catalogDigest(List<ProgramIndexEntry> s) {
        final entries =
            s.map((p) => '${p.id}|${p.name}|${p.description}').toList()..sort();
        return entries.join(',');
      }

      if (previous != null && catalogDigest(previous) == catalogDigest(next)) {
        return;
      }
      final room = _room;
      if (room == null ||
          room.connectionState != ConnectionState.connected ||
          room.localParticipant == null) {
        return;
      }
      final json = programEntriesJson(next);
      _log.info(
        '[PROGRAMS_ATTR] Catalog changed — pushing updated programs attribute',
      );
      room.localParticipant?.setAttributes({'programs': json});
    });

    return const LiveKitState(isInitialStartup: true);
  }

  // ===========================================================================
  // Public API
  // ===========================================================================

  /// True while the SDK heals the current [Room] on its own (resume, then a
  /// full restart inside the same Room). Replacing the Room now makes a second
  /// join with our identity while the server still holds the first.
  bool get _sdkReconnectInFlight =>
      _room != null && _room!.connectionState == ConnectionState.reconnecting;

  /// Waits for an SDK reconnect to finish. True when the Room is connected
  /// again; false when it is still reconnecting after [timeout] or it died.
  Future<bool> _waitForSdkReconnect(Duration timeout) async {
    const poll = Duration(milliseconds: 250);
    final deadline = DateTime.now().add(timeout);
    while (ref.mounted &&
        _sdkReconnectInFlight &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(poll);
    }
    return ref.mounted &&
        _room != null &&
        _room!.connectionState == ConnectionState.connected;
  }

  /// Clears stale connecting/preparing/reconnecting UI when no room join is
  /// actually in flight. Common after first Halo connect races on iOS.
  @override
  Future<void> recoverOrphanedJoinState() async {
    if (!ref.mounted) {
      return;
    }
    if (_askingBeforeVoice) {
      // A start waiting for the user's answer is not orphaned.
      return;
    }
    if (_phoneJoinLive) {
      // Fetching its token / preparing the room: not orphaned yet.
      return;
    }
    if (_haloJoinLive) {
      return;
    }

    final roomLive =
        _room != null && _room!.connectionState == ConnectionState.connected;
    if (roomLive && state.roomStatus != RoomConnectionStatus.connected) {
      _log.info(
        '[LK] Room connected but status=${state.roomStatus.name} — syncing',
      );
      state = state.copyWith(roomStatus: RoomConnectionStatus.connected);
      _joinPhase = _JoinPhase.idle;
      return;
    }

    if (_sdkReconnectInFlight) {
      // Not orphaned: the SDK is resuming this Room. A reset here starts a
      // second join that kicks the resuming one (server DUPLICATE_IDENTITY).
      _log.info('[LK] SDK reconnect in flight — not an orphaned join');
      return;
    }

    final statusInFlight =
        state.roomStatus == RoomConnectionStatus.connecting ||
        state.roomStatus == RoomConnectionStatus.preparing ||
        state.roomStatus == RoomConnectionStatus.reconnecting;
    final phaseInFlight =
        _joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving;
    if (!statusInFlight && !phaseInFlight) {
      return;
    }

    final roomJoinActive =
        _room != null &&
        (_room!.connectionState == ConnectionState.connected ||
            _room!.connectionState == ConnectionState.connecting);
    if (roomJoinActive &&
        (_joinPhase == _JoinPhase.joining ||
            _joinPhase == _JoinPhase.leaving)) {
      return;
    }

    _log.warning(
      '[LK] Recovering orphaned join state '
      '(status=${state.roomStatus.name}, phase=$_joinPhase, '
      'room=${_room?.connectionState.name ?? "null"})',
    );

    await _fullSessionReset();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.disconnected,
      sessionPhase: SessionPhase.idle,
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      isPhotoTimerRunning: false,
      agent: null,
    );
    _joinPhase = _JoinPhase.idle;
  }

  @override
  Future<void> _syncAecHaloMicSession({required bool haloMic}) async {
    try {
      await ref
          .read(aecBridgeServiceProvider.notifier)
          .setHaloMicSession(haloMic);
    } catch (e) {
      _log.fine('[AEC] setHaloMicSession($haloMic) failed: $e');
    }
  }

  /// A session start (Halo [initialize] or Phone `initializeGlassless`) is
  /// waiting for the user's answer before voice. Another start is skipped
  /// meanwhile, and the claimed join is not treated as orphaned.
  @override
  bool _askingBeforeVoice = false;

  @override
  Future<void> initialize(
    BrilliantDevice device, {
    bool skipInitializingDisplay = false,
  }) async {
    if (_liveKitPausedForCharging) {
      _log.info(
        '[LK] initialize skipped — charging pause (room-only rejoin owns join)',
      );
      return;
    }
    if (_askingBeforeVoice) {
      _log.info('initialize() skipped: waiting for the user before voice');
      LowPowerVoiceHold.nudge();
      return;
    }
    await recoverOrphanedJoinState();
    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      _log.info('initialize() skipped: join/leave in progress');
      return;
    }

    await _fullSessionReset();

    // Resolve hybrid vs full before join — drives model gate + settings UI.
    // A saved realtime key decides it too: have it read first.
    await _readByokKeyKind();
    // No room for the on-device voice models: cloud voice this session. The
    // realtime flag is set first so a realtime session is never counted.
    VasCapability.setRealtimeAgentSession(byokRealtimeKeySaved(ref.read));
    // Either may wait for the user's answer (storage: cloud voice or free up
    // space; power saving: keep going or turn off). A BLE reconnect meanwhile
    // must not start a second initialize.
    _askingBeforeVoice = true;
    try {
      await VoiceModelsStorageGate.refresh(sessionStart: true);
      await LowPowerVoiceHold.beforeVoiceStart();
    } finally {
      _askingBeforeVoice = false;
    }
    if (!ref.mounted) {
      return;
    }
    _bindDeviceForSession(device);
    await _syncAecHaloMicSession(haloMic: true);
    // Mark connecting before token fetch so NOA UI does not read "disconnected +
    // prefetch" as an indefinite boot loop.
    state = state.copyWith(
      sessionPhase: SessionPhase.initializing,
      roomStatus: RoomConnectionStatus.connecting,
      lastError: null,
    );

    try {
      _loadPersistedPhotoPrefs();

      final appState = ref.read(appStateManagerProvider);
      if (!appState.isLoggedIn) {
        throw Exception('User not logged in');
      }

      await _forceConnectivityCheck();

      _room = _buildFreshRoom();

      final connectionDetails = await _getConnectionDetailsWithRetry();
      ref
          .read(quotaNotifierProvider.notifier)
          .configureSession(agentName: connectionDetails.agentName);
      state = state.copyWith(connectionDetails: connectionDetails);

      await _room!.prepareConnection(
        connectionDetails.serverUrl,
        connectionDetails.participantToken,
      );

      state = state.copyWith(roomStatus: RoomConnectionStatus.preparing);

      // enterInitializingState() resets stale cache from any prior session
      // then shows 'initializing...' in textLayout. Skip during prefs/BYOK
      // reconnect — display queue can block behind standby wake and stall join.
      if (!skipInitializingDisplay) {
        await ref
            .read(displayControllerProvider.notifier)
            .enterInitializingState();
      }

      if (state.connectionDetails != null) {
        await _joinRoom(state.connectionDetails!);
      } else {
        await _enterIdleState(device);
      }

      _consecutiveApiErrors = 0;
      _lastApiError = null;
    } catch (error) {
      await _handleConnectionError('LiveKit initialization', error, device);
      if (shouldRethrowLiveKitInitError(error)) {
        rethrow;
      }
    }
  }

  /// Other media took focus (YouTube/Spotify) — pause Noa; do not reclaim.
  Future<void> _onMediaFocusLost() async {
    if (!ref.mounted) {
      return;
    }
    // Phone-mode TTS + AudioRecord share focus; mic pause/restart often
    // emits interruption begin while *our* TTS is playing. Do not treat that
    // as YouTube/Spotify — Android cellular calls use [PhoneCallAudioGate].
    final tts = ref.read(ttsAudioServiceProvider.notifier);
    if (ref.read(agentSpeakingProvider) || tts.isExpectingAgentSpeech) {
      _log.fine(
        '[AudioFocus] Ignoring yield — Noa TTS active (phone mic focus churn)',
      );
      return;
    }
    _log.info('[AudioFocus] Yielding Noa voice to other media');
    try {
      await tts.stopSpeaking();
    } catch (e) {
      _log.fine('[AudioFocus] stopSpeaking: $e');
    }
    try {
      ref
          .read(deviceControllerProvider.notifier)
          .clearHaloSpeakerQueue(reason: 'mediaFocusLost');
    } catch (e) {
      _log.fine('[AudioFocus] clearHaloSpeakerQueue: $e');
    }
    try {
      await ref.read(displayControllerProvider.notifier).stopSpeechWave();
    } catch (e) {
      _log.fine('[AudioFocus] stopSpeechWave: $e');
    }
  }

  /// Cellular / system phone call started — stop all Noa voice output.
  Future<void> _onPhoneCallBegan() async {
    if (!ref.mounted) {
      return;
    }
    _log.info('[PhoneCall] Pausing Noa voice for all audio routes');
    try {
      await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    } catch (e) {
      _log.fine('[PhoneCall] stopSpeaking: $e');
    }
    try {
      ref
          .read(deviceControllerProvider.notifier)
          .clearHaloSpeakerQueue(reason: 'phoneCallBegan');
    } catch (e) {
      _log.fine('[PhoneCall] clearHaloSpeakerQueue: $e');
    }
    try {
      await ref.read(displayControllerProvider.notifier).stopSpeechWave();
    } catch (e) {
      _log.fine('[PhoneCall] stopSpeechWave: $e');
    }
  }

  /// Call ended — resume session per audio route (Halo BLE vs phone/AirPods).
  Future<void> _onPhoneCallEnded() async {
    if (!ref.mounted) {
      return;
    }
    final route = ref.read(audioOutputProvider);
    _log.info('[PhoneCall] Recovering after call (route=$route)');

    if (LiveKitConfig.isMutedAudioRoute(route)) {
      return;
    }

    if (LiveKitConfig.isHaloBleAudioRoute(route)) {
      // Do not reclaim exclusive phone focus (media coexist). Re-arm Halo LC3
      // and heal LiveKit downlink if hybrid/cloud audio is tapped to glasses.
      try {
        await ref
            .read(deviceControllerProvider.notifier)
            .ensureHaloSpeakerPlayback();
      } catch (e) {
        _log.fine('[PhoneCall] ensureHaloSpeakerPlayback: $e');
      }
      try {
        await recoverAfterAudioFocusInterruption('phone_call_ended');
      } catch (e) {
        _log.fine('[PhoneCall] Halo LiveKit recover: $e');
      }
      await _resetListeningUiAfterCall();
      return;
    }

    // Phone speaker / AirPods / headphones / earpiece — full exclusive recover.
    await AudioFocusRecovery.recover(reason: 'phone_call_ended');
    try {
      await recoverAfterAudioFocusInterruption('phone_call_ended');
    } catch (e) {
      _log.fine('[PhoneCall] phone-route LiveKit recover: $e');
    }
    // Glassless phone mic may have been killed by the call.
    if (state.device == null ||
        state.device?.type != BrilliantDeviceType.halo) {
      try {
        await restartPhoneMicAfterInterruption(reason: 'phone_call_ended');
      } catch (e) {
        _log.fine('[PhoneCall] phone mic restart: $e');
      }
    }
    await _resetListeningUiAfterCall();
  }

  /// After a call, clear stale "ongoing" speech UI and return to listening.
  Future<void> _resetListeningUiAfterCall() async {
    if (!ref.mounted) {
      return;
    }
    try {
      await ref.read(displayControllerProvider.notifier).stopSpeechWave();
    } catch (e) {
      _log.fine('[PhoneCall] stopSpeechWave after call: $e');
    }
    final device = state.device;
    if (device != null && device.type == BrilliantDeviceType.halo) {
      try {
        await ref
            .read(displayControllerProvider.notifier)
            .enterCapturingState(showListeningHint: true, capturingDot: true);
      } catch (e) {
        _log.fine('[PhoneCall] enterCapturingState after call: $e');
      }
    }
    try {
      await startForegroundService(deviceName: device?.device.advName);
    } catch (e) {
      _log.fine('[PhoneCall] FGS refresh after call: $e');
    }
  }

  /// Foreground resume: rejoin LiveKit if Halo is still bound but room died
  /// during background / brief network loss; repair mic + capturing hint.
  Future<void> onAppResumed() async {
    if (!ref.mounted || state.manuallyDisconnected) {
      return;
    }
    final device = state.device;
    if (device == null) {
      return;
    }
    if (!ref.read(isConnectedProvider)) {
      return;
    }
    final status = state.roomStatus;
    final roomDead =
        _room == null || _room!.connectionState == ConnectionState.disconnected;
    final needsRejoin =
        roomDead &&
        (status == RoomConnectionStatus.disconnected ||
            status == RoomConnectionStatus.noInternet ||
            status == RoomConnectionStatus.failed);
    if (needsRejoin) {
      if (_rejoinPolicy.isBackingOff) {
        // duplicateIdentity: keep the backoff timer / the give-up. Rejoining
        // on every foreground would restart the kick ping-pong. Agent stop
        // (reconnect=false): a new session would fail the same way.
        _log.info(
          '[LIFECYCLE] App resumed — LiveKit down after '
          '${_rejoinPolicy.agentEndedMessage != null ? 'agent stop' : 'duplicateIdentity'}, '
          'leaving rejoin to the policy',
        );
        return;
      }
      // Prefer immediate soft rejoin over waiting for the drop debounce timer.
      _dropRejoinTimer?.cancel();
      _dropRejoinTimer = null;
      _log.info(
        '[LIFECYCLE] App resumed — LiveKit down, soft rejoining '
        '(preserve VAS models)',
      );
      await _enterIdleState(device, preserveVasModels: true);
      return;
    }

    // Room still up — mic / hint may still be stale after background.
    if (status == RoomConnectionStatus.connected) {
      unawaited(_ensurePostRejoinMicAndHint(device, reason: 'app_resumed'));
    }
  }

  /// The agent ended the session with `reconnect: false` and nothing has
  /// lifted it yet (manual start, key change): automatic restarts must wait.
  bool get isStoppedByAgent => _rejoinPolicy.agentEndedMessage != null;

  /// The agent's `reconnect: false` text as a tappable notice that opens
  /// Settings (the voice key lives there).
  @override
  void _showAgentEndedSessionNotice(String message) {
    LocalNotification.showError(
      message,
      duration: const Duration(seconds: 10),
      onTap: () {
        if (ref.mounted) {
          ref.read(settingsOverlayOpenProvider.notifier).open();
        }
      },
    );
  }

  /// Soft-rejoin LiveKit when wake-word fires but the room is dead (pocket /
  /// lock soft-stop window). Returns true when conversing may proceed.
  ///
  /// Halo: requires BLE [state.device] + [isConnectedProvider].
  /// Phone/glassless: [state.device] is always null — only LiveKit room
  /// health matters (soft rejoin via [initializeGlassless]).
  Future<bool> ensureRoomConnectedForWakeWord() async {
    if (!ref.mounted || state.manuallyDisconnected) {
      return false;
    }

    final agentEnded = _rejoinPolicy.agentEndedMessage;
    if (agentEnded != null) {
      // The agent refused this account's session (e.g. the voice key); a
      // rejoin fails the same way. Say why again instead.
      _log.info('[WW] LiveKit stopped by the agent — not rejoining');
      _showAgentEndedSessionNotice(agentEnded);
      return false;
    }

    final glassless = ref.read(glasslessModeNotifierProvider);
    final device = state.device;
    if (!glassless) {
      if (device == null || !ref.read(isConnectedProvider)) {
        return false;
      }
    }

    final roomLive =
        _room != null &&
        _room!.connectionState == ConnectionState.connected &&
        state.roomStatus == RoomConnectionStatus.connected;
    if (roomLive) {
      return true;
    }

    if (_sdkReconnectInFlight) {
      // Let the SDK finish its resume before replacing the Room; a fresh join
      // now would kick the resuming participant.
      _log.info('[WW] SDK reconnect in flight — waiting before a fresh join');
      final healed = await _waitForSdkReconnect(
        LiveKitConfig.sdkReconnectWakeWordGrace,
      );
      if (!ref.mounted || state.manuallyDisconnected) {
        return false;
      }
      if (healed) {
        // Syncs roomStatus if the reconnected event has not landed yet.
        await recoverOrphanedJoinState();
        _log.info('[WW] SDK reconnect healed — proceeding to conversing');
        return true;
      }
    }

    _dropRejoinTimer?.cancel();
    _dropRejoinTimer = null;

    if (_joinPhase == _JoinPhase.joining) {
      _log.info('[WW] LiveKit join already in flight — waiting');
    } else if (glassless) {
      _log.info(
        '[WW] LiveKit down on wake-word (glassless) — soft rejoining '
        'via initializeGlassless before conversing',
      );
      try {
        await initializeGlassless();
      } catch (e) {
        _log.warning('[WW] Glassless soft rejoin failed: $e');
        return false;
      }
    } else {
      _log.info(
        '[WW] LiveKit down on wake-word — soft rejoining before conversing',
      );
      try {
        await _enterIdleState(device!, preserveVasModels: true);
      } catch (e) {
        _log.warning('[WW] Soft rejoin failed: $e');
        return false;
      }
    }

    const poll = Duration(milliseconds: 250);
    const maxWait = Duration(seconds: 20);
    final deadline = DateTime.now().add(maxWait);
    while (ref.mounted && DateTime.now().isBefore(deadline)) {
      if (state.roomStatus == RoomConnectionStatus.connected &&
          _room != null &&
          _room!.connectionState == ConnectionState.connected) {
        _log.info('[WW] LiveKit restored — proceeding to conversing');
        return true;
      }
      if (state.manuallyDisconnected ||
          state.roomStatus == RoomConnectionStatus.failed) {
        break;
      }
      await Future<void>.delayed(poll);
    }
    _log.warning(
      '[WW] LiveKit restore timed out — roomStatus=${state.roomStatus.name} '
      'glassless=$glassless',
    );
    return false;
  }

  /// Reconnects an in-progress LiveKit session so server profile prefs apply
  /// (agent, language/voice, and their selected* aliases).
  ///
  /// If the user is mid-turn (STT in flight, agent thinking/speaking, or waiting
  /// for the first reply), the reconnect is deferred until the conversation is
  /// idle again.
  ///
  /// Halo: soft rejoin when possible. Phone mode: [initializeGlassless].
  Future<void> reconnectForProfilePrefsChange() async {
    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      _log.info(
        'reconnectForProfilePrefsChange skipped: join/leave in progress',
      );
      return;
    }

    final status = state.roomStatus;
    final inSession =
        status == RoomConnectionStatus.connected ||
        status == RoomConnectionStatus.connecting ||
        status == RoomConnectionStatus.preparing ||
        status == RoomConnectionStatus.reconnecting;
    if (!inSession) {
      return;
    }

    if (_profilePrefsReconnectBlocked()) {
      _pendingProfilePrefsReconnect = true;
      _log.info(
        '[LK] Profile prefs reconnect deferred '
        '(frame=${state.sessionPhase.name}, '
        'phase=${ref.read(conversationCoordinatorProvider).name})',
      );
      return;
    }

    _pendingProfilePrefsReconnect = false;
    await _executeProfilePrefsReconnect();
  }

  /// The saved BYOK key's kind, loaded (quick, cached) so the next
  /// [VoiceSessionMode] resolve sees the current key, not a stale one.
  Future<void> _readByokKeyKind() async {
    try {
      await ref
          .read(savedRealtimeVoiceKeyKindProvider.future)
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      _log.fine('[BYOK] key kind read: $e');
    }
  }

  /// Saves the BYOK realtime key ([key] already validated by the server), or
  /// removes it when [key] is null, re-reads the saved key, then reconnects
  /// a live session in the background.
  ///
  /// Runs here, not in Settings: this controller lives for the whole app,
  /// so closing Settings mid-way never leaves the key saved without the
  /// reconnect that switches the agent.
  Future<void> applyByokKeyChange(String? key) async {
    final store = ref.read(realtimeApiKeyStoreProvider);
    if (key == null) {
      await store.clear();
    } else {
      await store.save(key);
    }
    // A session started from here on (Noa switched back on, a BLE re-bind)
    // picks its voice mode from this value and must not see the old key.
    ref.invalidate(savedRealtimeVoiceKeyKindProvider);
    await _readByokKeyKind();

    final status = state.roomStatus;
    final inSession =
        status == RoomConnectionStatus.connected ||
        status == RoomConnectionStatus.connecting ||
        status == RoomConnectionStatus.preparing ||
        status == RoomConnectionStatus.reconnecting;
    if (!inSession) {
      return;
    }
    unawaited(
      reconnectForByokKeyChange().catchError((Object e) {
        _log.warning('[BYOK] Reconnect after key change failed: $e');
      }),
    );
  }

  /// Reconnect after the BYOK realtime API key is saved or cleared.
  ///
  /// Clears cached connection details so the next token fetch includes (or
  /// omits) [realtimeApiKey] for agent dispatch at token generation time.
  Future<void> reconnectForByokKeyChange() async {
    // A new or removed key is what an agent stop for `byok_key` waits for.
    _rejoinPolicy.clearAgentEnded();
    final status = state.roomStatus;
    final inSession =
        status == RoomConnectionStatus.connected ||
        status == RoomConnectionStatus.connecting ||
        status == RoomConnectionStatus.preparing ||
        status == RoomConnectionStatus.reconnecting;
    if (!inSession) {
      return;
    }

    state = state.copyWith(connectionDetails: null);
    // The rejoin picks audio-both-ways (realtime) or the on-device voice
    // from this: wait for the new key's kind, not the one being replaced.
    await _readByokKeyKind();
    final savedKey = await ref.read(realtimeApiKeyStoreProvider).read() ?? '';
    final kind = classifyRealtimeVoiceProviderKey(savedKey);
    _log.info(
      kind == RealtimeVoiceProviderKeyKind.openAi ||
              kind == RealtimeVoiceProviderKeyKind.gemini
          ? '[BYOK] Reconnect — token will include BYOK key'
          : '[BYOK] Reconnect — Classic agent dispatch (NoaClassic)',
    );
    await reconnectForProfilePrefsChange();
  }

  /// True while a voice turn is active and reconnect would drop agent audio/RPC.
  bool _profilePrefsReconnectBlocked() {
    if (ref.read(agentSpeakingProvider)) {
      return true;
    }

    // After sendChatText the coordinator is idle while the agent thinks; overlay
    // typing stays true until the first reply chunk or safety timeout.
    if (ref.read(chatOverlayNotifierProvider).isTyping) {
      return true;
    }

    return switch (ref.read(conversationCoordinatorProvider)) {
      ConversationPhase.idle ||
      ConversationPhase.timedOut ||
      ConversationPhase.postResponse => false,
      ConversationPhase.awaitingAgent ||
      ConversationPhase.awaitingUserSpeech ||
      ConversationPhase.userSpeaking ||
      ConversationPhase.agentSpeaking => true,
    };
  }

  /// No-op unless a deferred reconnect is queued; coalesces to one microtask.
  void _schedulePendingProfilePrefsReconnectCheck() {
    if (!_pendingProfilePrefsReconnect ||
        _profilePrefsReconnectCheckScheduled) {
      return;
    }
    _profilePrefsReconnectCheckScheduled = true;
    scheduleMicrotask(() {
      _profilePrefsReconnectCheckScheduled = false;
      if (!ref.mounted) {
        return;
      }
      unawaited(_maybeRunPendingProfilePrefsReconnect());
    });
  }

  Future<void> _maybeRunPendingProfilePrefsReconnect() async {
    if (!_pendingProfilePrefsReconnect) {
      return;
    }
    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      return;
    }
    if (_profilePrefsReconnectBlocked()) {
      return;
    }

    final status = state.roomStatus;
    final inSession =
        status == RoomConnectionStatus.connected ||
        status == RoomConnectionStatus.connecting ||
        status == RoomConnectionStatus.preparing ||
        status == RoomConnectionStatus.reconnecting;
    if (!inSession) {
      _pendingProfilePrefsReconnect = false;
      return;
    }

    _pendingProfilePrefsReconnect = false;
    _log.info('[LK] Running deferred profile prefs reconnect');
    await _executeProfilePrefsReconnect();
  }

  Future<void> _executeProfilePrefsReconnect() async {
    final inFlight = _profilePrefsReconnectInFlight;
    if (inFlight != null) {
      _log.info('[LK] Coalescing profile prefs reconnect');
      await inFlight;
      return;
    }

    final future = _executeProfilePrefsReconnectImpl();
    _profilePrefsReconnectInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_profilePrefsReconnectInFlight, future)) {
        _profilePrefsReconnectInFlight = null;
      }
    }
  }

  Future<void> _executeProfilePrefsReconnectImpl() async {
    final device = state.device;
    final shouldResumeVoice =
        state.isCaptureSessionActive ||
        state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing ||
        _captureSessionStarted;

    _markSessionReconnectStarting();

    try {
      if (device != null) {
        _log.info('Reconnecting LiveKit (Halo) after profile prefs change');
        await _waitForJoinPhaseIdle(
          label: 'profile prefs reconnect',
          timeout: const Duration(seconds: 60),
        );
        await initialize(device, skipInitializingDisplay: true);
        await _recoverVoiceSessionAfterReconnect(device, shouldResumeVoice);
        _clearStuckReconnectStatusIfNeeded();
        return;
      }

      if (ref.read(glasslessModeNotifierProvider)) {
        _log.info(
          'Reconnecting LiveKit (glassless) after profile prefs change',
        );
        await initializeGlassless();
      }
    } catch (e, st) {
      _clearStuckReconnectStatusIfNeeded();
      _log.warning('[LK] Profile prefs reconnect failed: $e', e, st);
      rethrow;
    }
  }

  Future<void> _waitForJoinPhaseIdle({
    required String label,
    required Duration timeout,
  }) async {
    if (_joinPhase == _JoinPhase.idle) {
      return;
    }
    final waiter = Completer<void>();
    _joinPhaseIdleCompleter = waiter;
    try {
      await waiter.future.timeout(timeout);
    } on TimeoutException {
      _log.warning('[LK] Timed out waiting for join phase idle ($label)');
    } finally {
      if (identical(_joinPhaseIdleCompleter, waiter)) {
        _joinPhaseIdleCompleter = null;
      }
    }
  }

  void _clearStuckReconnectStatusIfNeeded() {
    final status = state.roomStatus;
    if (status != RoomConnectionStatus.reconnecting &&
        status != RoomConnectionStatus.preparing &&
        status != RoomConnectionStatus.connecting) {
      return;
    }
    _log.warning(
      '[LK] Reconnect finished without connected room — '
      'clearing stuck ${status.name}',
    );
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.disconnected,
      sessionPhase: SessionPhase.idle,
    );
  }

  /// Blocks VAS listening-guard restarts while the room is torn down and rebuilt.
  void _markSessionReconnectStarting() {
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.reconnecting,
      sessionPhase: SessionPhase.initializing,
      isCaptureSessionActive: false,
    );
    _captureSessionStarted = false;
    if (!ref.mounted) {
      return;
    }
    try {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .cancelCapturingListeningGuard();
    } catch (e) {
      _log.fine('[LK] cancelCapturingListeningGuard (non-fatal): $e');
    }
  }

  /// After [initialize] from a prefs/BYOK reconnect, resume capture if the user
  /// was listening before but the session stalled on initializing/joining.
  Future<void> _recoverVoiceSessionAfterReconnect(
    BrilliantDevice device,
    bool shouldResumeVoice,
  ) async {
    if (!shouldResumeVoice || !ref.mounted) {
      return;
    }

    if (state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing) {
      return;
    }

    const pollInterval = Duration(milliseconds: 250);
    const maxWait = Duration(seconds: 45);
    final deadline = DateTime.now().add(maxWait);

    while (ref.mounted && DateTime.now().isBefore(deadline)) {
      final status = state.roomStatus;
      if (status == RoomConnectionStatus.connected) {
        break;
      }
      if (status == RoomConnectionStatus.failed ||
          status == RoomConnectionStatus.disconnected ||
          status == RoomConnectionStatus.noInternet) {
        _log.warning(
          '[LK] Post-reconnect recovery aborted — roomStatus=$status',
        );
        return;
      }
      await Future<void>.delayed(pollInterval);
    }

    if (!ref.mounted || state.roomStatus != RoomConnectionStatus.connected) {
      _log.warning(
        '[LK] Post-reconnect recovery timed out — '
        'roomStatus=${state.roomStatus.name}',
      );
      return;
    }

    if (state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing) {
      return;
    }

    _log.info(
      '[LK] Recovering voice session after reconnect '
      '(frame=${state.sessionPhase.name})',
    );
    try {
      await startVoiceSession(device);
    } catch (e) {
      _log.warning('[LK] Post-reconnect startVoiceSession failed: $e');
    }
  }

  /// Clears the [manuallyDisconnected] guard so BLE-triggered recovery paths
  /// (e.g. after [BluetoothController.reconnectImmediately]) can proceed.
  ///
  /// Only call this when the user has explicitly requested a reconnect or when
  /// a new BLE connection is established that should bring LiveKit back online.
  void clearManualDisconnect() {
    if (state.manuallyDisconnected) {
      _log.info('[LK] Clearing manuallyDisconnected flag for reconnect');
      state = state.copyWith(manuallyDisconnected: false);
    }
    // Explicit reconnect — the user (or a fresh BLE link) wants the session
    // back; a charging pause from an earlier plug-in must not veto it.
    releaseChargingPause(reason: 'explicit_reconnect');
  }

  Future<void> startVoiceSession(
    BrilliantDevice device, {
    bool isManual = false,
  }) async {
    if (_liveKitPausedForCharging) {
      _log.info(
        '[LK] startVoiceSession skipped — Halo still in charging pause',
      );
      return;
    }
    // Every voice session runs the local listening pipeline, and only Halo
    // can feed it a mic stream. Frame keeps BLE, firmware, scripts and
    // programs but starts no voice session (docs/VOICE_MODES.md).
    if (!VasCapability.isSupported(device)) {
      _log.info(
        '[LK] startVoiceSession skipped — ${device.type.name} has no voice path',
      );
      return;
    }
    if (isManual) state = state.copyWith(manuallyDisconnected: false);

    if (state.isCaptureSessionActive) {
      final roomOk =
          _room != null &&
          (_room!.connectionState == ConnectionState.connected ||
              _room!.connectionState == ConnectionState.connecting);
      if (roomOk) {
        _log.warning('startVoiceSession: already streaming — skipping');
        return;
      }
      _log.warning(
        'startVoiceSession: state=streaming but room gone — forcing retry',
      );
      state = state.copyWith(isCaptureSessionActive: false);
    }

    if (state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing) {
      final roomLive =
          _room != null && _room!.connectionState == ConnectionState.connected;
      if (!roomLive) {
        _log.warning(
          'startVoiceSession: stale ${state.sessionPhase.name} without live room — forcing retry',
        );
        state = state.copyWith(sessionPhase: SessionPhase.idle);
      } else if (!_captureSessionStarted && !state.isCaptureSessionActive) {
        // Phone→Halo soft rebind: glassless left sessionPhase=capturing while
        // Halo BLE IO is not running. Fall through so _startCaptureSession
        // attaches the glasses mic (otherwise NOA UI sticks on Starting…).
        _log.info(
          'startVoiceSession: ${state.sessionPhase.name} but Halo IO inactive — '
          'soft-attaching',
        );
      } else {
        _log.warning(
          'startVoiceSession: already capturing/conversing — skipping',
        );
        return;
      }
    }

    if (state.manuallyDisconnected && !isManual) {
      _log.info('startVoiceSession: was manually disconnected — skip');
      return;
    }

    try {
      if (state.device == null) {
        _bindDeviceForSession(device);
      }
      await _syncAecHaloMicSession(haloMic: true);
      if (_room == null ||
          _room!.connectionState != ConnectionState.connected) {
        await _enterJoiningState(device);
      } else {
        await _startCaptureSession(device);
      }
    } catch (error) {
      await _handleConnectionError('start streaming', error, device);
    }
  }

  Future<void> leaveVoiceSession(
    BrilliantDevice device, {
    bool isManual = false,
  }) async {
    final roomLive =
        _room != null && _room!.connectionState == ConnectionState.connected;
    if (!state.isCaptureSessionActive && !roomLive) {
      _log.warning('leaveVoiceSession: not streaming — skipping');
      return;
    }
    try {
      await _enterLeavingState(device, isManual: isManual);
    } catch (error) {
      _log.warning('Error stopping streaming: $error');
      if (isManual) state = state.copyWith(manuallyDisconnected: true);
      await _tearDownCaptureSession(device);
    }
  }

  /// True while Halo is in charging standby and capture/display must stay off.
  bool get liveKitPausedForCharging => _liveKitPausedForCharging;

  /// Drop the LiveKit room during Halo charging without BLE display/mic writes
  /// and without [manuallyDisconnected] (unplug must be able to rejoin).
  Future<void> leaveLiveKitRoomForCharging() async {
    if (!ref.mounted) {
      return;
    }
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (state.manuallyDisconnected) {
      _log.info('[LK] Charging leave skipped — user already disconnected NOA');
      return;
    }

    _log.info('[LK] Charging — leaving LiveKit room (keep BLE, skip display)');
    _liveKitPausedForCharging = true;
    _joinPhase = _JoinPhase.leaving;
    _bumpSessionGeneration();
    _captureSessionStarted = false;
    _captureStopped = true;
    _pendingSoftRejoinAfterVasLoad = false;
    _dropRejoinTimer?.cancel();
    _dropRejoinTimer = null;

    try {
      await _leaveRoom();
    } catch (e) {
      _log.warning('[LK] Charging leave room error: $e');
    }

    if (!ref.mounted) {
      return;
    }

    try {
      unawaited(
        ref.read(ttsAudioServiceProvider.notifier).teardownNativePlayback(),
      );
    } catch (_) {}

    state = state.copyWith(
      sessionPhase: SessionPhase.idle,
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      roomStatus: RoomConnectionStatus.disconnected,
      agent: null,
      connectionDetails: null,
    );
    _joinPhase = _JoinPhase.idle;
  }

  /// Rejoin LiveKit after charger unplug. Halo may still be in [frame.standby]
  /// until a button press — do not send joining/capturing BLE.
  @override
  Future<void> rejoinLiveKitRoomAfterCharging() async {
    if (!ref.mounted) {
      return;
    }
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (state.manuallyDisconnected) {
      _log.info('[LK] Charging rejoin skipped — user disconnected NOA');
      _liveKitPausedForCharging = false;
      return;
    }
    if (isStoppedByAgent) {
      // A new session would fail the same way (e.g. the voice key). Drop the
      // pause too, or the user's own Start would be held as "charging".
      _log.info('[LK] Charging rejoin skipped — agent said not to reconnect');
      _liveKitPausedForCharging = false;
      return;
    }
    if (_chargingRoomRejoinInFlight) {
      _log.fine('[LK] Charging rejoin already in flight');
      return;
    }
    if (_room != null && _room!.connectionState == ConnectionState.connected) {
      _log.info('[LK] Charging rejoin skipped — room already connected');
      return;
    }

    final device =
        state.device ?? ref.read(bluetoothControllerProvider).connectedDevice;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      _log.info('[LK] Charging rejoin skipped — no Halo device');
      return;
    }

    _chargingRoomRejoinInFlight = true;
    _liveKitPausedForCharging = true;
    _captureStopped = false;
    _log.info('[LK] Charging unplug — rejoining LiveKit room only');

    try {
      try {
        await _tearDownRoomResources();
      } catch (_) {}

      if (!ref.mounted || state.manuallyDisconnected) {
        return;
      }

      _room = _buildFreshRoom();
      if (state.device == null) {
        _bindDeviceForSession(device);
      }
      state = state.copyWith(
        connectionDetails: null,
        sessionPhase: SessionPhase.idle,
        roomStatus: RoomConnectionStatus.connecting,
      );

      final details = await _getConnectionDetailsWithRetry();
      if (!ref.mounted || state.manuallyDisconnected) {
        await _leaveRoom();
        return;
      }

      ref
          .read(quotaNotifierProvider.notifier)
          .configureSession(agentName: details.agentName);
      state = state.copyWith(connectionDetails: details);
      await _room!.prepareConnection(
        details.serverUrl,
        details.participantToken,
      );
      await _joinRoom(details);

      if (ref.mounted && _liveKitPausedForCharging) {
        state = state.copyWith(sessionPhase: SessionPhase.idle);
      }
    } catch (e, st) {
      _log.warning('[LK] Charging room rejoin failed: $e', e, st);
      if (ref.mounted) {
        state = state.copyWith(
          roomStatus: RoomConnectionStatus.disconnected,
          sessionPhase: SessionPhase.idle,
        );
      }
    } finally {
      _chargingRoomRejoinInFlight = false;
      if (ref.mounted && _joinPhase == _JoinPhase.joining) {
        _joinPhase = _JoinPhase.idle;
      }
    }
  }

  /// Drop the charging pause without touching the session.
  ///
  /// For paths where another flow is about to (re)start the session anyway —
  /// e.g. a fresh Lua boot inside post-connection setup, whose
  /// `[BT] VAS device ready` step calls [initialize] right after. Only the
  /// stale flag is cleared so that step is no longer skipped; starting
  /// streaming here too would race it.
  void releaseChargingPause({required String reason}) {
    if (!_liveKitPausedForCharging) {
      return;
    }
    _log.info('[LK] Charging pause released ($reason)');
    _liveKitPausedForCharging = false;
  }

  /// Button wake after charging: attach capture now that Halo is awake.
  Future<void> ensureCapturingAfterStandbyWake(BrilliantDevice device) async {
    _liveKitPausedForCharging = false;
    if (!ref.mounted || state.manuallyDisconnected) {
      return;
    }
    if (_room != null && _room!.connectionState == ConnectionState.connected) {
      await _startCaptureSession(device);
      return;
    }
    await startVoiceSession(device);
  }

  /// Settings NOA tap while On: leave LiveKit only; keep Halo BLE connected.
  Future<void> disconnectNoaKeepDevice() async {
    _liveKitPausedForCharging = false;
    _log.info('[NOA] User disconnect — keeping BLE device');
    try {
      ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
    } catch (_) {}
    final device = state.device;
    final roomLive =
        _room != null && _room!.connectionState != ConnectionState.disconnected;
    final hasSession =
        roomLive ||
        state.isCaptureSessionActive ||
        state.isMicUplinkActive ||
        state.roomStatus != RoomConnectionStatus.disconnected ||
        state.agent != null;

    if (!hasSession) {
      state = state.copyWith(
        manuallyDisconnected: true,
        roomStatus: RoomConnectionStatus.disconnected,
        sessionPhase: SessionPhase.idle,
        isCaptureSessionActive: false,
        isMicUplinkActive: false,
      );
      return;
    }

    if (device != null) {
      try {
        await _enterLeavingState(device, isManual: true);
      } catch (e) {
        _log.warning('[NOA] leave via device failed: $e');
        await cleanup();
        state = state.copyWith(manuallyDisconnected: true, device: device);
      }
      // Re-attach device ref so BLE stays bound for a later NOA reconnect.
      if (ref.mounted && state.device == null) {
        state = state.copyWith(
          device: device,
          sessionPhase: SessionPhase.idle,
          manuallyDisconnected: true,
        );
      }
      return;
    }

    // Glassless / no device — full cleanup but mark manual.
    await cleanup();
    if (ref.mounted) {
      state = state.copyWith(manuallyDisconnected: true);
    }
  }

  /// Settings NOA tap while Connecting/Starting: abort join; keep BLE.
  Future<void> cancelNoaConnecting() async {
    _liveKitPausedForCharging = false;
    _log.info('[NOA] Cancelling in-flight join');
    _pendingGlasslessInit = false;
    _bumpSessionGeneration();
    final device = state.device;
    try {
      ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
    } catch (_) {}
    await _fullSessionReset();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.disconnected,
      sessionPhase: device != null
          ? SessionPhase.idle
          : SessionPhase.disconnected,
      device: device,
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      agent: null,
      manuallyDisconnected: true,
    );
    _joinPhase = _JoinPhase.idle;
  }

  /// Settings NOA tap while Off (Halo): join if Device connected.
  /// Returns false when Halo is not ready (caller should toast).
  Future<bool> connectNoaIfDeviceReady() async {
    if (ref.read(glasslessModeNotifierProvider)) {
      await initializeGlassless();
      return true;
    }
    final device = state.device ?? ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return false;
    }
    // The user is asking to connect now; a pause left over from an earlier
    // plug-in must not silently swallow the tap.
    releaseChargingPause(reason: 'settings_noa_tap');
    await startVoiceSession(device, isManual: true);
    return true;
  }

  /// Stops phone-mic capture (Phone mode). Safe no-op when Halo BLE audio is
  /// active or capture is already stopped.
  Future<void> releasePhoneMicCapture() async {
    await _stopPhoneMicStreaming();
    await IosAudioSession.releasePhoneCapture();
  }

  /// True when full on-device speaker gating can run (enrolled + model resident).
  ///
  /// Hybrid/cloud skip speaker ID — always true. Used before Halo/phone capture
  /// so listening never arms with fail-open ungated wake-word verify.
  @override
  Future<bool> _ensureSpeakerIdGatingReadyForCapture() async {
    // Use LiveKit state — never voiceSessionModeProvider (circular).
    final speaker = ref.read(speakerIdNotifierProvider.notifier);
    if (!speaker.isEnrolled) {
      return false;
    }
    if (speaker.gatingActive) {
      return true;
    }
    try {
      await ref
          .read(modelRegistryProvider.notifier)
          .ensureReady(ModelId.speakerId);
    } catch (e) {
      _log.warning(
        '[ENROLL] speakerId ensureReady failed — capture blocked: $e',
      );
      return false;
    }
    if (!ref.mounted) {
      return false;
    }
    return ref.read(speakerIdNotifierProvider.notifier).gatingActive;
  }

  /// Waits for post-enroll voice models (safety net if TTS was not Ready yet).
  ///
  /// Connect now awaits TTS Ready before enrollment; this remains for
  /// delayed resume races. Never fail-opens speaker gating.
  Future<bool> _waitForEnrollVoicePipeline({
    required VoiceSessionMode mode,
    required bool includeVision,
  }) async {
    bool shouldAbort() {
      return !ref.mounted || state.roomStatus != RoomConnectionStatus.connected;
    }

    // Safety net — cold TTS should already be Ready before enroll UI.
    const enrollPipelineTimeout = Duration(minutes: 3);

    Future<bool> waitOnce() {
      return SessionConnectModelGate.waitUntilVoicePipelineReady(
        ref,
        mode: mode,
        includeVision: includeVision,
        timeout: enrollPipelineTimeout,
        shouldAbort: shouldAbort,
      );
    }

    if (_enrollCapturePipelineWaitArmed) {
      // Another delayed resume is already waiting — piggy-back on registry.
      return waitOnce();
    }
    _enrollCapturePipelineWaitArmed = true;
    try {
      final ready = await waitOnce();
      if (ready || shouldAbort()) {
        return ready;
      }
      _log.warning(
        '[ENROLL] Voice pipeline not ready after ${enrollPipelineTimeout.inSeconds}s — '
        'keeping wait armed (speaker gating must not fail-open)',
      );
      // Second window: TTS may still be compiling after the first timeout.
      return await waitOnce();
    } finally {
      if (ref.mounted) {
        _enrollCapturePipelineWaitArmed = false;
      }
    }
  }

  /// Starts capture after late speaker enrollment (when VAS load returned early).
  ///
  /// [delayed] waits for enrollment mic release + voice pipeline ready so
  /// first-run Phone mode can arm wake-word listening reliably.
  ///
  /// Does **not** start Halo/phone capture unless the voice pipeline is ready
  /// and speaker-id gating is active (enrolled + model resident).
  @override
  Future<void> resumeCaptureAfterSpeakerEnrollment({
    bool delayed = false,
  }) async {
    if (!ref.mounted) {
      return;
    }
    // Use LiveKit state — never voiceSessionModeProvider (circular).
    final mode = state.voiceSessionMode;
    // Halo+full: wait for VLM *disk download* if missing; disk-cached does
    // not wait for NPU load (isConnectModelSatisfied). Phone: voice-only.
    final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
      glasslessPhone: ref.read(glasslessModeNotifierProvider),
      mode: mode,
    );

    if (delayed) {
      // Enrollment AudioRecorder must fully release before PhoneMicService.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!ref.mounted) {
        return;
      }
      // Pipeline should already be Ready (TTS before enroll); wait is a safety net.
      final pipelineReady = await _waitForEnrollVoicePipeline(
        mode: mode,
        includeVision: includeVision,
      );
      if (!pipelineReady) {
        return;
      }
    } else if (!SessionConnectModelGate.isVoicePipelineReady(
      ref.read(modelRegistryProvider),
      mode,
      includeVision: includeVision,
    )) {
      _log.info(
        '[ENROLL] Pipeline not ready yet — scheduling delayed capture resume',
      );
      unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
      return;
    }

    if (!ref.mounted) {
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (!ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
      return;
    }

    if (!await _ensureSpeakerIdGatingReadyForCapture()) {
      _log.warning(
        '[ENROLL] Speaker ID not gating-ready — capture deferred '
        '(enrolled but model missing would ungated WW — blocked)',
      );
      return;
    }

    final device =
        state.device ?? ref.read(bluetoothControllerProvider).connectedDevice;
    if (device != null) {
      if (_captureSessionStarted || state.isCaptureSessionActive) {
        _log.info(
          '[ENROLL] Capture already active — ensuring agent listening RPCs',
        );
        _scheduleVasListeningAgentConfig(
          device: device,
          initialDelay: Duration.zero,
        );
        ref
            .read(voiceActivityServiceProvider.notifier)
            .scheduleCapturingListeningGuard(reason: 'enroll_resume_halo');
        return;
      }
      _log.info('[ENROLL] Enrollment settled — activating capture');
      await _enterCaptureAfterModelLoad(device);
      return;
    }

    if (!ref.read(glasslessModeNotifierProvider)) {
      _log.info('[ENROLL] No Halo yet — capture waits for BLE reconnect');
      return;
    }
    // VAS_LOAD often already started the mic — never stop/start again here.
    if (_phoneMicSub != null && _phoneMicService.isActive) {
      _log.info(
        '[ENROLL] Glassless mic already live — ensuring listening only',
      );
      _scheduleVasListeningAgentConfig(initialDelay: Duration.zero);
      ref
          .read(voiceActivityServiceProvider.notifier)
          .scheduleCapturingListeningGuard(reason: 'enroll_resume_glassless');
      return;
    }
    _log.info('[ENROLL] Enrollment settled — starting glassless phone mic');
    if (state.sessionPhase != SessionPhase.capturing &&
        state.sessionPhase != SessionPhase.conversing) {
      state = state.copyWith(sessionPhase: SessionPhase.capturing);
    }
    await _startPhoneMicStreaming();
    _scheduleVasListeningAgentConfig(initialDelay: Duration.zero);
    ref
        .read(voiceActivityServiceProvider.notifier)
        .scheduleCapturingListeningGuard(reason: 'enroll_resume_glassless');
  }

  /// True when voice models are ready enough to arm wake-word listening.
  /// Vision is never required here — VLM warms in the background on Halo.
  bool _voicePipelineReadyForSoftAttach() {
    return SessionConnectModelGate.isVoicePipelineReady(
      ref.read(modelRegistryProvider),
      state.voiceSessionMode,
      includeVision: false,
    );
  }

  /// Soft-attach Halo mic into an existing LiveKit room (Phone→Halo).
  ///
  /// Runs speaker enrollment before [startVoiceSession] so WW listening never
  /// arms with an inactive gate (phone enrollment ≠ Halo mic route).
  Future<void> softAttachHaloMicKeepingRoom(BrilliantDevice device) async {
    if (!ref.mounted) {
      return;
    }
    if (ref.read(glasslessModeNotifierProvider)) {
      _log.info('[MODE_REBIND] Soft-attach skipped — still glassless');
      return;
    }

    final roomLive =
        _room != null &&
        _room!.connectionState == ConnectionState.connected &&
        state.roomStatus == RoomConnectionStatus.connected;
    if (!roomLive) {
      _log.info('[MODE_REBIND] Soft-attach — no room; full Halo initialize');
      await initialize(device, skipInitializingDisplay: true);
      return;
    }

    _bindDeviceForSession(device);
    await _syncAecHaloMicSession(haloMic: true);

    if (!_voicePipelineReadyForSoftAttach()) {
      _log.info('[MODE_REBIND] Soft-attach deferred — voice models not ready');
      unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
      return;
    }

    _log.info('[MODE_REBIND] Soft-attach — speaker enrollment check');
    await ref
        .read(speakerEnrollmentGateProvider.notifier)
        .awaitComplete(device);
    if (!ref.mounted) {
      return;
    }
    if (!ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
      _log.warning(
        '[MODE_REBIND] Soft-attach deferred — enrollment incomplete',
      );
      return;
    }
    if (!await _ensureSpeakerIdGatingReadyForCapture()) {
      _log.warning(
        '[MODE_REBIND] Soft-attach deferred — speaker ID not gating-ready',
      );
      unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
      return;
    }

    await startVoiceSession(device, isManual: true);
  }

  /// Soft-attach phone mic into an existing LiveKit room (Halo→Phone).
  Future<void> _softAttachPhoneMicKeepingRoom() async {
    if (!_voicePipelineReadyForSoftAttach()) {
      _log.info(
        '[MODE_REBIND] Phone soft-attach deferred — voice models not ready',
      );
      unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
      return;
    }

    _log.info('[MODE_REBIND] Phone soft-attach — speaker enrollment check');
    // AUDIO_ROUTE + VAS soft-stop leave Dart VAD Ready while Qlip
    // reports Unknown model: silero_vad — enrollment then never hears speech.
    try {
      await ref
          .read(modelRegistryProvider.notifier)
          .restartAudioModels(reason: 'mode_rebind_phone');
    } catch (e) {
      _log.warning('[MODE_REBIND] VAD/WW restart failed (non-fatal): $e');
    }
    if (!ref.mounted) {
      return;
    }
    await ref.read(speakerEnrollmentGateProvider.notifier).awaitComplete(null);
    if (!ref.mounted) {
      return;
    }
    if (!ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
      _log.warning(
        '[MODE_REBIND] Phone soft-attach deferred — enrollment incomplete',
      );
      return;
    }
    if (!await _ensureSpeakerIdGatingReadyForCapture()) {
      unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
      return;
    }

    if (state.sessionPhase != SessionPhase.capturing &&
        state.sessionPhase != SessionPhase.conversing) {
      state = state.copyWith(sessionPhase: SessionPhase.capturing);
    }
    await _startPhoneMicStreaming();
    _scheduleVasListeningAgentConfig(initialDelay: Duration.zero);
    ref
        .read(voiceActivityServiceProvider.notifier)
        .scheduleCapturingListeningGuard(reason: 'mode_rebind_phone');
  }

  /// Soft Halo↔Phone mic rebind. Keeps LiveKit room when already connected.
  ///
  /// - Phone: stop Halo IO → start phone mic on the same room.
  /// - Halo: stop phone mic; if Halo BLE already up, attach into same room.
  ///   Otherwise BLE reconnect + soft-attach after enrollment.
  ///
  /// Never auto-invoked on BLE drop — only from explicit user mode switch.
  Future<void> rebindAudioForDeviceMode({required bool phoneMode}) async {
    final roomLive =
        _room != null &&
        _room!.connectionState == ConnectionState.connected &&
        state.roomStatus == RoomConnectionStatus.connected;

    if (!roomLive) {
      if (phoneMode) {
        _log.info('[MODE_REBIND] No room — joining glassless Phone session');
        await ensureReadyForGlasslessInit();
        await initializeGlassless();
      } else {
        _log.info(
          '[MODE_REBIND] No room — Halo mic will attach after BLE reconnect',
        );
      }
      return;
    }

    if (phoneMode) {
      _log.info('[MODE_REBIND] Room live — swap to phone mic');
      if (state.device != null ||
          state.isCaptureSessionActive ||
          state.isMicUplinkActive) {
        await softDetachHaloIoKeepRoom(reason: 'rebind_to_phone');
      }
      await releasePhoneMicCapture();
      // Clear Halo leftovers so phone mic attach is not skipped / UI stuck.
      _captureSessionStarted = false;
      state = state.copyWith(
        sessionPhase: SessionPhase.idle,
        isCaptureSessionActive: false,
        isMicUplinkActive: false,
        isPhotoTimerRunning: false,
        device: null,
      );
      await _softAttachPhoneMicKeepingRoom();
      return;
    }

    _log.info('[MODE_REBIND] Room live — prepare for Halo mic');
    await releasePhoneMicCapture();
    // Clear phone/glassless leftovers so soft-attach is not skipped and
    // readiness shows Starting… until Halo mic IO is live.
    _captureSessionStarted = false;
    state = state.copyWith(
      sessionPhase: SessionPhase.idle,
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      isPhotoTimerRunning: false,
    );
    final device = ref.read(bluetoothControllerProvider).connectedDevice;
    if (device == null) {
      _log.info('[MODE_REBIND] Halo not connected yet — waiting for BLE');
      return;
    }
    await softAttachHaloMicKeepingRoom(device);
  }

  /// Drops the Halo [state.device] reference after BLE abort so [cleanup] does
  /// not block on [_enterLeavingState] / stopListening over a dead GATT link.
  ///
  /// Prefer [softDetachHaloIoKeepRoom] for user mode switch (keeps room + VAS load).
  Future<void> detachHaloDeviceForModeSwitch() async {
    _captureSessionStarted = false;
    _captureStopped = true;
    _bumpSessionGeneration();
    _cancelDeviceConnectionListener();
    if (state.device == null &&
        !state.isCaptureSessionActive &&
        !state.isMicUplinkActive) {
      return;
    }
    _log.info('Detaching Halo device reference for Phone mode switch');
    state = state.copyWith(
      device: null,
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      isPhotoTimerRunning: false,
    );
    await _syncAecHaloMicSession(haloMic: false);
  }

  /// Clears a stuck join/leave phase after a forced teardown timeout.
  Future<void> ensureReadyForGlasslessInit() async {
    if (_phoneJoinLive) {
      // A Phone session start is already on its way (fetching its token /
      // preparing the room). Tearing it down would only start the same join
      // again; the caller's start waits and is dropped once it is up.
      _log.info('Phone join in progress — not resetting for another start');
      return;
    }
    await recoverOrphanedJoinState();
    if (_joinPhase == _JoinPhase.idle &&
        state.roomStatus == RoomConnectionStatus.disconnected) {
      return;
    }
    _log.info('Join phase $_joinPhase — forcing idle before Phone mode init');
    await _fullSessionReset();
    if (ref.mounted) {
      state = state.copyWith(
        roomStatus: RoomConnectionStatus.disconnected,
        sessionPhase: SessionPhase.disconnected,
        device: null,
        isCaptureSessionActive: false,
        isMicUplinkActive: false,
        agent: null,
      );
    }
    _joinPhase = _JoinPhase.idle;
  }

  /// Whether teardown should call [cleanup] (room/streams/agent/device still up).
  ///
  /// Prefer this over reading [state] from outside the notifier (protected).
  bool get needsSessionCleanup {
    return state.roomStatus != RoomConnectionStatus.disconnected ||
        state.isCaptureSessionActive ||
        state.isMicUplinkActive ||
        state.agent != null ||
        state.device != null;
  }

  Future<void> cleanup({bool fastModeSwitch = false}) async {
    // Always release phone-mic capture — glassless [AudioRecorder] can stay
    // active after the LiveKit room is already disconnected (iOS mic indicator).
    await _stopPhoneMicStreaming();

    final roomLive =
        _room != null && _room!.connectionState != ConnectionState.disconnected;
    final hasSession =
        roomLive ||
        state.isCaptureSessionActive ||
        state.roomStatus != RoomConnectionStatus.disconnected ||
        state.device != null ||
        state.agent != null;
    if (!hasSession) {
      // Still clear join phase — a stuck joining/leaving with disconnected room
      // is what made Phone Start haptic-only until kill/relaunch.
      if (_joinPhase != _JoinPhase.idle) {
        _log.info(
          'cleanup(): already clean but phase=$_joinPhase — forcing idle',
        );
        _joinPhase = _JoinPhase.idle;
      } else {
        _log.info('cleanup(): already clean — skipping room leave');
      }
      return;
    }
    _log.info('cleanup(): cleaning up LiveKit session (fast=$fastModeSwitch)');
    if (fastModeSwitch || state.device == null) {
      try {
        _captureSessionStarted = false;
        _resetOverlayStates();
        await _leaveRoom();
      } catch (e) {
        _log.warning('Fast cleanup failed, forcing full reset: $e');
        await _fullSessionReset();
      } finally {
        _joinPhase = _JoinPhase.idle;
      }
    } else {
      try {
        await _enterLeavingState(state.device!, isManual: true);
      } catch (e) {
        _log.warning('Graceful cleanup failed, forcing room leave: $e');
        await _leaveRoom();
        _joinPhase = _JoinPhase.idle;
      }
    }
    state = state.copyWith(
      sessionPhase: SessionPhase.disconnected,
      isCaptureSessionActive: false,
      device: null,
      // Reset photo streaming state so the developer-tools toggle and the
      // actual capture timer are always in sync after a session ends.
      // UserPrefs.clear() (called during logout) handles the disk side;
      // this handles the in-memory side.  Without this, the UI shows "off"
      // while the old state.photosEnabled=true can still trigger capture
      // on the next initialize() before _loadPersistedPhotoPrefs() runs.
      photosEnabled: false,
    );
    // Cancel any in-flight photo timer — the device is gone.
    _stopPeriodicPhotoCapture();
  }

  @override
  Future<void> toggleConversing() async {
    _log.info('[AUDIO_TOGGLE] state=${state.sessionPhase.name}');

    if (state.sessionPhase == SessionPhase.capturing) {
      // ── GUARD: Do not allow entering conversing while Genesis/PvE/PvP is active
      try {
        final encounterActive =
            ref.read(encounterControllerProvider).status !=
            EncounterStatus.idle;
        final genesisActive = ref
            .read(chatOverlayNotifierProvider)
            .showingQuestionnaire;
        final programActive = ref
            .read(simpleExecutionStateNotifierProvider)
            .isRunning;
        if (encounterActive || genesisActive || programActive) {
          _log.info(
            '[AUDIO_TOGGLE] Blocked transition to conversing: interaction overlay is active.',
          );
          return;
        }
      } catch (_) {
        // Fallback if providers aren't ready
      }

      _log.info(
        '[AUDIO_TOGGLE] capturing → conversing (via enterConversingPhase)',
      );

      _lastInputWasVoice = true;
      _textQueuedAt = null;
      _agentTtsStreamer.allowReplyAudio();

      // A note left open under a phone / home tap keeps capture STT armed, so
      // the arm below would be skipped and capture would run under the turn.
      if (VasCapability.isSupported(state.device) &&
          ref.read(isNoteTakingActiveProvider)) {
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .endNoteTakingForConversing();
      }

      // Delegate to the canonical enterConversingPhase() so the display update
      // is guaranteed by one code path (prevents the wake-word "Say Hey Noa"
      // staying visible because an inlined enterConversingState() was cancelled).
      await enterConversingPhase();

      // Halo button path arms VAS via device_audio_section after toggle.
      // Phone mic / glassless only hits this method — arm STT here so the first
      // voice turn works without needing a typed LiveKit message first.
      // Skip when WW already called startAccumulationWithPrefill (stt active).
      if (VasCapability.isSupported(state.device) &&
          !ref.read(sttAudioServiceProvider)) {
        ref
            .read(voiceActivityServiceProvider.notifier)
            .handleButtonToConversing();
      }

      // Restore audio output mode whenever the user starts speaking.
      // Full VAS uses on-device TTS; hybrid and cloud use WebRTC / Halo PCM.
      if (VasCapability.usesCloudAgentSpeech(state.device)) {
        final route = ref.read(audioOutputProvider);
        final restoreMode = LiveKitConfig.isHaloBleAudioRoute(route)
            ? LiveKitConfig.agentAudioOutputMode
            : AgentOutputMode.audioWebRtc;
        _log.info('[AUDIO_TOGGLE] Restoring output mode → $restoreMode');
        ref
            .read(agentRpcClientProvider.notifier)
            .setOutputMode(restoreMode)
            .ignore();
      }
    } else if (state.sessionPhase == SessionPhase.conversing) {
      _log.info('[AUDIO_TOGGLE] conversing → capturing');
      // No reply playing = the conversation already ended (quiet timeout,
      // goodbye): what is left on the Halo queue is a short cue (the +XP
      // coin), which the clear below must not cut.
      final replyWasPlaying = ref.read(agentSpeakingProvider);
      // A reply already on its way (sent before the stop) arrives after the
      // frame flips and would play into wake-word listening.
      _agentTtsStreamer.suppressReplyAudio();
      // Stop means stop: kill in-flight local TTS / agent playout before the
      // frame flips, otherwise phone-mode stops (settings stop button, home
      // mic tap) leave the reply playing for its full length. The Halo click
      // path already does this in device_audio_section before calling here.
      try {
        await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
      } catch (e) {
        _log.fine('[AUDIO_TOGGLE] stopSpeaking before capturing failed: $e');
      }
      if (ref.read(agentSpeakingProvider)) {
        ref.read(agentSpeakingProvider.notifier).reset();
      }
      // Hybrid / cloud: the reply is agent audio, not on-device TTS. Mirror the
      // cloud barge-in stop set — drop buffered agent PCM and tell the agent
      // to cut the current turn. Full on-device must not touch WebRTC PCM.
      if (state.voiceSessionMode.usesCloudAgentSpeech) {
        suppressAgentPcmForBargeIn();
        try {
          final interruptResult = await ref
              .read(agentRpcClientProvider.notifier)
              .interruptAgent();
          _log.info('[AUDIO_TOGGLE] interrupt on stop: $interruptResult');
        } catch (e) {
          _log.warning('[AUDIO_TOGGLE] interrupt on stop failed: $e');
        }
      }
      state = state.copyWith(sessionPhase: SessionPhase.capturing);
      _syncPhotoTimerToSessionPhase();
      // The turn we just cut must not re-arm a voice follow-up window when
      // its reply lands after the stop (stale "Follow-up…" in Settings).
      _lastInputWasVoice = false;
      await flushUserAudioReliable(reason: 'toggle→capturing');

      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyConversationEnded();
      // Prevent stale fullOnDevice "Listening..." placeholders from surviving
      // session boundary / quick toggle paths.
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .cancelEmptyOnDeviceUserListening();
      if (state.device != null) {
        // Leave "Listening" now; the full idle HUD follows after the RPC.
        unawaited(
          ref
              .read(displayControllerProvider.notifier)
              .stopSpeechWave(conversationEnding: true),
        );
      }

      final rpcResult = await ref
          .read(agentRpcClientProvider.notifier)
          .setAttention(AgentAttentionState.capturing);
      if (!replyWasPlaying) {
        final drained = await HaloAudioTxBridge.waitUntilEmpty(
          timeout: const Duration(seconds: 1),
        );
        if (!drained) {
          _log.fine(
            '[AUDIO_TOGGLE] Halo cue still queued after 1 s — clearing',
          );
        }
      }
      ref
          .read(deviceControllerProvider.notifier)
          .clearHaloSpeakerQueue(reason: 'toggleConversing');
      // Halo BLE: the reply is over, release the speaker for real. Clear
      // alone leaves firmware playback on and the native pacer comfort-
      // padding (transmitting=true, depth=0); after a timeout-ended
      // conversation that blocked standby, photo captures and the display
      // restore for minutes until a button click. TTS re-arms on next use.
      if (state.device?.type == BrilliantDeviceType.halo &&
          !ref.read(glasslessModeNotifierProvider)) {
        try {
          await ref
              .read(deviceControllerProvider.notifier)
              .stopHaloSpeakerOutput();
        } catch (e) {
          _log.fine('[AUDIO_TOGGLE] stopHaloSpeakerOutput failed: $e');
        }
      }
      _log.info('[AUDIO_TOGGLE] set_attention(capturing): $rpcResult');

      if (VasCapability.isSupported(state.device)) {
        // Mirror Halo device_audio_section — return VAS to WW listening.
        ref
            .read(voiceActivityServiceProvider.notifier)
            .handleButtonToListening();
      }

      if (state.device != null) {
        // The mic never stops — show the wake-word hint.
        await ref
            .read(displayControllerProvider.notifier)
            .enterCapturingState(showListeningHint: true, capturingDot: true);
      }
      _schedulePendingProfilePrefsReconnectCheck();
    } else {
      _log.warning(
        '[AUDIO_TOGGLE] Cannot toggle — invalid state: ${state.sessionPhase.name}',
      );
    }
  }

  /// Directional, idempotent transition to capturing mode.
  ///
  /// Unlike [toggleConversing] (which flips state), this method only moves
  /// conversing → capturing. If LK is already in capturing (or disconnected),
  /// this is a no-op. Updates the Halo display via [enterCapturingState].
  /// Used by [VoiceActivityService._transitionToListening] to safely exit
  /// conversing without risking a reverse-toggle if called twice.
  @override
  Future<void> enterCapturingPhase({bool updateDisplay = true}) async {
    if (isDeviceModeSwitchInProgress()) {
      _log.fine(
        '[LK] enterCapturingPhase skipped — device mode switch in progress',
      );
      return;
    }
    if (state.sessionPhase == SessionPhase.leaving) {
      _log.fine('[LK] enterCapturingPhase skipped — session leaving');
      return;
    }
    if (state.sessionPhase == SessionPhase.conversing) {
      // Standby wake calls with updateDisplay=false to sync display only.
      // If WW already promoted to conversing, do not downgrade to capturing.
      if (updateDisplay) {
        await _enterCapturingCore(updateDisplay: updateDisplay);
      } else {
        _log.info(
          '[LK] enterCapturingPhase: already conversing — skip standby downgrade',
        );
      }
    } else if (state.sessionPhase != SessionPhase.capturing &&
        state.roomStatus == RoomConnectionStatus.connected) {
      // After device standby wake the room can still be connected while
      // sessionPhase drifted (idle/joining/etc.). StandbyCoordinator requires
      // capturing|conversing — promote instead of display-only sync.
      _log.info(
        '[LK] enterCapturingPhase: ${state.sessionPhase.name} → capturing '
        '(room connected, updateDisplay=$updateDisplay)',
      );
      await _enterCapturingCore(updateDisplay: updateDisplay);
    } else {
      // State is already capturing (or room not connected yet).
      // Skip the state mutation and coordinator call, but optionally push the
      // display update — a prior race may have left the Halo showing the
      // speech layout instead of the "Say Hey Noa" hint.
      _log.info(
        '[LK] enterCapturingPhase: ${state.sessionPhase.name} → '
        'display-sync only (updateDisplay=$updateDisplay)',
      );
      if (updateDisplay && state.device != null) {
        await ref
            .read(displayControllerProvider.notifier)
            .enterCapturingState(showListeningHint: true, capturingDot: true);
      }
    }

    if (VasCapability.isSupported(state.device) &&
        state.sessionPhase == SessionPhase.capturing) {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .scheduleCapturingListeningGuard(reason: 'enter_capturing_mode');
    }
  }

  /// Pushes SpeechLayout + static rainbow. Safe to call while Audio TX is live
  /// (session chrome is control-class).
  Future<void> _pushConversingHud() async {
    final displayDevice =
        state.device ?? ref.read(deviceControllerProvider).device;
    if (displayDevice == null) {
      _log.warning(
        '[LK] enterConversingPhase: no device — display update SKIPPED.',
      );
      return;
    }
    await ref
        .read(displayControllerProvider.notifier)
        .enterConversingState(capturingDot: false);
  }

  /// Directional, idempotent transition to conversing mode.
  ///
  /// Moves capturing → conversing when needed, then **always** pushes the
  /// speech-layout display update. This means even when LK is already in
  /// conversing (e.g. re-entered via sendChatText), the Halo display is
  /// corrected — preventing the "Say Hey Noa" from persisting after wake-word.
  ///
  /// HUD is applied **before** the listening cue so OLED wakes while GATT is
  /// still free. Pulse-off power_save would otherwise leave the glass dark.
  ///
  /// When [forTypedText] is true, skips the 10 s no-speech coordinator guard
  /// (typed chat is not mic input).
  @override
  Future<void> enterConversingPhase({bool forTypedText = false}) async {
    if (state.sessionPhase == SessionPhase.capturing) {
      if (!forTypedText) {
        _lastInputWasVoice = true;
        _textQueuedAt = null;
      }
      // Full state + RPC transition.
      _log.info(
        '[LK] enterConversingPhase: capturing → conversing'
        '${forTypedText ? " (typed text)" : ""}',
      );
      state = state.copyWith(sessionPhase: SessionPhase.conversing);
      _syncPhotoTimerToSessionPhase();
      // OLED first — cue/speaker start owns GATT and used to skip this HUD.
      await _pushConversingHud();
      // Subtle ping before mic-send / user-speech window (WW, button, UI mic).
      // Skip typed chat — no listening window.
      // Skip glassless: cue playback can pause PhoneMicService (record focus),
      // which looks like "WW worked then voice gone".
      if (!forTypedText && !ref.read(glasslessModeNotifierProvider)) {
        // Skip genesis / encounter / form-fill — overlay owns its own listen UX.
        var skipCue = false;
        try {
          final encounterActive =
              ref.read(encounterControllerProvider).status !=
              EncounterStatus.idle;
          final genesisActive = ref
              .read(chatOverlayNotifierProvider)
              .showingQuestionnaire;
          final formKind = ref.read(overlayPromptInputProvider).kind;
          final formFillActive = formKind != OverlayPromptInputKind.none;
          skipCue = encounterActive || genesisActive || formFillActive;
        } catch (_) {
          skipCue = false;
        }
        // Hybrid: never play the Halo conversing cue while uplink is live —
        // startHaloSpeakerOutput + comfort TX races GATT and bleeds into STT,
        // which keeps VAD "voiced" and blocks Smart Turn COMMIT for tens of
        // seconds (user hears silence; agent never gets commit_turn).
        if (!skipCue &&
            state.voiceSessionMode != VoiceSessionMode.hybridListening) {
          ref.read(haloDeviceBusProvider.notifier).beginConversingCueYield();
          muteHybridUplinkForListeningCue();
          ref.read(listeningCueSoundServiceProvider).play();
        }
      }
      // Hybrid: drop any WW-era mic buffered between clear and conversing.
      if (VasCapability.isHybridVasSupported(state.device)) {
        _clearHybridUplinkPrefill();
      }
      await flushUserAudioReliable(reason: 'enterConversing');
      clearAgentPcmBargeInSuppression('enter conversing');
      if (forTypedText) {
        ref
            .read(conversationCoordinatorProvider.notifier)
            .notifyTextMessageSent();
      } else {
        // Notify the coordinator that a conversation has started. The coordinator
        // guard (state != idle check) makes this idempotent — if VAS already
        // called notifyConversationEntered(), this is a safe no-op.
        ref
            .read(conversationCoordinatorProvider.notifier)
            .notifyConversationEntered();
      }
      // Late agents during VAS load/enrollment may not be registered yet.
      // Glassless joins before agent audio is ready — first voice often races
      // agent==null; typed chat later works because the agent has arrived.
      await _ensureAgentAttentionConversing();
      if (VasCapability.isFullOnDeviceVasSupported(state.device)) {
        ref
            .read(agentRpcClientProvider.notifier)
            .setOutputMode(AgentOutputMode.text)
            .ignore();
      } else if (VasCapability.isHybridVasSupported(state.device)) {
        ref
            .read(agentRpcClientProvider.notifier)
            .setOutputMode(LiveKitConfig.agentAudioOutputMode)
            .ignore();
      }
    } else {
      // Already in conversing (or other state) — skip state/RPC, but still
      // push the display update to correct any stale layout.
      _log.info(
        '[LK] enterConversingPhase: ${state.sessionPhase.name} → display-sync only',
      );
      await _pushConversingHud();
    }
  }

  /// set_attention(conversing) with a short agent-join wait.
  ///
  /// Glassless VAS completes join before the agent participant is present, so
  /// the first voice turn often fails RPC while a later typed chat succeeds
  /// once the agent has connected.
  Future<void> _ensureAgentAttentionConversing() async {
    await _syncAgentParticipantFromRoom();
    final rpc = ref.read(agentRpcClientProvider.notifier);
    if (await rpc.ensureAttention(
      AgentAttentionState.conversing,
      speakOnFailure: false,
    )) {
      return;
    }

    _log.info(
      '[LK] set_attention(conversing) not ready (agent=${state.agent?.identity}) '
      '— waiting briefly for agent',
    );
    const poll = Duration(milliseconds: 250);
    const maxWait = Duration(seconds: 4);
    final deadline = DateTime.now().add(maxWait);
    while (ref.mounted && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(poll);
      await _syncAgentParticipantFromRoom();
      if (state.agent == null) {
        continue;
      }
      if (await rpc.ensureAttention(
        AgentAttentionState.conversing,
        speakOnFailure: false,
      )) {
        _log.info('[LK] set_attention(conversing) OK after agent wait');
        return;
      }
    }

    if (!await rpc.ensureAttention(AgentAttentionState.conversing)) {
      _log.warning('[LK] set_attention(conversing) still failing after wait');
    }
  }

  // ── Core transition helpers ──────────────────────────────────────────────────

  /// Shared core for all conversing → capturing transitions.
  ///
  /// [updateDisplay]: pass `true` for the normal timeout/listening path
  /// (calls [enterCapturingState] on the display controller); pass `false` for
  /// the overlay interrupt path where the overlay owns the display and must not
  /// be overwritten by the listening-hint layout.
  Future<void> _enterCapturingCore({required bool updateDisplay}) async {
    _log.info(
      '[LK] enterCapturingCore: conversing → capturing (display=$updateDisplay)',
    );
    state = state.copyWith(sessionPhase: SessionPhase.capturing);
    _syncPhotoTimerToSessionPhase();
    await flushUserAudioReliable(reason: 'enterCapturing');
    ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyConversationEnded();
    // Prevent stale fullOnDevice "Listening..." placeholders from surviving
    // conversation boundary races.
    ref
        .read(chatOverlayNotifierProvider.notifier)
        .cancelEmptyOnDeviceUserListening();
    if (updateDisplay && state.device != null) {
      // Leave "Listening" now; the full idle HUD follows after the RPC.
      unawaited(
        ref
            .read(displayControllerProvider.notifier)
            .stopSpeechWave(conversationEnding: true),
      );
    }
    final rpcResult = await ref
        .read(agentRpcClientProvider.notifier)
        .setAttention(AgentAttentionState.capturing);
    ref
        .read(deviceControllerProvider.notifier)
        .clearHaloSpeakerQueue(reason: 'enterCapturing');
    _log.info('[LK] enterCapturingCore: set_attention(capturing): $rpcResult');
    if (updateDisplay && state.device != null) {
      await ref
          .read(displayControllerProvider.notifier)
          .enterCapturingState(showListeningHint: true, capturingDot: true);
    }
    _schedulePendingProfilePrefsReconnectCheck();
    if (VisionPipelineConfig.captionEnabled && VlmCapability.isSupported()) {
      ref
          .read(visionLanguageServiceProvider.notifier)
          .flushDeferredBuffer(force: true, reason: 'conversing→capturing');
    }
  }

  /// The [VoiceSessionBehavior] for the mode resolved at session join.
  ///
  /// Bound path is one null check + one enum compare, zero allocation. The
  /// mode-equality guard keeps the substitution exact if some path resets
  /// [LiveKitState.voiceSessionMode] without re-binding.
  @override
  VoiceSessionBehavior get _sessionBehavior {
    final bound = _boundSessionBehavior;
    if (bound != null && bound.mode == state.voiceSessionMode) {
      return bound;
    }
    return VoiceSessionBehavior.forMode(ref, state.voiceSessionMode);
  }

  /// Pauses the LK state machine when a Genesis/PvE/PvP/mini-app overlay takes
  /// over the Halo display.
  ///
  /// The shared conversing → capturing core transition runs here; the
  /// mode-specific suspend (VAS software gate vs BLE mic pause) is delegated
  /// to [VoiceSessionBehavior.onOverlayEnter].
  Future<void> _interruptConversingForOverlay() async {
    if (state.sessionPhase == SessionPhase.conversing) {
      _log.info(
        '[LK] Overlay active — interrupting conversing (display unchanged)',
      );
      await _enterCapturingCore(updateDisplay: false);
      ref
          .read(displayControllerProvider.notifier)
          .releaseSpeechHoldsForOverlay();
    } else {
      _log.info(
        '[LK] Overlay active — already in ${state.sessionPhase.name}, handling platform teardown only',
      );
    }

    await _sessionBehavior.onOverlayEnter(this);
    // Intentionally NOT calling setBaseLayout — overlay pipeline owns the display.
  }

  /// Full Halo mic cycle after an overlay ends:
  /// stopPlayback → stopListening → **200ms settle** → startListening + LC3
  /// decoder reset. Without the 200ms gap the Lua runtime drops
  /// startListening silently — do not shorten it.
  ///
  /// Shared verbatim by all [VoiceSessionBehavior.onOverlayExit] paths.
  /// No-op when no device is bound (phone mode).
  Future<void> cycleHaloMicAfterOverlayExit() async {
    final resumeDevice = state.device;
    if (resumeDevice == null) {
      return;
    }
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(resumeDevice, DeviceProtocolFlags.stopPlaybackFlag);
      ref
          .read(deviceControllerProvider.notifier)
          .markHaloSpeakerStoppedExternally();
      await ref
          .read(haloDeviceBusProvider.notifier)
          .stopListening(resumeDevice);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await ref
          .read(haloDeviceBusProvider.notifier)
          .startListening(resumeDevice);
      ref.read(lc3DecoderNotifierProvider.notifier).resetDecoder();
      _log.info('[LK] Overlay exit — Halo mic cycled + LC3 reset');
    } catch (e) {
      _log.warning('[LK] cycleHaloMicAfterOverlayExit: mic cycle failed: $e');
    }
  }

  /// Mode-routed pipeline resume after ALL overlays end.
  ///
  /// Both modes resume into **capturing** + wake word
  /// ([ListeningVoiceSessionBehavior]).
  ///
  /// Called from [resumeNoaVoiceAfterOverlay] (which force-opens the mic
  /// gates first). Keeps the 50ms back-to-back overlay debounce.
  Future<void> resumeNoaPipelineAfterOverlay() async {
    final mode = state.voiceSessionMode;

    // The frame may legitimately sit in conversing at overlay exit (e.g.
    // bubble TTS promoted it during the overlay) — the behavior forces
    // capturing via enterCapturingPhase().
    final frameOk =
        state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing;
    if (!frameOk) {
      _log.info(
        '[LK-VOICE] ◀ OVERLAY EXIT skipped — sessionPhase=${state.sessionPhase.name} '
        '(mode=${mode.name})',
      );
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      _log.info(
        '[LK-VOICE] ◀ OVERLAY EXIT skipped — roomStatus=${state.roomStatus.name} '
        '(expected connected)',
      );
      return;
    }

    // ── Debounce: yield one microtask so rapid idle→nonIdle transitions
    // (e.g. PvC "Force-start" resets encounter to idle then immediately
    // starts a new one within the same Dart turn) are visible to the guard.
    // Without this, the guard reads idle and resumes mid-combat.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // Re-check after the debounce: a concurrent _interruptConversingForOverlay
    // from a new encounter will have changed session phase → abort this resume.
    final frameStillOk =
        state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing;
    if (!frameStillOk || state.roomStatus != RoomConnectionStatus.connected) {
      _log.info(
        '[LK-VOICE] ◀ OVERLAY EXIT aborted after 50ms debounce — '
        'sessionPhase=${state.sessionPhase.name} room=${state.roomStatus.name} '
        '(new overlay or disconnect race)',
      );
      return;
    }

    _log.info(
      '[LK-VOICE] ◀ OVERLAY EXIT — resuming pipeline '
      '(mode=${mode.name} sessionPhase=${state.sessionPhase.name} '
      'room=${state.roomStatus.name})',
    );
    ref
        .read(deviceControllerProvider.notifier)
        .clearHaloSpeakerQueue(reason: 'resumeAfterOverlay');

    await _sessionBehavior.onOverlayExit(this);
  }

  /// Automatic photos on/off. The cadence is fixed per session phase
  /// ([LiveKitConfig.photoIntervalSecondsFor]), so there is no interval.
  Future<void> updatePhotoSettings({
    required bool enabled,
    bool persistToServer = true,
  }) async {
    await _userPrefs.savePhotosEnabled(enabled);
    final wasEnabled = state.photosEnabled;
    state = state.copyWith(photosEnabled: enabled);

    final inActiveState =
        state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing;

    if (wasEnabled != enabled) {
      if (enabled && inActiveState && state.device != null) {
        _startPeriodicPhotoCapture(state.device!);
      } else if (!enabled) {
        _stopPeriodicPhotoCapture();
      }
    }

    if (!persistToServer) {
      return;
    }

    await ref
        .read(appStateManagerProvider.notifier)
        .patchProfileFields(
          ProfilePrefsSync.photoCapturePatch(enabled: enabled),
        );
  }

  /// Flush the LC3 decoder accumulator after a mic mute/unmute cycle.
  void clearLc3Buffer() {
    ref.read(lc3DecoderNotifierProvider.notifier).clearBuffer();
    _log.info('[LK] LC3 accumulator flushed');
  }

  /// stale audio that built up during combat so it isn't dumped into the room
  /// all at once on resume.
  void clearAudioBuffer() {
    _audioBuffer.clear();
    _log.info('[LK] PCM audio buffer cleared');
  }

  /// Resets the agent-speaking gate and unmutes the microphone.
  void resetAgentSpeakingGate() {
    ref.read(agentSpeakingProvider.notifier).reset();
    _log.info('[LK] Agent-speaking gate reset — mic unmuted');
  }

  /// Called after hybrid Smart Turn `commit_turn` succeeds.
  void notifyHybridUserTurnCommitted() {
    _onHybridUserTurnCommitted();
  }

  Future<void> reset() async {
    await _fullSessionReset();
    if (ref.mounted) {
      state = const LiveKitState(isInitialStartup: true);
    }
  }

  Map<String, dynamic> getStreamingStats() {
    final start = state.streamStartTime;
    if (start == null) return {};
    final secs = DateTime.now().difference(start).inSeconds;
    return {
      'audioBytesSent': state.audioBytesSent,
      'imageBytesSent': state.imageBytesSent,
      'durationSeconds': secs,
      'audioKbps': secs > 0 ? state.audioBytesSent / 1024 / secs : 0,
      'imageKbps': secs > 0 ? state.imageBytesSent / 1024 / secs : 0,
    };
  }

  // ===========================================================================
  // Dispose
  // ===========================================================================

  Future<void> _dispose() async {
    _captureStopped = true;

    // Cancel all timers (each mixin owns its own)
    _utteranceFlushTimer?.cancel();
    _sessionFlushTimer?.cancel();
    _chatTypingTimeoutTimer?.cancel();
    _pendingChatExpiryTimer?.cancel();
    _voiceHoldTimer?.cancel();
    _backupDisconnectTimer?.cancel();
    _reconnectionTimer?.cancel();
    _connectivityLossDebounce?.cancel();
    _connectivityLossDebounce = null;
    unawaited(_connectivityReconnectSub?.cancel());
    _connectivityReconnectSub = null;
    _dropRejoinTimer?.cancel();
    _dropRejoinTimer = null;
    _photoTimer?.cancel();
    _photoFirstCaptureTimer?.cancel();

    // Cancel all subscriptions
    _audioSubscription?.cancel();
    _audioSubscription = null;
    _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;
    _rtcRendererCancel?.call();
    _rtcRendererCancel = null;
    _photoSubscription?.cancel();
    _photoSubscription = null;
    _connectionStream?.cancel();
    _connectionStream = null;
    _dataResponseStream?.cancel();
    _dataResponseStream = null;

    // Disconnect room
    if (_room?.connectionState == ConnectionState.connected && ref.mounted) {
      try {
        await _room?.disconnect();
      } catch (_) {}
    }
    try {
      _room?.dispose();
    } catch (_) {}
    _roomListener?.listeners.forEach((l) => l.cancel());
    _roomListener = null;
    _room = null;

    // Close dev-tool broadcast controllers
    try {
      await _lastPhotoBytesController.close();
    } catch (_) {}

    // Reset counters
    _connectionRetryCount = 0;
    _consecutiveApiErrors = 0;
    _lastApiError = null;

    _log.info('[DISPOSE] LiveKitController disposed');
  }
}

// =============================================================================
// Derived providers
// =============================================================================

@riverpod
RoomConnectionStatus liveKitRoomStatus(Ref ref) =>
    ref.watch(liveKitControllerProvider.select((s) => s.roomStatus));
