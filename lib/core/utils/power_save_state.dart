import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

final _log = Logger('PowerSaveState');

/// Low Power Mode (iOS) / Battery Saver (Android), pushed by the native
/// `PowerSaveMonitor`: the state when listening starts, then every change.
///
/// [isOn] is null until the first native event (or on platforms without the
/// monitor): unknown, never treated as on.
abstract final class PowerSaveState {
  static const EventChannel _events = EventChannel(
    'xyz.brilliant.noa/power_save_events',
  );
  static const MethodChannel _methods = MethodChannel(
    'xyz.brilliant.noa/power_save',
  );

  /// The phone can open its Battery Saver screen for the user (Android).
  /// iOS has no public link to Low Power Mode, so it never offers one.
  static bool get canOpenSettings => !kIsWeb && Platform.isAndroid;

  /// Opens the Battery Saver screen (Android). False when nothing opened.
  static Future<bool> openSettings() async {
    if (!canOpenSettings) {
      return false;
    }
    try {
      return await _methods.invokeMethod<bool>('openSettings') ?? false;
    } catch (e) {
      _log.warning('[POWER] open Battery Saver settings failed: $e');
      return false;
    }
  }

  static StreamSubscription<dynamic>? _sub;
  static bool _retriedMissingPlugin = false;
  static bool? _isOn;
  static final StreamController<bool> _changes =
      StreamController<bool>.broadcast();

  /// Latest known state; null while unknown.
  static bool? get isOn => _isOn;

  /// Every new state (the first one included).
  static Stream<bool> get changes => _changes.stream;

  /// Call once at app startup.
  static void install() {
    if (_sub != null) {
      return;
    }
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return;
    }
    try {
      _sub = _events.receiveBroadcastStream().listen(
        _onNativeEvent,
        onError: (Object e) {
          _log.fine('[POWER] event stream error: $e');
          _retryIfMissingPlugin(e);
        },
      );
    } catch (e) {
      _log.warning('[POWER] Failed to install power-save observer: $e');
      _retryIfMissingPlugin(e);
    }
  }

  /// The native side can register a moment after Dart starts (engine
  /// attach): try once more.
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
    Future<void>.delayed(const Duration(milliseconds: 400), install);
  }

  static void _onNativeEvent(dynamic event) {
    if (event is! Map) {
      return;
    }
    final on = event['lowPower'];
    if (on is! bool) {
      return;
    }
    final changed = _isOn != on;
    _isOn = on;
    if (changed) {
      _log.info('[POWER] power saving ${on ? 'on' : 'off'}');
      _changes.add(on);
    }
  }

  /// Tests: set the state as if the platform had sent it.
  @visibleForTesting
  static void debugSet(bool? on) {
    _isOn = on;
    if (on != null) {
      _changes.add(on);
    }
  }
}
