/// Centralized registry of all MMKV / AppStorage key strings.
///
/// Every storage key in the app MUST be defined here so that:
/// - Keys are never duplicated or typo'd across files
/// - Renaming a key only requires a single change
/// - grep-ability: a single file shows every persisted key
///
/// Naming convention:  `domain_camelCaseField`  (e.g. `tune_prompt`)
abstract final class StorageKeys {
  // ───────────────────────────────────────────────────────────────────────
  // Tune / Agent Settings
  // ───────────────────────────────────────────────────────────────────────
  static const tunePrompt = 'tunePrompt';
  static const tuneTemperature = 'tuneTemperature';
  static const tuneLength = 'tuneLength';
  static const textToSpeech = 'textToSpeech';
  static const languageCode = 'languageCode';
  static const voice = 'voice';

  // ───────────────────────────────────────────────────────────────────────
  // Custom Server / API Override
  // ───────────────────────────────────────────────────────────────────────
  static const apiEndpoint = 'apiEndpoint';
  static const apiToken = 'apiToken';
  static const apiHeader = 'apiHeader';
  static const customServer = 'customServer';
  static const promptless = 'promptless';

  // ───────────────────────────────────────────────────────────────────────
  // Device & Bluetooth
  // ───────────────────────────────────────────────────────────────────────
  static const pairedDevice = 'PairedDevice';
  static const connectedDevicesHistory = 'connectedDevicesHistory';
  static const deviceNicknames = 'deviceNicknames';
  static const lastConnectedDevice = 'lastConnectedDevice';
  static const deviceDisconnectPrefix = 'deviceDisconnect_';
  static const autoReconnectPrefix = 'autoReconnect_';
  static const globalAutoReconnect = 'bluetooth_auto_reconnect_enabled';

  /// Android install id sent as `device_id` on push register and logout
  /// (made once per install; see DevicesRepository.resolveDeviceId).
  static const androidInstallId = 'android_install_id_v1';

  /// Developer Mode unlocked in release builds via secret gesture.
  static const developerModeUnlocked = 'developer_mode_unlocked_v1';

  /// DevTools only: skip Halo FW mismatch → OTA so experimental builds can connect.
  /// Default false — production check unchanged.
  static const haloFirmwareCheckBypass = 'halo_firmware_check_bypass_v1';

  /// Halo OPTIONS: blank OLED (power_save) during TTS for loudness A/B.
  /// Default false — speech layout + wave unchanged.
  static const haloTtsDisplayOff = 'halo_tts_display_off_v1';

  /// Last successful Halo-connected report (epoch ms), suffixed with
  /// `<userId>|<EUI>`: the 6-hour report window survives app restarts.
  static const String haloConnectedReportedAtPrefix =
      'halo_connected_reported_at_v1:';

  /// Halo OPTIONS: on-glass HUD text size (8–16). Default 8.
  static const String haloHudFontSize = 'halo_hud_font_size_v1';

  /// Dev Tools: speaker.start gain=12 A/B (default false → gain=6).
  static const haloTtsGain12 = 'halo_tts_gain12_v1';

  /// Dev Tools: record logs in a release / TestFlight build (default false).
  /// Release is otherwise [Level.OFF], so a tester run captures nothing.
  static const releaseLogCapture = 'release_log_capture_v1';

  /// Dev Tools: Halo TTS PCM conditioner makeup gain (dB). Default 15.
  /// Boost 100–150% writes +15 → +24 here.
  static const haloTtsMakeupGainDb = 'halo_tts_makeup_gain_db_v1';

  /// Dev Tools: save the last Halo TTS reply PCM as a WAV (default false).
  static const haloTtsCaptureLastReply = 'halo_tts_capture_last_reply_v1';

  /// Dev Tools: run GLiNEREL on captured-speech lines and send the
  /// `glinerel-v1` block with each line (default false). Read only when
  /// [capturedSpeechNlpMode] was never saved (Immediate when true).
  static const capturedSpeechNlp = 'captured_speech_nlp_v1';

  /// Dev Tools: GLiNEREL mode — `off`, `immediate` (tag each line before it
  /// is sent) or `later` (keep lines on disk, tag and send when idle).
  static const capturedSpeechNlpMode = 'captured_speech_nlp_mode_v1';

  // ───────────────────────────────────────────────────────────────────────
  // Audio / Media
  // ───────────────────────────────────────────────────────────────────────
  static const audioOutputRoute = 'audioOutputRoute';
  static const haloSpeakerVolume = 'halo_speaker_volume';
  static const photosEnabled = 'photosEnabled';
  static const photoIntervalSeconds = 'photoIntervalSeconds';

  // ───────────────────────────────────────────────────────────────────────
  // On-device AI (VAS / VLM)
  // ───────────────────────────────────────────────────────────────────────

  /// Dev-tools voice pipeline override (`auto` | `hybridListening` |
  /// `fullOnDevice`). See `VasModeOverride`.
  static const vasModeOverride = 'vasModeOverride';

  /// On-device voice `language` token (e.g. `english`, `french`).
  static const onDeviceTtsLanguage = 'onDeviceTtsLanguage';

  /// On-device speech speed (`speed_factor`), 1.0–1.3.
  static const onDeviceTtsSpeed = 'onDeviceTtsSpeed';
  static const vlmEncodingEnabled = 'vlmEncodingEnabled';
  static const vlmSceneGateEnabled = 'vlmSceneGateEnabled';
  static const vlmSceneChangeThreshold = 'vlmSceneChangeThreshold';
  static const vlmCaptionEmbeddingEnabled = 'vlmCaptionEmbeddingEnabled';
  static const vlmEmbeddingUploadEnabled = 'vlmEmbeddingUploadEnabled';

  /// Dev-tools vision tier: `rawOnly` | `captionClip` | `captionClipGemma`.
  static const vlmPipelineTier = 'vlmPipelineTier';
  static const realtimeInterruption = 'realtimeInterruptionEnabled';

  /// Phone AEC preference (`off` | `builtin`).
  static const aecMode = 'aecMode';

  /// iOS phone mic from the shared voice-processing engine (mic + TTS on
  /// one engine) vs the `record` plugin. Developer Tools A/B, default off.
  /// New key: an old stored `true` must not keep the engine on.
  static const phoneVoiceEngineEnabled = 'phoneVoiceEngineOptIn';

  /// Dev Tools speaker lab (live SID). Default off.
  static const speakerLabDebugEnabled = 'speakerLabDebugEnabled';

  /// Memory notes: Nemotron live stream per note (true, default) or
  /// offline per finished clip (false). Developer Tools A/B.
  static const notesDiarizationLive = 'notesDiarizationLive';

  /// Live notes: Whisper preview paints words as they are spoken
  /// (true, default); off = text appears only when Nemotron commits.
  static const notesLivePreview = 'notesLivePreview';

  /// When true, Developer Tools buffers mic PCM during TTS for WAV export.
  static const vasMicAnalyzerRecordingEnabled =
      'vasMicAnalyzerRecordingEnabled';

  /// Live level/VAD/WW monitor in Developer Tools (aec_compare-style).
  static const vasMicPipelineMonitorEnabled = 'vasMicPipelineMonitorEnabled';

  /// Seconds of VAD silence before phone sends device standby (dev override).
  static const standbySilenceTimeoutSec = 'standbySilenceTimeoutSec';

  /// Developer Tools "Turn patience" level (1 = shipped Smart Turn timing).
  static const turnPatienceLevel = 'turnPatienceLevel';

  /// When true, Halo restarts mic immediately on AAD/button/tap wake from standby.
  static const standbyListenOnWake = 'standbyListenOnWake';

  /// Revision stamp for silent VAS model prefetch (invalidates per-model flags).
  static const modelPrefetchRevisionStamp = 'modelPrefetchRevisionStamp';

  static const modelPrefetchVadDisk = 'modelPrefetchVadDisk';
  static const modelPrefetchWakeWordDisk = 'modelPrefetchWakeWordDisk';
  static const modelPrefetchSmartTurnDisk = 'modelPrefetchSmartTurnDisk';
  static const modelPrefetchWhisperDisk = 'modelPrefetchWhisperDisk';
  static const modelPrefetchSpeakerIdDisk = 'modelPrefetchSpeakerIdDisk';
  static const modelPrefetchTtsDisk = 'modelPrefetchTtsDisk';
  static const modelPrefetchVlmDisk = 'modelPrefetchVlmDisk';
  static const modelPrefetchClipDisk = 'modelPrefetchClipDisk';
  static const modelPrefetchGemmaDisk = 'modelPrefetchGemmaDisk';
  static const modelPrefetchNemotronDisk = 'modelPrefetchNemotronDisk';
  static const modelPrefetchGlinerelDisk = 'modelPrefetchGlinerelDisk';

  /// When the user last chose "Keep going" on the Low Power Mode / Battery
  /// Saver prompt (ms since epoch): it stays quiet for a while after.
  static const lowPowerVoiceKeepGoingAtMs = 'lowPowerVoiceKeepGoingAtMs';

  /// Revision stamp for cached HF size estimates (paired with byte keys).
  static const modelPrefetchSizeRevisionStamp =
      'modelPrefetchSizeRevisionStamp';

  static const modelPrefetchTotalBytesEstimate =
      'modelPrefetchTotalBytesEstimate';

  /// JSON map of ModelId.name → bytes.
  static const modelPrefetchPerModelBytesJson =
      'modelPrefetchPerModelBytesJson';

  // ───────────────────────────────────────────────────────────────────────
  // LiveKit Transcription Sessions
  // ───────────────────────────────────────────────────────────────────────
  static const livekitToken = 'livekitToken';
  static const lkSessionIds = 'lk_session_ids';
  static const lkSessionPrefix = 'lk_session_';
  static const lkLastTab = 'chatLogs_last_tab';
  static const lkLastSession = 'chatLogs_last_session';
  static const lkLastSelectionUser = 'lk_last_session_user_selected';

  // ───────────────────────────────────────────────────────────────────────
  // Legacy profile user id key (cleared on logout; do not write new values)
  // ───────────────────────────────────────────────────────────────────────
  static const profileUserId = 'profile_user_id';

  /// Last authenticated user id (offline splash); prefer [SecureTokenStorage].
  static const cachedUserId = 'cached_user_id';

  /// Lean identity snapshot (legacy; migrated into [cachedUserProfile]).
  static const cachedUserIdentity = 'cached_user_identity_v1';

  /// Full [UserProfileDetail] JSON for cold-start hydration (equality-gated writes).
  static const cachedUserProfile = 'cached_user_profile_v1';

  // ───────────────────────────────────────────────────────────────────────
  // Auth & Onboarding
  // ───────────────────────────────────────────────────────────────────────
  /// Last successful login (MMKV). Pair with refresh token in secure storage.
  static const sessionLoggedIn = 'session_logged_in';

  /// Written once per app install (MMKV). Missing after reinstall → wipe orphan Keychain.
  static const appInstallMarker = 'app_install_marker_v1';

  static const userAcceptedTerms = 'userAcceptedTerms';
  static const hasCompletedOnboarding = 'hasCompletedOnboarding';
  static const permissionModalPrompted = 'permission_modal_prompted_v1';
  static const permissionServiceAutoPrompted =
      'permission_service_auto_prompted_v1';

  /// In-app permission consent sheet completed (pre-consent, not OS prompts).
  static const permissionConsentSheetCompleted =
      'permission_consent_sheet_completed_v1';

  /// Cloud AI sharing allowed on this phone (pre-login sheet; App Review
  /// 5.1.1/5.1.2). Device-local: kept across sign-out, cleared on withdraw.
  static const cloudAiConsentAccepted = 'cloud_ai_consent_accepted_v2';

  /// Ask / Make / Play welcome seen on this phone. Device-local: shown once
  /// per install, before consent and login.
  static const welcomeIntroSeen = 'welcome_intro_seen_v1';

  static const permissionConsentNotificationsOptIn =
      'permission_consent_notifications_opt_in_v1';
  static const permissionConsentBluetoothOptIn =
      'permission_consent_bluetooth_opt_in_v1';
  static const permissionConsentMicrophoneOptIn =
      'permission_consent_microphone_opt_in_v1';
  static const permissionConsentLocationOptIn =
      'permission_consent_location_opt_in_v1';

  /// Soft location denials seen by the gate — escalates to the hard blocker.
  static const locationGateDenyCount = 'location_gate_deny_count_v1';

  /// Player chose "Not now" on the location card — the app runs without
  /// location until it is granted (then this is cleared).
  static const locationGateDismissed = 'location_gate_dismissed_v1';

  static const onboardingBundlePrefix = 'user_onboarding_v1_';

  /// Pending hatch naming payload (inbox id + optional scenario) for cold start.
  static const pendingGenesisHatchNaming = 'pending_genesis_hatch_naming_v1';

  /// First-run guide step (talk → note → hatch → meet NPC), per user id.
  static const firstRunGuidePrefix = 'first_run_guide_v1_';

  /// Lesson the hatch cut off (talkToNoa / voiceNote), resumed after naming.
  static const firstRunGuideResumePrefix = 'first_run_guide_resume_v1_';

  /// A hatch refused as too like a known character (JSON: message, steps),
  /// per user id, until the answers are changed and the hatch restarts.
  static const firstRunGuideRefusalPrefix = 'first_run_guide_refusal_v1_';

  /// Account that started on the short first run (no page tours: Genesis →
  /// setup → lessons → MiniApps → map card), per user id. Accounts that
  /// started the older tour-first run never get it and keep that order.
  static const firstRunShortOrderPrefix = 'first_run_short_order_v1_';

  /// When the short first run started (ISO-8601 UTC), per user id.
  static const firstRunShortOrderStartedAtPrefix =
      'first_run_short_order_started_at_v1_';

  /// Home "Getting started" checklist (short first run), per user id: ticked
  /// items (comma-separated names) and "Hide" tapped.
  static const gettingStartedDonePrefix = 'getting_started_done_v1_';
  static const gettingStartedDismissedPrefix = 'getting_started_dismissed_v1_';

  /// Post-hatch coach window closed (the retired "Characters" coach's flag,
  /// kept: it still ends the Play coach's window), per user id.
  static const charactersCoachSeenPrefix = 'characters_coach_seen_v1_';

  /// 👾 (Play) coach seen, per user id.
  static const playCoachSeenPrefix = 'play_coach_seen_v1_';

  /// Home dock: the player has swiped up on 👋 to type once, so the
  /// "Swipe up to type" hint is no longer shown (this phone).
  static const homeTypeHintSeen = 'home_type_hint_seen_v1';

  /// Newest daily chapter the player has opened (this phone), so a newer
  /// one puts the dot on 👾.
  static const worldChapterSeenId = 'world_chapter_seen_id_v1';

  /// Mini-app "Show result on Halo" switched off, per program id. Absent =
  /// on (the default), so existing apps get it without a migration.
  static const miniAppHaloResultOffPrefix = 'miniapp_halo_result_off_v1_';

  /// Last build mode picked in the mini-app create sheet: `quick` or
  /// `studio` (this phone). Absent = quick.
  static const miniAppBuildMode = 'miniapp_build_mode_v1';

  /// Last view picked in the mini-app editor: `steps` or `flow` (this
  /// phone). Absent = steps.
  static const miniAppEditorView = 'miniapp_editor_view_v1';

  // ───────────────────────────────────────────────────────────────────────
  // User Prefs Blob (unified deep-merge tree)
  // ───────────────────────────────────────────────────────────────────────
  static const userPrefsBlob = 'user_prefs_blob';

  // ───────────────────────────────────────────────────────────────────────
  // Programs / Expansion Preferences
  // ───────────────────────────────────────────────────────────────────────
  static const userExpansionPreferences = 'user_expansion_preferences';
  static const expansionPreferencesLegacy = 'category_expansion_prefs';

  // ───────────────────────────────────────────────────────────────────────
  // User Service (local preference backup keys)
  // ───────────────────────────────────────────────────────────────────────
  static const userDeviceIds = 'user_device_ids';
  static const userTunePrompt = 'user_tune_prompt';
  static const userTuneTemperature = 'user_tune_temperature';
  static const userTuneLength = 'user_tune_length';
  static const userTextToSpeech = 'user_text_to_speech';
  static const userPromptless = 'user_promptless';
  static const userCustomServer = 'user_custom_server';
  static const userApiEndpoint = 'user_api_endpoint';
  static const userApiHeader = 'user_api_header';
  static const userApiToken = 'user_api_token';

  // ───────────────────────────────────────────────────────────────────────
  // Device mode (Phone vs Halo)
  // ───────────────────────────────────────────────────────────────────────
  static const glasslessMode = 'glasslessMode';

  // ───────────────────────────────────────────────────────────────────────
  // Map presence (separate global / local buckets)
  // ───────────────────────────────────────────────────────────────────────
  /// Legacy single blob (cleared on migrate).
  static const mapPresenceUsers = 'map_presence_users_v1';

  /// Ordered user-id index for global map presence.
  static const mapPresenceGlobalIds = 'map_presence_global_ids_v1';

  /// Ordered user-id index for local map presence (nearby + NPCs).
  static const mapPresenceLocalIds = 'map_presence_local_ids_v1';

  /// Prefix for per-user global JSON rows: `$prefix$userId`.
  static const mapPresenceGlobalUserPrefix = 'map_presence_global_u_';

  /// Prefix for per-user local JSON rows: `$prefix$userId`.
  static const mapPresenceLocalUserPrefix = 'map_presence_local_u_';

  /// NPC user ids with a live invite — the only thing that shows their `!`.
  static const mapPresenceNpcInviteIds = 'map_presence_npc_invite_ids_v1';

  /// JSON list of [MapPresenceCluster] for the global bucket.
  static const mapPresenceGlobalClusters = 'map_presence_global_clusters_v1';

  /// Last good GPS fix for map cold-start (avoid hardcoded default country).
  static const mapLastKnownLat = 'map_last_known_lat_v1';
  static const mapLastKnownLng = 'map_last_known_lng_v1';

  // ───────────────────────────────────────────────────────────────────────
  // Friend relationships (WS/FCM local patches — no full list refetch)
  // ───────────────────────────────────────────────────────────────────────
  /// Map of userId → FriendRequestStatus.name
  static const friendRelationshipOverrides = 'friend_relationship_overrides_v1';

  /// Map of friendRequestId → userId (for rejected events with only requestId)
  static const friendRequestIdIndex = 'friend_request_id_index_v1';

  // ───────────────────────────────────────────────────────────────────────
  // App update (soft dismiss per latest version/build)
  // ───────────────────────────────────────────────────────────────────────

  /// Soft-update dismiss target (`latestVersion+latestBuild`, e.g. `1.6.0+150`).
  static const appUpdateSoftDismissedTarget =
      'app_update_soft_dismissed_target_v1';

  /// Last agent-reported daily quota (`QuotaSnapshot` JSON), kept across
  /// LiveKit sessions and app restarts so the gauge never drops to 0%.
  static const quotaSnapshot = 'quota_snapshot_v1';

  /// Server this install last ran against (`NoaApiTarget.name`). A change
  /// (dev ↔ prod flavour on the same bundle ID) triggers a fresh start.
  static const apiEnvironment = 'api_environment_v1';
}
