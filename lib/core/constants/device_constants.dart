/// Canonical device protocol constants for Frame/Halo.
///
/// Source of truth for control and data flags used across the app.
/// Keep these in sync with SDK (`frame_msg`) and device Lua.
library;

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Control/message flags (Phone -> Device) and generic responses.
class DeviceControlFlags {
  // Phone -> Device
  static const int startTap = 0x10;
  static const int startListening = 0x11;
  static const int stopListening = 0x12;
  static const int stopTap = 0x13;
  static const int capture = 0x14;

  // Version / housekeeping
  static const int checkFirmwareVersion = 0x16;
  static const int checkScriptVersion = 0x17;

  // Generic messaging (Phone <-> Device)
  static const int messageResponse = 0x20;
  static const int imageResponse = 0x21;
  static const int singleData = 0x22;
  static const int holdResponse = 0x23;
}

/// Data stream flags (Device -> Phone).
class DeviceDataFlags {
  // Audio stream
  static const int audioNonFinal = 0x05; // chunk
  static const int audioFinal = 0x06; // final chunk

  // Photo stream
  static const int photoNonFinal = 0x07; // chunk
  static const int photoFinal = 0x08; // final chunk

  // Sensors / metrics
  static const int tapEvent = 0x09;
  static const int imuData = 0x0A;
  static const int clickEvent = 0x0B;

  /// Periodic battery level report from device Lua.
  /// Payload: `[0x0c, percent]` or `[0x0c, percent, charging]` (charging 0/1).
  static const int batteryStatus = 0x0C;
  static const int autoExposureResult = 0x11;
  static const int meteringData = 0x12;

  // Misc
  static const int luaOutput = 0x01;
  static const int keepalive = 0xFE;
}

/// Wakeup source byte appended to [DeviceDataFlags.keepalive] packets from Halo.
/// Halo microphone gain range for the Dev Tools A/B control.
///
/// Firmware accepts -10..10; 3 is the shipped default in `main.lua`. The wire
/// byte is offset by 10 because [TxCode] packs an unsigned byte.
abstract final class HaloMicGain {
  HaloMicGain._();

  static const int min = -10;
  static const int max = 10;
  static const int defaultGain = 3;

  static int wireByte(int gain) => gain.clamp(min, max) + 10;
}

/// Halo speaker energy budget (`speaker.start` budget, FW >= 0.8.9) for the
/// Dev Tools control. Firmware accepts 10..100; 50 is the shipped default
/// in `main.lua` (higher made the frame vibrate at full volume).
abstract final class HaloSpeakerBudget {
  HaloSpeakerBudget._();

  static const int min = 10;
  static const int max = 100;
  static const int defaultBudget = 50;

  /// Dev Tools step per tap.
  static const int step = 5;
}

/// Dev Tools firmware AEC A/B on Halo FW >= 0.8.18
/// (`frame.microphone.aec_tune`). Wire value = [index].
enum HaloAecTune {
  /// What ships: firmware defaults. From 0.8.19 the firmware scales the
  /// wearer-voice gate by the mic gain itself.
  defaults('Defaults'),

  /// 0.8.17 gate, suppressor and ceiling values, with its 160 ms mid-reply
  /// re-arm (gain-1 referenced from 0.8.19, so not an exact 0.8.17 replay).
  fw0817('0.8.17'),

  /// One development Halo (unit 04) with gate_kappa 0.40. Tuned to that unit
  /// only; a strongly coupled unit opens on echo with it.
  halo04Kappa040('κ 0.40');

  const HaloAecTune(this.label);

  final String label;
}

abstract final class StandbyKeepaliveSource {
  StandbyKeepaliveSource._();

  static const int timeout = 0;
  static const int aad = 1;
  static const int button = 2;
  static const int tap = 3;
  static const int bt = 4;

  /// Unplug from charger while in charging-hold standby.
  static const int charger = 5;

  static String label(int source) {
    switch (source) {
      case timeout:
        return 'timeout';
      case aad:
        return 'aad';
      case button:
        return 'button';
      case tap:
        return 'tap';
      case bt:
        return 'bt';
      case charger:
        return 'charger';
      default:
        return 'unknown($source)';
    }
  }

  /// User-initiated wake sources that should complete phone-side standby exit.
  static bool isUserWake(int source) {
    return source == aad ||
        source == button ||
        source == tap ||
        source == bt ||
        source == charger;
  }

  /// Heartbeat-only keepalive — must not trigger phone wake.
  ///
  /// [timeout] is sent while the device remains in the standby loop (BLE
  /// disconnected). [bt] is sent only from [finish_standby_wake] when the
  /// standby timer fires while BLE is connected — a full device wake, not a
  /// heartbeat (see `assets/lua/src/main.lua` timeout branch).
  static bool isHeartbeatOnly(int source) {
    return source == timeout;
  }

  /// True when the keepalive source byte indicates AAD/mic wake (0xFE payload).
  static bool isAadKeepaliveSource(int source) {
    return source == aad;
  }

  /// True when Lua [frame.wakeup_source()] or keepalive string indicates AAD/mic wake.
  /// Mirrors [keepalive_source_byte] in `assets/lua/src/main.lua`.
  static bool isAadWakeupSource(String source) {
    final s = source.toLowerCase();
    if (s.contains('aad')) {
      return true;
    }
    if (s.contains('audio')) {
      return true;
    }
    if (s.contains('microphone')) {
      return true;
    }
    if (s.contains('mic')) {
      return true;
    }
    return false;
  }
}

/// Photo/camera defaults and mappings shared across the app.
class DevicePhotoDefaults {
  // Default square capture resolutions per device family
  static const int frameResolution = 720;
  static const int haloResolution = 640;

  // Quality labels accepted by RxPhoto (frame_msg)
  static const String qualityVeryLow = 'VERY_LOW';
  static const String qualityLow = 'LOW';
  static const String qualityMedium = 'MEDIUM';
  static const String qualityHigh = 'HIGH';
  static const String qualityVeryHigh = 'VERY_HIGH';

  // Mapping: 0..4 => VERY_LOW, LOW, MEDIUM, HIGH, VERY_HIGH
  static const List<String> qualityNamesByIndex = <String>[
    qualityVeryLow,
    qualityLow,
    qualityMedium,
    qualityHigh,
    qualityVeryHigh,
  ];

  // Set global default photo quality (temporary: LOW for bandwidth)
  static const String defaultQualityLevel = qualityLow; // 'LOW'
  static const int defaultQualityIndex = 1; // LOW (0..4 => VERY_LOW..VERY_HIGH)

  static String nameForIndex(int index) {
    if (index < 0 || index >= qualityNamesByIndex.length) return qualityMedium;
    return qualityNamesByIndex[index];
  }

  static int indexForName(String name) {
    final idx = qualityNamesByIndex.indexOf(name.toUpperCase());
    return idx == -1 ? 2 : idx; // default to MEDIUM
  }
}

/// Bluetooth service UUIDs for Frame/Halo devices.
///
/// These UUIDs are used for device identification, service discovery,
/// and system-level device queries on iOS and Android.
class DeviceServiceUuids {
  /// Frame/Halo primary service UUID.
  ///
  /// This is the main GATT service UUID advertised by Frame and Halo devices.
  /// Used for:
  /// - Device identification during scanning
  /// - Service discovery after connection
  /// - System device queries (iOS CoreBluetooth)
  /// - Filtering scan results to Frame/Halo devices only
  static final Guid frameServiceGuid = Guid(
    '7a230001-5475-a6a4-654c-8431f6ad49c4',
  );
}
