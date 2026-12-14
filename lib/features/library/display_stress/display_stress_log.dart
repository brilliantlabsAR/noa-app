import 'dart:async';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display/display_diagnostics.dart';

final _log = Logger('DisplayStressLog');

/// Device-side strings that indicate layout / ISB problems during stress tests.
const displayStressDeviceWarningPatterns = [
  'ISB:ok',
  'ISB:miss',
  'Warning: Received ISB_MSG',
  'Warning: Received SPEECH_WAVE_MSG',
  'Warning: Received unknown layout code',
  'LOOP_ERROR:',
  'DISPLAY_WAKE_FAIL',
  'Wake layout ready',
];

/// Tracks device warnings and Flutter snapshots during an isolation test.
class DisplayStressLog {
  DisplayStressLog();

  StreamSubscription<String>? _deviceSub;
  int _layoutWarnings = 0;
  int _isbOkCount = 0;
  bool _lastIsbOk = false;

  int get layoutWarnings => _layoutWarnings;
  int get isbOkCount => _isbOkCount;
  bool get lastIsbOk => _lastIsbOk;

  void startDeviceListener(BrilliantDevice device) {
    stopDeviceListener();
    _layoutWarnings = 0;
    _isbOkCount = 0;
    _lastIsbOk = false;

    _deviceSub = device.stringResponse.listen((line) {
      final matches = displayStressDeviceWarningPatterns.any(line.contains);
      if (!matches) {
        return;
      }
      _log.info('[DisplayTest:device] $line');

      if (line.contains('Warning: Received ISB_MSG') ||
          line.contains('Warning: Received SPEECH_WAVE_MSG') ||
          line.contains('Warning: Received unknown layout code')) {
        _layoutWarnings++;
      }
      if (line.contains('ISB:ok')) {
        _isbOkCount++;
        _lastIsbOk = true;
      }
      if (line.contains('ISB:miss')) {
        _lastIsbOk = false;
      }
    });
  }

  void stopDeviceListener() {
    _deviceSub?.cancel();
    _deviceSub = null;
  }

  void logFlutter(String phase, DisplayDiagnostics diag) {
    _log.info('[DisplayTest:flutter] $phase: $diag');
  }

  void logStep(String message) {
    _log.info('[DisplayTest:STEP] $message');
  }

  void logStart(String testId, {required String baseline}) {
    _log.info('[DisplayTest:START] $testId baseline=$baseline');
  }

  void logResult(String testId, {required bool pass, String? detail}) {
    final status = pass ? 'PASS' : 'FAIL';
    final extra = detail != null ? ' — $detail' : '';
    _log.info(
      '[DisplayTest:RESULT] $testId $status$extra warnings=$_layoutWarnings',
    );
  }

  void logEnd(String testId, Duration duration) {
    _log.info(
      '[DisplayTest:END] $testId duration=${duration.inMilliseconds}ms',
    );
  }

  void resetCounts() {
    _layoutWarnings = 0;
    _isbOkCount = 0;
    _lastIsbOk = false;
  }
}
