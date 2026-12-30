import 'dart:async';
import 'dart:convert';

import 'package:brilliant_ble/brilliant_bluetooth_exception.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_dfu_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:mcumgr_flutter/mcumgr_flutter.dart' as mcumgr;
import 'package:noa/controllers/display/tx_hud_chrome.dart';
import 'package:noa/controllers/display_controller.dart' show HaloLayout;
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/firmware_versions.dart';
import 'package:noa/core/constants/halo_battery_constants.dart';
import 'package:noa/core/constants/halo_hud_font.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/halo_battery_status_parser.dart';
import 'package:noa/core/utils/halo_charging_probe_frames.dart';
import 'package:noa/core/utils/halo_ota_battery_gate.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/audio/lc3/lc3_encoder_service.dart';
import 'package:noa/features/audio/lc3/lc3_packet_pacer.dart';
import 'package:noa/features/audio/loudness/halo_volume_loudness_map.dart';
import 'package:noa/features/audio/loudness/tts_pcm_conditioner.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/utils/bluetooth_retry_helper.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/notifications/services/local_notification_service.dart';
import 'package:noa/features/profile/providers/halo_volume_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/models/device_version_info.dart';
import 'package:noa/services/ble_gatt_busy_retry.dart';
import 'package:noa/services/brilliant_script_upload.dart';
import 'package:noa/services/dfu_service.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/halo_connection_reporter.dart';
import 'package:noa/services/halo_firmware_updater.dart';
import 'package:noa/services/script_manager.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/standby_wake_recorder.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:noa/services/halo_wake_fault.dart';

part 'device/device_audio_section.dart';
part 'device/device_controller_core.dart';
part 'device/device_firmware_section.dart';
part 'device/device_protocol_section.dart';
part 'device/device_scripts_section.dart';
part 'device/device_setup_section.dart';
part 'device_controller.freezed.dart';
part 'device_controller.g.dart';

final _log = Logger("DeviceController");

/// Result from device probe operation
class ProbeResult {
  final bool responded;
  final String? firmwareVersion;
  final String? appVersion;
  final String? pkgVersion;

  /// The Halo's EUI-64 from the version reply (null on older scripts).
  final String? eui;

  ProbeResult({
    required this.responded,
    this.firmwareVersion,
    this.appVersion,
    this.pkgVersion,
    this.eui,
  });

  bool get hasVersions =>
      firmwareVersion != null && appVersion != null && pkgVersion != null;
}

bool _scriptHashesMatch(String? deviceHash, String? localHash) {
  if (localHash == null || deviceHash == null) {
    return localHash == deviceHash;
  }
  return deviceHash.toLowerCase() == localHash.toLowerCase();
}

// ScriptFile is now imported from bluetooth_service.dart

// Protocol flags - extracted from AppLogicModel
class DeviceProtocolFlags {
  static const int checkFwVersionFlag = 0x16;
  static const int checkScriptVersionFlag = 0x17;
  static const int messageResponseFlag = 0x20;
  static const int singleDataFlag = 0x22;
  static const int holdResponseFlag = 0x23;
  static const int startListeningFlag = 0x11;
  static const int stopListeningFlag = 0x12;
  static const int startTapClickFlag =
      0x10; // Enable tap/click detection (Frame & Halo)
  static const int stopTapClickFlag =
      0x13; // Disable tap/click detection (Frame & Halo)
  static const int captureFlag = 0x14;
  static const int startPlaybackFlag = 0x40;
  static const int stopPlaybackFlag = 0x41;
  static const int standbyFlag = 0x42;
  static const int haloSpeakerVolumeBase = 0x80;
  static const int startRecordingFlag = 0x18;
  static const int stopRecordingFlag = 0x19;
  static const int textSpriteFlag = 0x50;
  static const int clearTextSpriteFlag = 0x51;
  static const int imageSpriteFlag = 0x52;
  static const int clearImageSpriteFlag = 0x53;
  static const int setLayoutFlag = 0x60;
  static const int panXBaseFlag = 0x63;

  static const int panYBaseFlag = 0xE5;
  static const int getPanFlag = 0xFA;

  static const int speechWaveFlag = 0x70;

  /// On-device light status text (Lua `frame.display.text`), TxCode like speech wave.
  /// 0=clear, 1=Say Hey Noa, 2=Listening..., 3=Thinking...
  static const int lightStatusFlag = 0x71;

  /// OLED power_save during TTS A/B (TxCode: 1=off/power_save, 0=wake).
  static const int displayPowerSaveFlag = 0x72;

  /// Per-stream speaker gain for FW >= 0.8.9 (TxCode value = gain 0–12).
  static const int speakerGainFlag = 0x73;

  /// Per-stream speaker budget (mA). 50 default; 90 when display-off A/B.
  static const int speakerBudgetFlag = 0x74;

  /// On-glass HUD text cell 8–16 (Lua [plain_text_view]). Default 8.
  static const int hudFontFlag = 0x75;

  /// Dev Tools Halo mic gain A/B. TxCode value = gain + 10 (0–20 ⇒ -10..10).
  /// Lua restarts the live AI mic with the new gain. Never persisted.
  static const int micGainFlag = 0x76;

  /// Dev Tools firmware AEC A/B (FW >= 0.8.18). TxCode value = [HaloAecTune]
  /// index. Never persisted; the script resets the firmware to defaults.
  static const int aecTuneFlag = 0x77;

  /// Avatar cache slot: ISB wire format (0x52 payloads) that Lua keeps across
  /// layout switches. Lua prints `AVC:ok` when the last strip lands.
  static const int avatarCacheFlag = 0x54;

  /// `[utf8 text...]` → EncounterLayout with the cached avatar (+ text when
  /// non-empty) in one packet. Lua prints `AVC:shown`, or `AVC:none` when
  /// nothing is cached.
  static const int showAvatarFlag = 0x55;

  /// `[utf8 text...]` → gold "+XP" coin rising from the bottom, drawn over
  /// the current layout in Lua; the layout repaints when it ends.
  static const int xpBurstFlag = 0x56;

  /// `[action byte]` 0 = direction, 1 = raw → Lua prints one Motion Sensor
  /// reading as `IMU:{json}` (`IMU:error ...` when the sensor fails). A REPL
  /// string is never read while `main.lua` holds Halo's Lua VM.
  static const int imuReadFlag = 0x57;

  /// `[font u8 8|16|24|32][rows u8][ascii words...]` → Lua TeleprompterLayout
  /// (code 7) with the script laid out; no words leaves it for TextLayout.
  /// Lua prints `TPS:<word count>`.
  static const int teleprompterScriptFlag = 0x58;

  /// `[word hi][word lo]` → 1-based current Teleprompter word (0 = none).
  /// Lua repaints only the words whose colour changed.
  static const int teleprompterCursorFlag = 0x59;

  /// Live Captions / Live Translator screen → Lua CaptionsLayout (code 8):
  /// `[font][x][y][w][h][line h][n]` then n x `[kind][len][ascii]`; font 0
  /// leaves it for TextLayout.
  static const int captionsScreenFlag = 0x5A;
}

// Device update state
enum DeviceUpdateStatus {
  unknown,
  checking,
  upToDate,
  updateAvailable,
  updating,
  error,
}

// Script upload state
enum ScriptUploadStatus { idle, checking, uploading, completed, error }

// Device State - manages all device-specific operations
@freezed
sealed class DeviceState with _$DeviceState {
  const factory DeviceState({
    @Default(DeviceUpdateStatus.unknown) DeviceUpdateStatus firmwareStatus,
    @Default(ScriptUploadStatus.idle) ScriptUploadStatus scriptStatus,
    @Default(0.0) double uploadProgress,
    @Default(0.0) double scriptProgress,
    @Default("") String currentFirmwareVersion,
    @Default("") String currentScriptVersion,
    @Default(false) bool isLuaRunning,
    @Default({}) Set<String> hardwareFaults,
    @Default(false) bool isDFUMode,
    @Default(false) bool isLuaMessageListenerActive,
    @Default(false) bool isPostFirmwareUpdate,
    @Default("") String lastLuaMessage,
    @Default(0) int luaMessageCount,
    @Default(null) String? currentUploadingScript,
    String? lastError,

    /// Last reported Halo battery percent (0–100) from BLE `0x0C` updates.
    int? batteryPercent,
    DateTime? batteryUpdatedAt,

    /// True when the latest `0x0C` packet included a non-zero charging byte.
    @Default(false) bool isCharging,

    /// Halo needs a firmware update but the battery rule blocks it
    /// (< 20 % and not charging, or battery not reported yet).
    @Default(false) bool haloOtaWaitingForBattery,
    BrilliantDevice? device,
    BrilliantDfuDevice? dfuDevice,
  }) = _DeviceState;
}

// DeviceController - manages all device-specific operations
@Riverpod(keepAlive: true)
class DeviceController extends _$DeviceController
    with
        DeviceControllerCore,
        DeviceControllerAudioOps,
        DeviceControllerProtocolOps,
        DeviceControllerFirmwareOps,
        DeviceControllerScriptsOps,
        DeviceControllerSetupOps {
  /// Halo downlink LC3 — must match `frame.speaker.start` in `assets/lua/src/main.lua`.
  static const int haloSpeakerLc3SampleRateHz = 16000;
  static const int haloSpeakerLc3Bitrate = 32000;
  static const int haloSpeakerLc3FrameDurationUs = 10000;

  /// Riverpod requires [build] on the annotated class (not only on mixins).
  @override
  DeviceState build() => buildDeviceState();
}
