import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/audio_focus_recovery.dart';

final _log = Logger('PhoneCallAudioGate');

/// Detects cellular / system phone calls and coordinates voice pause/resume.
///
/// Distinguishes real calls from media focus loss (YouTube/Spotify) so Halo BLE
/// can coexist with media but still mute for an incoming call.
///
/// - Android: [AudioManager] `MODE_IN_CALL` / `MODE_RINGTONE` (no
///   `READ_PHONE_STATE`). Pure VoIP that only uses `MODE_IN_COMMUNICATION`
///   may not be detected — interruption recover still covers phone-speaker TTS.
/// - iOS: no native call observer. Phone-speaker / AirPods TTS uses
///   [AudioFocusRecovery] session interruption. Halo BLE output ignores
///   media interruptions so glasses can coexist with YouTube.
abstract final class PhoneCallAudioGate {
  static const _eventsName = 'xyz.brilliant.noa/phone_call_events';
  static const EventChannel _events = EventChannel(_eventsName);

  static StreamSubscription<dynamic>? _sub;
  static bool _callActive = false;
  static bool _suppressPushed = false;
  static bool _retriedMissingPlugin = false;

  /// Optional: stop TTS / clear Halo TX / update UI while a call is active.
  static Future<void> Function()? onCallBegan;

  /// Optional: route-aware session recover after the call ends.
  static Future<void> Function()? onCallEnded;

  static bool get isActive => _callActive;

  /// Call once at app startup (after [AudioFocusRecovery.install]).
  static void install() {
    if (_sub != null) {
      return;
    }
    if (kIsWeb || !Platform.isAndroid) {
      return;
    }
    try {
      _sub = _events.receiveBroadcastStream().listen(
        _onNativeEvent,
        onError: (Object e) {
          _log.fine('[PhoneCall] event stream error: $e');
          _retryIfMissingPlugin(e);
        },
      );
      _log.info('[PhoneCall] Call-state observer installed');
    } catch (e) {
      _log.warning('[PhoneCall] Failed to install call observer: $e');
      _retryIfMissingPlugin(e);
    }
  }

  static void _retryIfMissingPlugin(Object error) {
    final missing =
        error is MissingPluginException ||
        error.toString().contains('MissingPluginException');
    if (!missing || _retriedMissingPlugin) {
      return;
    }
    _retriedMissingPlugin = true;
    _sub?.cancel();
    _sub = null;
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      if (_sub != null) {
        return;
      }
      install();
    });
  }

  static void _onNativeEvent(dynamic event) {
    var active = false;
    if (event is bool) {
      active = event;
    } else if (event is Map) {
      active = event['active'] == true;
    }
    if (active == _callActive) {
      return;
    }
    _callActive = active;
    if (active) {
      unawaited(_handleCallBegan());
    } else {
      unawaited(_handleCallEnded());
    }
  }

  static Future<void> _handleCallBegan() async {
    _log.info('[PhoneCall] Call began — pausing Noa voice');
    if (!_suppressPushed) {
      AudioFocusRecovery.pushSuppressRecover(reason: 'phone_call');
      _suppressPushed = true;
    }
    final hook = onCallBegan;
    if (hook != null) {
      try {
        await hook();
      } catch (e) {
        _log.fine('[PhoneCall] onCallBegan error: $e');
      }
    }
  }

  static Future<void> _handleCallEnded() async {
    _log.info('[PhoneCall] Call ended — recovering Noa voice');
    if (_suppressPushed) {
      AudioFocusRecovery.popSuppressRecover(reason: 'phone_call');
      _suppressPushed = false;
    }
    final hook = onCallEnded;
    if (hook != null) {
      try {
        await hook();
      } catch (e) {
        _log.fine('[PhoneCall] onCallEnded error: $e');
      }
    }
  }
}
