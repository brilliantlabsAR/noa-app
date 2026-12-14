import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_log.g.dart';

/// In-memory log buffers for Developer Tools.
///
/// Hard-capped and notify-throttled so Dev Tools cannot OOM / jank the UI
/// when the root page (or log panels) listen to updates.
///
/// Console output and buffers are **debug-only**. Call [install] once at
/// process start (before other startup work). Profile/release sets
/// [Logger.root] to [Level.OFF] and never attaches a print listener.
class AppLog extends ChangeNotifier {
  AppLog() {
    install();
    // Always attached: with [Logger.root] at [Level.OFF] no record is ever
    // emitted, so this costs nothing until [setReleaseCapture] opens the tap.
    Logger.root.onRecord.listen(_onRecord);
  }

  static bool _installed = false;
  static bool _releaseCapture = false;

  /// True while a release build is capturing logs for a tester run.
  static bool get releaseCaptureEnabled => _releaseCapture;

  /// Central switch for all `package:logging` [Logger] sites.
  ///
  /// Safe to call more than once. Does not rewrite call sites — ~3,500
  /// `Logger('ClassName')` uses stay as they are.
  static void install() {
    if (_installed) {
      return;
    }
    _installed = true;
    _applyLevel();
  }

  /// Dev Tools switch: let a release / TestFlight build record logs.
  ///
  /// A tester build is otherwise silent ([Level.OFF]), so a report like
  /// "the audio went choppy in the background" arrives with nothing to read.
  /// Off by default and never persisted for anyone who does not flip it.
  static void setReleaseCapture(bool enabled) {
    if (_releaseCapture == enabled) {
      return;
    }
    _releaseCapture = enabled;
    _applyLevel();
  }

  static void _applyLevel() {
    if (kDebugMode || _releaseCapture) {
      Logger.root.level = Level.INFO;
    } else {
      Logger.root.level = Level.OFF;
    }
  }

  /// Keep roughly the last ~24 KB per bucket (enough for Dev Tools).
  static const int maxCharsPerBucket = 24 * 1024;

  /// Coalesce rapid log bursts into one UI notify.
  static const Duration notifyThrottle = Duration(milliseconds: 400);

  String app = '';
  String bluetooth = '';
  String onDeviceModelsLog = '';

  Timer? _notifyTimer;
  bool _notifyPending = false;

  void _onRecord(LogRecord log) {
    if (log.loggerName == 'MiniApp') {
      // ignore: avoid_print
      print('[MiniApp] ${log.message}');
    } else if (log.loggerName == 'VoiceActivityService' &&
        log.level == Level.FINE) {
      // VAD/WW frame traces — omitted from console (see onDeviceModelsLog).
    } else {
      // ignore: avoid_print
      print(
        '${log.time.toIso8601String()}: ${log.level.name} - '
        '${log.loggerName}: ${log.message}',
      );
    }

    final line = '${log.level.name} - ${log.loggerName}: ${log.message}\n';
    if (log.loggerName == 'Bluetooth') {
      bluetooth = _appendCapped(
        bluetooth,
        '${log.level.name} - ${log.message}\n',
      );
    } else if (log.loggerName == 'VoiceActivityService' ||
        log.loggerName == 'WhisperSTT' ||
        log.loggerName == 'TtsAudioService' ||
        log.loggerName == 'ModelRegistry' ||
        log.loggerName == 'VisionLanguageService' ||
        log.loggerName == 'SmartTurnLab' ||
        log.loggerName == 'SmartTurnDetector') {
      onDeviceModelsLog = _appendCapped(onDeviceModelsLog, line);
    } else {
      app = _appendCapped(app, line);
    }

    _scheduleNotify();
  }

  /// Drop every captured line (Developer Mode turned off).
  void clear() {
    app = '';
    bluetooth = '';
    onDeviceModelsLog = '';
    _notifyPending = false;
    _notifyTimer?.cancel();
    notifyListeners();
  }

  static String _appendCapped(String current, String addition) {
    final next = current + addition;
    if (next.length <= maxCharsPerBucket) {
      return next;
    }
    // Drop from the front on a line boundary when possible.
    final start = next.length - maxCharsPerBucket;
    final sliced = next.substring(start);
    final nl = sliced.indexOf('\n');
    if (nl >= 0 && nl < sliced.length - 1) {
      return sliced.substring(nl + 1);
    }
    return sliced;
  }

  void _scheduleNotify() {
    _notifyPending = true;
    if (_notifyTimer?.isActive ?? false) {
      return;
    }
    _notifyTimer = Timer(notifyThrottle, () {
      if (!_notifyPending) {
        return;
      }
      _notifyPending = false;
      notifyListeners();
    });
  }
}

@Riverpod(keepAlive: true)
AppLog appLog(Ref ref) => AppLog();
