# Voice modes

How Noa listens, talks and keeps a LiveKit voice session alive, on Halo and in
Phone mode. Code is cited as `path` + symbol.

## 1. What it does

- The app joins one LiveKit room per voice session, with a cloud agent. No
  WebRTC mic track: mic audio goes up as `user_audio` data packets.
- Listening always runs on the phone: VAD (Silero), wake word ("Hey Noa"),
  Smart Turn end-of-turn and speaker verification. There is no cloud-only
  mode (`lib/services/voice/voice_session_mode.dart`, `VoiceSessionMode`).
- Speech (STT and TTS) runs either in the cloud agent (hybrid) or on the
  phone (full on-device: Whisper + Phonon / Pocket TTS).
- The mic is the Halo mic (LC3 over BLE) or the phone mic (Phone mode, also
  called glassless).
- Two attention states, mirrored to the agent with `set_attention`:
  `capturing` (waiting for the wake word) and `conversing` (a turn is open).

## 2. Modes

Two independent choices make four cells. Every change must work in all four.

| Device mode | Pipeline mode | Mic source | VAD / wake word / Smart Turn | STT | TTS | Needs |
|---|---|---|---|---|---|---|
| Halo | `hybridListening` | Halo mic, LC3 over BLE, decoded to 16 kHz | Phone | Cloud agent (from `user_audio`) | Cloud agent, WebRTC audio track, tapped and sent to the Halo speaker as LC3 (or played on the phone) | Halo paired, listening models, network |
| Halo | `fullOnDevice` | Halo mic | Phone | Whisper on phone | Phonon / Pocket TTS on phone, to Halo speaker or phone | Speech tier hardware, voice models on disk |
| Phone | `hybridListening` | Phone mic, 16 kHz PCM | Phone | Cloud agent | Cloud agent, WebRTC playout on the phone | Mic permission, network |
| Phone | `fullOnDevice` | Phone mic | Phone | Whisper on phone | On-device TTS on the phone speaker | Speech tier hardware, voice models on disk |

A Frame gets no voice session: `VasCapability.isSupported` is true only for
Halo or Phone mode (`device == null`). In Phone mode `LiveKitState.device` is
`null`, so Halo display, camera and BLE calls are skipped.

### Frame glasses

`LiveKitController.startVoiceSession` returns early when
`VasCapability.isSupported(device)` is false: a Frame loads no voice models but
keeps BLE, setup, firmware (`assets/firmware/frame/`), Lua (`IS_FRAME` in
`assets/lua/src/main.lua`) and programs.

`MIC_WAKE_CFG` in `main.lua` uses Halo-only LC3, AEC and voice options (a
Frame would need raw PCM like `MIC_PCM_REC_CFG`; app switch `kMicUsesLc3` in
`lib/features/audio/lc3/lc3_decoder_provider.dart`). `_armHaloMicSession` and
`DisplayController._canSendToHaloDisplay` are Halo only. A future Frame path
should be a mic source for the two existing modes, not a third mode.

### How the pipeline mode is picked

`VoiceSessionMode.resolve()` runs once per join or device re-bind:
`_bindDeviceForSession` (`lib/controllers/livekit/livekit_room_manager.dart`)
for Halo and `initializeGlassless` (`livekit_glassless_handler.dart`) for
Phone. The result is stored on `LiveKitState.voiceSessionMode` and read
through `voiceSessionModeProvider`. Rules, in order:

1. A saved BYOK realtime key (OpenAI or Gemini, `byokRealtimeKeySaved`) forces
   `hybridListening`. The realtime agent hears the mic and answers in its own
   voice. `VasCapability.setRealtimeAgentSession(true)` makes every speech gate
   follow. Vision does not: on Halo, a phone that can caption still runs image
   captions itself (`VlmCapability.runsWithOwnKey`).
2. Otherwise `fullOnDevice` when `VasCapability.isOnDeviceSpeechSupported()`
   is true, else `hybridListening`. That check is false when:
   - the debug-only override `VasModeOverride.hybridListening` is set
     (`lib/core/providers/vas_mode_override_provider.dart`;
     `VasCapability.devPipelineOverrideEnabled` is `kDebugMode`, so release
     builds ignore it; it can only restrict, never force full);
   - the voice models do not fit on disk (`VoiceModelsStorageGate.refresh`
     with `sessionStart: true` sets `VasCapability.setVoiceModelsNoRoom`);
   - the hardware has no speech tier. iOS always has it. Android uses the
     model availability probe in `lib/core/utils/on_device_ai_capability.dart`
     (`OnDeviceAiCapability.isSpeechHardwareSupportedSync`), which is false
     when the probe could not reach the network.

Phone mode waits (with a timeout) for `OnDeviceAiCapability.startupProbe()`
first. `LowPowerVoiceHold.beforeVoiceStart` may ask about Low Power Mode before
on-device voice starts. Per-mode behaviour lives in
`lib/services/voice/session/` (`VoiceSessionBehavior.forMode`); session models
stay loaded for the whole session.

## 3. Main files

| File | Role |
|---|---|
| `lib/services/voice/voice_session_mode.dart` | `VoiceSessionMode`, `resolve`, BYOK helpers |
| `lib/core/utils/vas_capability.dart` | All capability gates (`isSupported`, `isHybridVasSupported`, `isFullOnDeviceVasSupported`, `usesCloudAgentSpeech`), `VasModeOverride` |
| `lib/core/utils/on_device_ai_capability.dart` | Android model / NPU availability probe |
| `lib/core/providers/glassless_mode_provider.dart` | `GlasslessModeNotifier` (Phone mode flag), `PhoneMicService` (phone capture) |
| `lib/services/device_mode_switch_service.dart` | `applyDeviceMode`, `switchToPhoneMode`, `switchToHaloMode` |
| `lib/controllers/livekit_controller.dart` | `LiveKitController`: start / leave session, capturing and conversing transitions, mode rebind |
| `lib/controllers/livekit/livekit_room_manager.dart` | Token fetch, room join, rejoin, agent participant tracking, teardown |
| `lib/controllers/livekit/livekit_audio_handler.dart` | `user_audio` uplink and flush, agent audio downlink, route changes |
| `lib/controllers/livekit/livekit_glassless_handler.dart` | Phone mode join and phone mic streaming |
| `lib/controllers/livekit/livekit_transcription_handler.dart` | `lk.transcription`, `lk.chat`, `noa.event`, `lk.agent.session` handlers |
| `lib/controllers/livekit/livekit_chat_handler.dart` | Sending user text on `lk.chat` |
| `lib/controllers/livekit/livekit_agent_tts_streamer.dart` | Agent reply text deltas into on-device TTS |
| `lib/controllers/livekit/livekit_config.dart` | Topics, timeouts, `SessionPhase`, `startupOutputMode` |
| `lib/controllers/livekit_tools_controller.dart` | RPC methods the agent can call on the app |
| `lib/services/agent_rpc_client.dart` | Every app-to-agent RPC (`performRpc` lives only here) |
| `lib/services/voice/agent_attention_driver.dart` | `set_attention` retries, coalescing, stale acks |
| `lib/services/voice_activity_service.dart` + `lib/services/voice/vas/` | On-device VAD, wake word, Smart Turn, barge-in, standby wake, notes, Phone mic glue |
| `lib/services/conversation_coordinator.dart` | `ConversationPhase` and all post-wake timers |
| `lib/services/stt_audio_service.dart` | Whisper capture and dispatch (full), utterance capture (hybrid) |
| `lib/services/tts_audio_service.dart` | On-device TTS playback to phone or Halo, `stopSpeaking`, ducking |
| `lib/services/standby_coordinator.dart` + `lib/core/constants/standby_config.dart` | Halo voice-idle standby and wake |
| `lib/services/mic_muting_service.dart` | Software mic gates, real-time interruption setting |
| `lib/services/aec_bridge_service.dart` + `lib/core/constants/aec_constants.dart` | AEC preference, Halo mic session flag |
| `lib/services/voice/captured_speech_publisher.dart` | Live notes to `user_captured_speech` |
| `lib/services/voice/notes/` | Nemotron speaker split for notes |
| `lib/features/speaker_id/` | Voice enrollment and speaker verification |
| `lib/features/audio/output/audio_output_provider.dart` + `lib/core/utils/audio_route_device_mode.dart` | Output route and which routes each device mode allows |
| `lib/core/utils/livekit_native_audio_session.dart`, `ios_audio_session.dart`, `phone_call_audio_gate.dart`, `audio_focus_recovery.dart` | Platform audio session, calls, focus |
| `ios/Runner/` (`AppDelegate+AudioSession.swift`, `PhoneVoiceEngine.swift`, `HaloAudioTxPacer.swift`, `AecBridge.swift`) | iOS audio session, optional native voice-processing engine, Halo LC3 TX pacing |
| `android/app/src/main/kotlin/xyz/brilliant/noa/` (`TtsAudioBridge.kt`, `PhoneCallMonitor.kt`, `HaloAudioTxPacer.kt`, `AecBridge.kt`) | Android TTS playback, call detection, Halo LC3 TX pacing |

## 4. Server contract

### Token and join

- `POST ApiEndpoints.livekitTokenGenerate` (`lib/core/api/endpoints.dart`) on
  the API base URL (`NoaEnvConstants.apiBaseUrl`, from the `API_BASE_URL`
  family of `.env` keys), with the user's JWT. Called from
  `LiveKitRepository._postTokenRequest`.
- Body: `tz` (minutes east of UTC), optional `realtimeApiKey` (BYOK), and
  `inputMode` / `outputMode`. Both modes are sent as `text` only for
  `fullOnDevice` (`liveKitTokenIoModesForSession`); otherwise both are omitted
  and the backend default (audio) applies.
- Response (`LiveKitTokenResponse`): `ok`, `participant_token`, `room_name`,
  `participant_name`, `agent_name`, `server_url`, `error`. The token names
  the agent; the app does not pick one.
- No token is requested without cloud AI consent (`cloudAiConsentProvider`).
  Retries up to `LiveKitConfig.apiMaxRetries`. A 401, an invalid realtime
  key or a 400 validation error is not retried.
- A cached token is reused while usable and while its agent still matches the
  saved BYOK key (`liveKitAgentMatchesByokKey`).
- Join (`_joinRoom`): `room.connect(serverUrl, token)` with
  `autoSubscribe: false`. Then: hold the voice audio session, start the
  transcription receiver, register `lk.chat` / `noa.event` /
  `lk.agent.session` handlers, set local attributes `tz` and `programs`,
  register client RPC methods, and register agent participants
  (`ParticipantKind.AGENT` with identity prefix `agent-`). Session models then
  load before the voice pipeline starts.
- Post-join config (`AgentRpcClient.configureVasListeningAgent`):
  `set_attention` (up to 3 tries), `set_output_mode`, image-captioning sync,
  `set_input_mode` (`text` when output is `text`, else `audio`), then
  `configure_turns(manual)` only when allowed (below).

### App to agent RPCs (`lib/services/agent_rpc_client.dart`)

All calls go to the agent identity with a JSON payload. They are serialized
(one at a time), identical in-flight calls are coalesced, the default timeout
is 15 s, and failures return an error string instead of throwing.

| Method | Payload | Used for |
|---|---|---|
| `set_attention` | `{"state": "capturing" \| "conversing"}` | Attention changes (via `AgentAttentionDriver`) |
| `set_output_mode` | `{"output": "text" \| "audio"}` | `text` for full on-device, `audio` (WebRTC track) for hybrid. The enum also has `audio_pcm` |
| `set_input_mode` | `{"input": "audio" \| "text"}` | After output mode. Realtime agents treat it as unsupported |
| `configure_turns` | `{"turn_detection": "manual" \| "automatic"}` | Hybrid only, when Smart Turn is ready and not realtime (`HybridManualTurnAuthority.mayConfigureManual`) |
| `commit_turn` | `{"turn_seq": int}` | Hybrid end of turn while manual. Retried with the same seq (`commitTurnWithRetry`) |
| `cancel_turn` | `{}` | Discard an open manual turn |
| `interrupt` | `{}` | Hybrid barge-in: stop the agent's reply |
| `set_image_captioning` | `{"enabled": bool}` | True only for full on-device with on-device captions |
| `set_language` | `{"language": code}` | Change cloud STT / TTS language in session |
| `get_stt_languages`, `get_tts_languages` | `{}` | Language lists |

`AgentRpcClient` also defines `send_text` (`{"text", "is_voice"}`) and
`request_photo`, but nothing calls them today: user text goes on `lk.chat`.

Rule: before a real attention change or `commit_turn`, buffered mic audio is
flushed as reliable `user_audio` first (`flushUserAudioReliable`).

`AgentAttentionDriver` (`lib/services/voice/agent_attention_driver.dart`) owns
`set_attention`: one RPC per real change, latest state wins, the server ack is
the truth. Up to `maxAttempts` (3) tries with a linear backoff from
`retryBaseDelay` (250 ms); sequence numbers make an older ack lose to a newer
one; after `maxServerDisagreements` (2) the loop stops. `invalidate()` drops the
ack on reconnect so the state is sent again. `ensure` waits up to 3 s for the
room and agent, then returns `transportUnavailable` (text is not sent).

### Agent to app RPCs (`LivekitToolsController.attachToRoom`)

`request_photo`, `display_text` (JSON `text`, `x`, `y`, `emoji`, `durationMs`;
returns `NO_DEVICE` in Phone mode), `vibe_code`, `discover_mini_apps`,
`run_mini_app`. `request_photo` throws an `RpcError` when no photo is possible,
so the agent stops waiting at once.

### Streams and attributes (`LiveKitConfig`, `LiveKitAgentConstants`)

| Topic | Kind | Direction | Payload |
|---|---|---|---|
| `user_audio` | Data packets | App to agent | Signed 8-bit, 8 kHz, mono PCM (`AudioResampler.downsample16to8`). Unreliable in steady state; reliable flushes capped at `reliableFlushMaxChunks` |
| `lk.chat` | Text stream | Both | User text out; agent reply text in |
| `lk.transcription` | Text stream | Agent to app | User and agent transcripts (read by `TranscriptionStreamReceiver`) |
| `noa.event` | Text stream | Agent to app | JSON with `type`: `quota_exceeded`, `assistant_error`, `tool_activity`, `session_ended`, `turn_metrics`, `image`, `search_image` |
| `lk.agent.session` | Byte stream | Agent to app | Read and logged only |
| `user_captured_speech` | Text stream | App to agent | `{text, capture_timestamp_ms, upload_timestamp_ms, device, speaker?}`; `speaker` is `user` or `spk_N` (`UserCapturedSpeechPayload.record`) |
| `user_image` | Byte stream | App to agent | JPEG, stream attribute `capture_ts_ms` |
| `user_image_caption` | Text stream | App to agent | Caption JSON (`image_caption_publish_payload.dart`) |
| `user_location` | Text stream | App to agent | JSON `lat`, `lon`, `ts`, optional accuracy, altitude, speed, heading, place |

Agent participant attributes read by the app: `lk.agent.state` (`listening`,
`thinking`, `speaking`) and `quota`.

Wire notes: `user_audio` must be data packets (a byte stream on that topic is
ignored). Photos are sent as `image/jpeg` every
`LiveKitConfig.photoCapturingIntervalSeconds` (60) while capturing and
`photoConversingIntervalSeconds` (30) while conversing
(`livekit_photo_handler.dart`). The stream header time is the send time, so
the agent should read `capture_ts_ms` for capture time.

## 5. Flows

### Session start

1. Halo: BLE connects, then `LiveKitController.startVoiceSession(device)`.
   It skips during a charging pause or for a device without a voice path,
   binds the device (`_bindDeviceForSession`, which resolves the mode),
   marks the Halo mic session for AEC, and joins (`_enterJoiningState`) or,
   if the room is already live, starts capture (`_startCaptureSession`).
2. Phone: `initializeGlassless()` joins with `device: null`, then
   `_startPhoneMicStreaming` starts `PhoneMicService` and feeds the same uplink
   and VAS path as Halo audio.
3. After join, models load (`_awaitVasModelLoading`). Voice enrollment is a
   blocking step if missing (`speakerEnrollmentGateProvider`). VAS enters
   `VoiceActivityPhase.listening`; the session is in `SessionPhase.capturing`.

### A turn, end to end

1. VAD confirms speech onset. Only then does wake-word scoring run.
2. Wake word fires. Speaker verification compares the wake audio with the
   enrolled voiceprint (`SpeakerIdService`, cosine on a 192-d embedding; Halo
   and phone keep separate profiles). A reject drops the wake.
3. `enterConversingPhase`: flush reliable `user_audio`, notify
   `ConversationCoordinator`, `set_attention(conversing)` (waits up to 4 s for
   a late agent), then `set_output_mode`.
4. Hybrid: live `user_audio` streams to cloud STT. Local VAD + Smart Turn
   decide end of turn. If manual turns were configured, the app flushes and
   sends `commit_turn`; otherwise the server endpoints on its own. The agent
   answers on its WebRTC audio track. Uplink is held during agent speech
   unless a barge-in was accepted.
5. Full on-device: Whisper streams the turn (`StreamingWhisperTranscriber`).
   At end of turn the text goes out on `lk.chat` (`sendChatText`). The reply
   text arrives on the agent text streams and `LiveKitAgentTtsStreamer` feeds
   each delta to `TtsAudioService`, sentence by sentence.
6. After the reply, `ConversationPhase.postResponse` allows a follow-up
   without the wake word. Timers in `ConversationCoordinator`: 10 s with no
   speech after wake, 15 s transcription idle, 60 s waiting for an agent
   reply. On timeout the session returns to capturing and sends
   `set_attention(capturing)`. A `session_ended` event (the user said goodbye)
   ends the conversation the same way after the reply plays.

### Barge-in

- Needs real-time interruption on (`MicMutingService.realtimeInterruptionEnabled`,
  default `AecConstants.defaultRealtimeInterruptionEnabled`). When it is off,
  the mic gate drops user audio while the agent speaks.
- While the agent speaks, VAD counts sustained speech frames
  (`_updateBargeInDirectConfirm`). On the phone speaker TTS is ducked at once.
- Verify-then-stop: the app gathers mic audio while TTS keeps playing, then
  runs speaker verification (`_beginStopThenVerifyBarge`). Only the enrolled
  voice can stop Noa, so TTS echo cannot interrupt itself.
- On accept (`_hardStopAgentSpeechForBarge`): `TtsAudioService.stopSpeaking`,
  clear the Halo speaker queue, and in hybrid suppress agent PCM and call
  `interrupt`. The captured speech seeds the next turn.

### Standby and wake (Halo only)

- After voice silence (default `StandbyConfig.defaultSilenceTimeout`, 15 s)
  while listening, with no note, overlay or photo cycle, `StandbyCoordinator`
  sends standby to Halo (`DeviceController.sendStandby`) and VAS pauses
  inference. This never runs in Phone mode.
- Halo wakes on its own audio detection (AAD), a button press, or when Noa
  needs to speak (`wakeForSpeech` on `agentSpeakingProvider`). On AAD wake
  the app decodes the pre-wake LC3 and scores the wake word with a short
  grace window (`postStandbyWwGraceThreshold`,
  `postStandbySpeakerVerifyThreshold`). A wake without a wake word returns to
  standby.
- A Halo button press while capturing opens a live note.

### Live notes

- Opened by the Halo button or the settings play button while capturing
  (`startNoteTakingFromButton`).
- Full on-device: Whisper text, split by speaker with Nemotron when ready
  (`NemotronNoteLive`, else per clip), goes out on `user_captured_speech`.
  Lines that cannot be sent are queued until the next join (`flushPending`).
- Hybrid: capturing audio is uplinked as `user_audio` only while a note is
  open (`CapturingAudioUplinkPolicy.shouldPublish`). When the daily limit runs
  out the note ends and keeps what it captured (`endNoteForDailyLimit`). On
  the free plan it also ends after 10 minutes (`kFreeNoteMaxLength`).

### Overlay voice owner

Game overlays share on-device bubble TTS and form-fill STT through
`VoiceInteractionCoordinator` (`lib/services/voice/voice_interaction_coordinator.dart`).
`voiceOverlaySessionOwnerProvider` (`lib/providers/voice_overlay_session_owner.dart`)
maps the active overlay to a `VoiceSessionOwner`: `encounter`, `genesis`,
`evolution`, `npcTalk`, `miniApp` (program run) or `none` (challenge wizard).
On every owner change (`syncToDesiredOwner`) and on `releaseAll` the coordinator
stops on-device TTS (only when `VasCapability.isSupported()`) and cancels any
form-fill listen, then bumps an epoch. `waitForTtsClear` and
`listenForFormInputWhenReady` give up when the owner or epoch changed. It does
not own LiveKit state; capturing and conversing stay in `LiveKitController`.

### Switching Phone and Halo mid-session

- Only from explicit user UI (`DeviceModeSegmentedControl`, tutorial). There
  is no automatic switch on BLE drop. `isDeviceModeSwitchInProgress()` blocks
  overlapping switches and competing audio work.
- `applyDeviceMode` keeps the LiveKit room. To Phone: flip the flag, restore
  the phone voice profile, soft-detach Halo IO, abort BLE, then
  `rebindAudioForDeviceMode(phoneMode: true)` attaches the phone mic. To
  Halo: flip the flag, stop the phone mic, reconnect BLE in the background;
  the Halo mic attaches when BLE is ready (`softAttachHaloMicKeepingRoom`).
- Attaching Halo re-binds the device (`_bindDeviceForSession`), which
  resolves the pipeline mode again. Attaching the phone mic to a live room
  keeps the session's current mode.
- With no live room, switching to Phone joins a new Phone session.

### Stop

- `leaveVoiceSession` -> `_enterLeavingState`: tear down capture, leave the
  room, go idle. `disconnectNoaKeepDevice` (Settings NOA tap) keeps BLE.
- Halo on the charger: `leaveLiveKitRoomForCharging` drops the room without
  the manual-disconnect flag; unplug can rejoin.
- Network loss: LiveKit reconnect events drop the attention ack and resync it
  on the new connection. A soft rejoin can keep the mic and VAS listening
  (`preserveMicListening`); `livekit_rejoin_policy.dart` decides retries.

## 6. Platform notes

- Halo audio: mic AEC runs in Halo firmware; Dart does not process near/far
  PCM (`AecBridgeService`). TTS to Halo is 16 kHz LC3 paced natively
  (`HaloAudioTxPacer.swift` / `.kt`). Hybrid agent audio reaches Halo through
  a WebRTC renderer tap; phone playout volume is set to 0 so it is not heard
  twice (`_setAgentRemoteNativePlayout`).
- Phone mic: 16 kHz mono PCM via the `record` plugin. With `AecMode.builtin`
  (default on iOS and Android) echo cancel, noise suppress and auto gain are
  on; Android uses the `voiceCommunication` source. On iOS an optional native
  voice-processing engine (`PhoneVoiceEngine.swift`) shares one engine for mic
  and TTS; it is off unless `UserPrefs.phoneVoiceEngineEnabled` is set.
- iOS audio session: `playAndRecord`, mode `default`, never `voiceChat`.
  LiveKit's audio manager runs in manual mode (`LiveKitNativeAudioSession`).
  The session is held while voice is active and released when idle.
- Android audio: communication mode only while voice is held; with Halo the
  app uses media/normal mode and does not re-assert focus in the background.
- Headset unplug: phone capture uses `AudioRouteChangeMode.follow`, so it moves
  to the new default mic instead of pausing.
- Phone calls: `PhoneCallAudioGate` stops TTS, clears Halo TX and stops the
  speech wave. Android detects calls from `MODE_IN_CALL` / `MODE_RINGTONE`
  (`PhoneCallMonitor.kt`); iOS relies on audio session interruptions. A phone
  mic paused by a call is restarted when the interruption ends.
- Other media taking focus: `_onMediaFocusLost` stops Noa's output and does
  not reclaim focus.
- Output routes (`AudioRouteDeviceMode`): Halo mode shows Mute, Halo,
  Headphones and Phone; Phone mode shows Mute and Phone.
  iOS has no Headphones choice: Phone uses connected headphones, else the
  loudspeaker, and never forces the loudspeaker over them.
- Mute output (`AudioConstants.none`): turns TTS off in prefs, skips local TTS
  and cues, and keeps the agent track playout off. The mic and the session
  keep running. System volume and other apps are untouched.
- Background (phone locked) is gated on Halo: `BackgroundSessionCoordinator`
  (`lib/services/background_session_coordinator.dart`) turns it on while Halo
  is linked and off when it drops (`haloLinked` plus a running session phase).
  - iOS: `HaloBleKeepAlive` (`lib/core/utils/halo_ble_keep_alive.dart`) holds
    a near-silent audio engine (`AppDelegate+BleKeepAlive.swift`) plus the
    voice audio session, so the `audio` background mode keeps Dart running. It
    is ref-counted: the coordinator holds one ref from mic start until session
    end plus `_releaseGrace` (10 s), and each `TtsAudioService` playback takes
    its own ref; native start and stop happen only on the
    first acquire and last release. `forceStop` drops all holds on Halo
    disconnect. On Android it is a no-op; the foreground service keeps the
    process alive (see `docs/PUSH_REALTIME.md`).
  - Models: `VasSessionModelCoordinator._mayStartLoad` allows
    session-required loads in the background only while Halo is linked; bulk
    prefetch stays foreground only. The VLM runs on the NPU
    (`PipelineConfig.vlmDevice`) because iOS forbids GPU work in the
    background.
  - LiveKit join uses longer timeouts (`_joinRoom` in
    `livekit_room_manager.dart`: connection 15 s, peerConnection 30 s,
    iceRestart 20 s) so lock-screen stalls do not fail a join. Ping timing
    comes from the server.
  - Halo display: `DisplayBackgroundGate.allowsHeavyRaster` keeps
    multi-packet image (ISB) writes foreground only; the text HUD still goes.

## 7. How to test

Unit tests (`flutter test <path>`, or `flutter test test/services/voice/`):

| Area | Tests |
|---|---|
| Mode and gates | `test/services/voice/voice_session_mode_byok_test.dart`, `test/services/voice/session/voice_session_behavior_test.dart`, `test/services/voice/voice_session_agent_output_test.dart`, `test/services/voice/voice_model_memory_policy_test.dart` |
| Server contract | `test/services/agent_rpc_client_test.dart`, `test/services/voice/agent_attention_driver_test.dart`, `test/services/voice/agent_attention_sync_test.dart`, `test/services/voice/hybrid_manual_turn_authority_test.dart`, `test/services/voice/image_captioning_rpc_policy_test.dart`, `test/core/utils/livekit_token_test.dart`, `test/models/api/livekit_token_response_test.dart`, `test/controllers/livekit_config_test.dart`, `test/controllers/livekit/livekit_rejoin_policy_test.dart` |
| Uplink and routes | `test/core/utils/audio_resampler_test.dart`, `test/services/voice/capturing_audio_uplink_policy_test.dart`, `test/services/voice/hybrid_uplink_catchup_test.dart`, `test/core/utils/audio_route_device_mode_test.dart` |
| Turns | `test/services/conversation_coordinator_test.dart`, `test/services/voice/smart_turn_local_endpointing_test.dart`, `test/features/ai_models/smart_turn_policy_test.dart`, `test/services/voice/hybrid_transcript_stale_eot_test.dart`, `test/services/voice/local_turn_eot_fallback_test.dart`, `test/services/voice/whisper_stream_session_test.dart` |
| Barge-in and echo | `test/services/voice/duck_controller_test.dart`, `test/services/voice/barge_rejected_carry_test.dart`, `test/services/voice/hybrid_barge_uplink_seed_test.dart`, `test/services/voice/post_tts_echo_gate_test.dart`, `test/services/voice/hybrid_agent_tts_echo_gate_test.dart` |
| TTS and transcripts | `test/controllers/livekit/livekit_agent_tts_streamer_test.dart`, `test/services/voice/tts_stream_flush_test.dart`, `test/controllers/livekit/vas_transcription_stream_adapter_test.dart` |
| Speaker ID and notes | `test/features/speaker_id/`, `test/services/voice/notes/nemotron_note_test.dart`, `test/services/voice/user_captured_speech_payload_test.dart` |

Manual device checklist. Run it on iOS and Android, Halo and Phone, hybrid and
full (a debug build can force hybrid with the Developer Tools override):

- Start a session; say "Hey Noa"; ask a question; hear the reply on the
  selected route; ask a follow-up without the wake word.
- Another person says "Hey Noa": no wake.
- Interrupt Noa mid-reply: it stops and answers the new question.
- Stay silent: the conversation returns to capturing; on Halo, standby follows
  and "Hey Noa" wakes it.
- Switch Halo to Phone and back mid-session: the room stays, the mic moves.
- Mute output: Noa makes no sound and keeps listening.
- Take a phone call mid-reply; unplug wired headphones in Phone mode.
- Drop the network for a few seconds: the session rejoins and listens.
- Lock the phone mid-conversation: TTS continues, wake word still works.

## 8. Related docs

- `docs/ON_DEVICE_MODELS.md` - model list, downloads, residency
- `docs/PUSH_REALTIME.md` - Android foreground service, Live Activity, realtime socket
- `docs/HALO_BLE_PROTOCOL.md` - Halo BLE link and audio TX
