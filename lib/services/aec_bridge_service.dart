import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'aec_bridge_service.g.dart';

final _log = Logger('AecBridgeService');

/// Phone AEC preference + Halo mic session flag.
///
/// - **Phone / glassless:** [AecMode.builtin] enables OS AEC on capture
///   (`record` echoCancel + voiceCommunication / voiceChat).
/// - **Halo:** firmware AEC on-device; Dart does not process near/far-end PCM.
@Riverpod(keepAlive: true)
class AecBridgeService extends _$AecBridgeService {
  static const _bridge = MethodChannel(AecConstants.channelName);

  AecMode _mode = AecConstants.defaultAecModeForPlatform();

  /// Set by VAS / LiveKit when Halo device owns the mic path (not glassless).
  bool _haloMicSession = false;

  /// Forget/logout teardown: keep native forced off.
  bool _teardownSuspended = false;

  @override
  AecMode build() {
    final prefs = UserPrefs();
    _mode = prefs.aecMode;

    if (Platform.isAndroid || Platform.isIOS) {
      Future.microtask(syncNativeMode);
    }
    return _mode;
  }

  /// Force native AEC preference off until [clearTeardownSuspension].
  Future<void> suspendForSessionTeardown() async {
    _teardownSuspended = true;
    _haloMicSession = false;
    _log.info('[AEC] Suspended for session teardown — native forced off');
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    await _applyNativeMode(AecMode.off);
  }

  /// Clears the teardown gate only.
  void clearTeardownSuspension() {
    if (!_teardownSuspended) {
      return;
    }
    _teardownSuspended = false;
    _log.info('[AEC] Teardown suspension cleared');
  }

  AecMode get mode => _mode;

  /// True when Halo owns the mic path — firmware AEC.
  bool get isHaloMicSession => _haloMicSession;

  /// Call when Halo connects/disconnects or glassless toggles.
  Future<void> setHaloMicSession(bool active) async {
    if (_haloMicSession == active) {
      await syncNativeMode();
      return;
    }
    _haloMicSession = active;
    _log.info('[AEC] haloMicSession=$active');
    await syncNativeMode();
  }

  /// Effective mode after Halo / VAS gates.
  AecMode get effectiveNativeMode => _effectiveNativeMode;

  AecMode get _effectiveNativeMode {
    if (_teardownSuspended) {
      return AecMode.off;
    }
    if (!VasCapability.isPlatformSupported() ||
        !VasCapability.isOnDeviceListeningSupported()) {
      return AecMode.off;
    }
    // Halo mic: firmware AEC — report off so phone-builtin is not implied.
    if (isHaloMicSession) {
      return AecMode.off;
    }
    return _mode;
  }

  /// Persists phone AEC preference (`off` | `builtin`).
  Future<void> setMode(AecMode mode) async {
    if (_mode != mode) {
      _mode = mode;
      state = mode;
      await UserPrefs().saveAecMode(mode);
    }

    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    await _applyNativeMode(_effectiveNativeMode);
  }

  /// Re-apply preference (call when VAS starts listening / Halo connect).
  Future<void> syncNativeMode() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    if (isHaloMicSession) {
      _log.info('[AEC] Halo connected — firmware AEC (phone builtin off)');
    }
    await _applyNativeMode(_effectiveNativeMode);
  }

  Future<void> _applyNativeMode(AecMode mode) async {
    try {
      await _bridge.invokeMethod<void>('setAecMode', <String, dynamic>{
        'mode': mode.nativeValue,
      });
      _log.info(
        '[AEC] native mode=${mode.nativeValue} '
        'haloMic=$isHaloMicSession (builtin=OS AEC on phone capture)',
      );
    } catch (e, st) {
      _log.fine('[AEC] _applyNativeMode error: $e', e, st);
    }
  }
}
