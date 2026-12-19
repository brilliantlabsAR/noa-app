import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/services/package_version_service.dart';

final _log = Logger("FirmwareVersions");

/// Firmware version constants for Frame and Halo devices
class DeviceFirmwareVersions {
  // Local firmware versions
  static const String frameFirmwareVersion = "v25.080.0838";

  static const String haloFirmwareVersion = "0.8.36";

  // Dynamic script version loaded from Lua module (frame_msg side)
  static String _scriptVersion = "unknown";
  static String get scriptVersion => _scriptVersion;

  // Load frame_msg script version using hardcoded PackageVersionService
  static Future<void> loadScriptVersion() async {
    try {
      final commit = await PackageVersionService.getFrameMsgCommit();
      _scriptVersion = commit;
      _log.info(
        "Loaded frame_msg script version (hardcoded) = $_scriptVersion",
      );
    } catch (e) {
      _log.warning("Failed to get frame_msg version: $e");
      _scriptVersion = "unknown";
    }
  }

  /// Known Lua startup / REPL noise that must never be treated as a version.
  static const _luaNoisePatterns = [
    'app started',
    'button armed',
    'error executing',
    'failed to exit power save',
    'entering standby',
    'standby error',
    'interrupted',
  ];

  static final RegExp _haloVersionPattern = RegExp(r'^\d+\.\d+\.\d+(-\w+)?$');
  static final RegExp _frameVersionPattern = RegExp(r'^v\d+\.\d+\.\d+');

  /// Returns true when [version] is Lua startup noise, not a firmware string.
  static bool isLikelyLuaNoise(String version) {
    final lower = version.trim().toLowerCase();
    for (final noise in _luaNoisePatterns) {
      if (lower.contains(noise)) {
        return true;
      }
    }
    return false;
  }

  /// Returns true when [version] looks like a real device firmware string.
  static bool isValidFirmwareVersion(
    BrilliantDeviceType deviceType,
    String version,
  ) {
    final trimmed = version.trim();
    if (trimmed.isEmpty) {
      return false;
    }

    final lower = trimmed.toLowerCase();
    for (final noise in _luaNoisePatterns) {
      if (lower.contains(noise)) {
        return false;
      }
    }

    if (deviceType == BrilliantDeviceType.halo) {
      return _haloVersionPattern.hasMatch(trimmed);
    }
    if (deviceType == BrilliantDeviceType.frame) {
      return _frameVersionPattern.hasMatch(trimmed);
    }
    return false;
  }

  /// Dev Tools "Skip Halo firmware check": honored only while Developer Mode
  /// is active (debug / `dev` flavour, unlocked), so a stale ON never affects
  /// a store user. Default off.
  static bool get isHaloFirmwareCheckBypassed =>
      developerModeActive && UserPrefs().haloFirmwareCheckBypass;

  /// Check if the current firmware version matches the bundled version
  static Future<bool> isFirmwareUpToDate(
    BrilliantDeviceType deviceType,
    String currentFirmwareVersion, {
    String? currentCommitSha,
    bool forceRefresh = false,
  }) async {
    // Direct comparison against constants
    _log.info("[FirmwareVersions]deviceType: $deviceType");
    _log.info(
      "[FirmwareVersions]currentFirmwareVersion: $currentFirmwareVersion",
    );
    _log.info("[FirmwareVersions]frameFirmwareVersion: $frameFirmwareVersion");
    _log.info("[FirmwareVersions]haloFirmwareVersion: $haloFirmwareVersion");
    if (!isValidFirmwareVersion(deviceType, currentFirmwareVersion)) {
      _log.warning(
        '[FirmwareVersions] Cannot compare invalid firmware version: '
        '"$currentFirmwareVersion" — treating as unknown (no update)',
      );
      return true;
    }

    if (deviceType == BrilliantDeviceType.frame) {
      return currentFirmwareVersion == frameFirmwareVersion;
    } else if (deviceType == BrilliantDeviceType.halo) {
      // Dev Tools bypass: treat as up-to-date so experimental FW can connect.
      // Script upload / REPL setup still run.
      try {
        if (isHaloFirmwareCheckBypassed) {
          _log.warning(
            '[FirmwareVersions] Halo FW check BYPASSED (DevTools) — '
            'device=$currentFirmwareVersion bundled=$haloFirmwareVersion',
          );
          return true;
        }
      } catch (e) {
        _log.fine(
          '[FirmwareVersions] Bypass pref unavailable (treating as off): $e',
        );
      }
      return isHaloFirmwareUpToDate(
        currentFirmwareVersion,
        haloFirmwareVersion,
      );
    }
    return false;
  }

  /// Halo: exact match on `x.y.z` and optional suffix (e.g. `-debug`) is up to date.
  /// Older device → upgrade. Newer device → offer a one-patch downgrade when bundled
  /// [target] is one patch behind (e.g. device 0.8.5, [haloFirmwareVersion] 0.8.4).
  static bool isHaloFirmwareUpToDate(String device, String target) {
    final deviceParsed = parseHaloVersion(device);
    final targetParsed = parseHaloVersion(target);

    if (deviceParsed != null && targetParsed != null) {
      if (deviceParsed.major == targetParsed.major &&
          deviceParsed.minor == targetParsed.minor &&
          deviceParsed.patch == targetParsed.patch) {
        return deviceParsed.suffix == targetParsed.suffix;
      }
    }

    final cmp = compareSemver(device, target);
    if (cmp < 0) {
      return false;
    }
    if (cmp == 0) {
      return device.trim() == target.trim();
    }
    return !isOnePatchApart(device, target);
  }

  /// Parsed Halo firmware version: `0.8.5`, `0.8.5-debug`, etc.
  static ({int major, int minor, int patch, String suffix})? parseHaloVersion(
    String raw,
  ) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:-(.+))?$')
        .firstMatch(raw.trim());
    if (match == null) {
      return null;
    }

    return (
      major: int.parse(match.group(1)!),
      minor: int.parse(match.group(2)!),
      patch: int.parse(match.group(3)!),
      suffix: match.group(4) ?? '',
    );
  }

  /// Numeric `x.y.z` only — ignores Halo suffixes like `-debug`.
  static int compareSemverNumeric(String a, String b) {
    final aParsed = parseHaloVersion(a);
    final bParsed = parseHaloVersion(b);
    if (aParsed != null && bParsed != null) {
      if (aParsed.major != bParsed.major) {
        return aParsed.major.compareTo(bParsed.major);
      }
      if (aParsed.minor != bParsed.minor) {
        return aParsed.minor.compareTo(bParsed.minor);
      }
      return aParsed.patch.compareTo(bParsed.patch);
    }

    return compareSemver(a, b);
  }

  /// Same major.minor and patch numbers differ by exactly one (suffix ignored).
  static bool isOnePatchApart(String a, String b) {
    final aParsed = parseHaloVersion(a);
    final bParsed = parseHaloVersion(b);
    if (aParsed == null || bParsed == null) {
      return false;
    }
    if (aParsed.major != bParsed.major || aParsed.minor != bParsed.minor) {
      return false;
    }
    return (aParsed.patch - bParsed.patch).abs() == 1;
  }

  /// Compares `x.y.z` semver strings. Returns negative if [a] < [b], zero if
  /// equal, positive if [a] > [b].
  static int compareSemver(String a, String b) {
    final aParts = a.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final bParts = b.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final length = aParts.length > bParts.length
        ? aParts.length
        : bParts.length;

    for (var i = 0; i < length; i++) {
      final av = i < aParts.length ? aParts[i] : 0;
      final bv = i < bParts.length ? bParts[i] : 0;
      if (av != bv) {
        return av.compareTo(bv);
      }
    }
    return 0;
  }

  /// Get latest firmware version from local assets
  static Future<String?> getLatestFirmwareVersion(
    BrilliantDeviceType deviceType,
  ) async {
    if (deviceType == BrilliantDeviceType.frame) {
      return frameFirmwareVersion;
    }
    if (deviceType == BrilliantDeviceType.halo) {
      return haloFirmwareVersion;
    }
    return null;
  }

  /// Get firmware data from local assets
  /// Frame: Returns ZIP file (Nordic DFU format)
  /// Halo: Returns BIN file (mcumgr/SMP format)
  static Future<Uint8List?> getFirmwareData(
    BrilliantDeviceType deviceType,
  ) async {
    final version = await getLatestFirmwareVersion(deviceType);
    if (version == null) return null;

    String path;
    if (deviceType == BrilliantDeviceType.frame) {
      // Frame uses ZIP files for Nordic DFU
      path = 'assets/firmware/frame/firmware-$version.zip';
    } else {
      // Halo uses BIN files for mcumgr/SMP
      path = 'assets/firmware/halo/$version.bin';
    }

    try {
      final data = await rootBundle.load(path);
      return data.buffer.asUint8List();
    } catch (e) {
      _log.warning('Failed to load firmware asset $path: $e');
      return null;
    }
  }
}
