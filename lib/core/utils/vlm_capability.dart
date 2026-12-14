import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/vas_capability.dart';

/// Runtime gate for on-device LFM VLM captioning (iOS 18+ / Android VAS, Halo).
abstract final class VlmCapability {
  VlmCapability._();

  static const int _minimumIosMajor = 18;

  static bool? _cachedIos18OrNewer;

  /// Phone mode blocks VLM load and captioning (synced from [GlasslessModeNotifier]).
  static bool _blockedByPhoneMode = false;

  /// Warm iOS version cache — call from [main] on iOS before photo capture.
  static Future<void> warmCache() async {
    await _resolveIos18OrNewer();
  }

  /// Synchronous check after [warmCache]. Returns false if not yet warmed.
  static bool get isIos18OrNewer => _cachedIos18OrNewer ?? false;

  /// OS / platform support — ignores phone mode and connected device.
  ///
  /// iOS: 18+. Android: Snapdragon 8 Gen 2+ with LFM2.5-VL NPU engines
  /// (`lfm2-vl`). CLIP/Gemma use the same platform gate when HW is OK.
  static bool get isPlatformVlmCapable {
    if (Platform.isAndroid) {
      return OnDeviceAiCapability.isVlmHardwareSupportedSync();
    }
    if (!Platform.isIOS) {
      return false;
    }
    return isIos18OrNewer;
  }

  /// Synced when Phone / Halo mode changes (see [GlasslessModeNotifier]).
  static void setBlockedByPhoneMode(bool blocked) {
    _blockedByPhoneMode = blocked;
  }

  static Future<bool> _resolveIos18OrNewer() async {
    if (!Platform.isIOS) {
      _cachedIos18OrNewer = false;
      return false;
    }
    if (_cachedIos18OrNewer != null) {
      return _cachedIos18OrNewer!;
    }
    try {
      final ios = await DeviceInfoPlugin().iosInfo;
      final major = int.tryParse(ios.systemVersion.split('.').first) ?? 0;
      _cachedIos18OrNewer = major >= _minimumIosMajor;
      return _cachedIos18OrNewer!;
    } catch (_) {
      _cachedIos18OrNewer = false;
      return false;
    }
  }

  /// True when this device can run on-device VLM captioning or load VLM.
  static bool isSupported([BrilliantDevice? device]) {
    if (_blockedByPhoneMode) {
      return false;
    }
    if (!isPlatformVlmCapable) {
      return false;
    }
    return VasCapability.isSupported(device);
  }
}
