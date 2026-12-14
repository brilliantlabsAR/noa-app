import 'dart:io';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';

final _log = Logger('HaloBleKeepAlive');

/// Refcounted iOS lock-screen keep-alive for Halo BLE audio sessions.
///
/// While at least one hold is active, a near-silent AVAudioEngine runs on the
/// phone so the `audio` background mode keeps the Flutter isolate (TTS
/// encode, LiveKit pings, 10ms LC3 pacer feed) running when the phone locks.
///
/// Android is a no-op: the connected-device foreground service keeps the
/// process alive there, so a silent AudioTrack would be pure battery cost.
///
/// Refcounting fixes the barge-in bug where a superseded utterance's cleanup
/// released the audio session while the next utterance was still playing:
/// each holder acquires its own ref; native start/stop only happens on the
/// 0→1 / 1→0 edges.
abstract final class HaloBleKeepAlive {
  static const _ttsBridge = MethodChannel('tts_audio_bridge');

  static int _holds = 0;
  static bool _nativeActive = false;
  static bool _voiceSessionHeld = false;

  static bool _nativeEventsWired = false;

  static bool get isActive => _holds > 0;

  /// Native restarts the engine itself after an interruption, an engine
  /// configuration change or a media-services reset, and reports here so the
  /// outcome reaches release logs (native logs are debug-only).
  static void _wireNativeEvents() {
    if (_nativeEventsWired) {
      return;
    }
    _nativeEventsWired = true;
    _ttsBridge.setMethodCallHandler((call) async {
      if (call.method != 'bleKeepAliveRestarted') {
        return null;
      }
      final args = call.arguments;
      final reason = args is Map ? args['reason'] : null;
      final ok = args is Map ? args['ok'] == true : false;
      // _nativeActive stays as is: native still wants the engine until a
      // stop is sent, and release must send it either way.
      if (ok) {
        _log.info('[KEEPALIVE] Native restart ($reason) holds=$_holds');
      } else {
        _log.warning(
          '[KEEPALIVE] Native restart FAILED ($reason) holds=$_holds',
        );
      }
      return null;
    });
  }

  /// Adds a hold. Starts the native silent engine + voice session on 0→1.
  static Future<void> acquire({
    required String reason,
    required int sampleRateHz,
  }) async {
    _holds++;
    _log.fine('[KEEPALIVE] acquire ($reason) holds=$_holds');
    if (_holds > 1) {
      return;
    }

    if (!Platform.isIOS) {
      // Android: FGS keeps the process alive. Do NOT acquire a phone voice
      // session here — exclusive AUDIOFOCUS_GAIN would pause YouTube/Spotify
      // when the user backgrounds Noa with any Halo session still linked.
      return;
    }

    if (!_voiceSessionHeld) {
      _voiceSessionHeld = true;
      await LiveKitNativeAudioSession.acquireVoiceSession(
        reason: 'halo_keepalive_$reason',
      );
    }

    _wireNativeEvents();
    try {
      final started = await _ttsBridge.invokeMethod<bool>(
        'startBleKeepAlive',
        sampleRateHz,
      );
      // Native keeps wanting the engine either way and retries on the next
      // interruption end / route change, so a stop is still sent on release.
      _nativeActive = true;
      if (started == false) {
        _log.warning(
          '[KEEPALIVE] Native engine did not start (reason=$reason) — '
          'app may be suspended while locked',
        );
      } else {
        _log.info('[KEEPALIVE] Started (reason=$reason, lock-screen audio)');
      }
    } catch (e) {
      _log.warning('[KEEPALIVE] startBleKeepAlive failed (non-fatal): $e');
    }
  }

  /// Removes a hold. Stops the native engine + voice session on 1→0.
  static Future<void> release({required String reason}) async {
    if (_holds <= 0) {
      return;
    }
    _holds--;
    _log.fine('[KEEPALIVE] release ($reason) holds=$_holds');
    if (_holds > 0) {
      return;
    }
    await _stopNativeAndSession(reason);
  }

  /// Drops all holds immediately (BLE disconnect / full teardown).
  static Future<void> forceStop({required String reason}) async {
    if (_holds == 0 && !_nativeActive && !_voiceSessionHeld) {
      return;
    }
    _holds = 0;
    await _stopNativeAndSession(reason);
  }

  static Future<void> _stopNativeAndSession(String reason) async {
    if (_nativeActive) {
      _nativeActive = false;
      try {
        await _ttsBridge.invokeMethod('stopBleKeepAlive');
        _log.info('[KEEPALIVE] Stopped (reason=$reason)');
      } catch (e) {
        _log.fine('[KEEPALIVE] stopBleKeepAlive non-fatal: $e');
      }
    }
    if (_voiceSessionHeld) {
      _voiceSessionHeld = false;
      await LiveKitNativeAudioSession.releaseVoiceSession(
        reason: 'halo_keepalive_$reason',
      );
    }
  }
}
