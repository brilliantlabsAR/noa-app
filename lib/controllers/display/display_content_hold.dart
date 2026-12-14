import 'package:logging/logging.dart';

final _log = Logger('DisplayContentHold');

/// How an enqueued display transaction interacts with latched image/encounter content.
enum DisplayTransactionPriority {
  /// Image / encounter show — never waits; schedules min delay before displacement.
  content,

  /// Text, speech, status — may wait so back-to-back displacing does not flash content.
  displacing,

  /// User exit / clear / recovery — cancels delay and runs immediately.
  urgent,
}

/// Minimum delay before a displacing command may replace latched image/encounter content.
///
/// Image and encounter layouts **persist on device until an explicit layout change**
/// ([DisplayController] `_displayState.imageLocked` / `encounterLocked`). This class
/// does **not** auto-clear or expire that content after [Duration] — it only enforces a
/// short anti-flash window when a displacing command arrives immediately after render.
class DisplayContentHold {
  DateTime? _minDisplaceNotBefore;

  /// Remaining anti-flash delay in ms (0 when inactive or expired).
  int get remainingMs {
    final notBefore = _minDisplaceNotBefore;
    if (notBefore == null) {
      return 0;
    }
    final ms = notBefore.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) {
      return 0;
    }
    return ms;
  }

  /// True while a displacing command must still wait out the anti-flash window.
  bool get isDelayActive {
    return remainingMs > 0;
  }

  /// Called after image or encounter ISB (+ text strips) finish successfully.
  ///
  /// Does not start any timer that removes content — only blocks premature displacement.
  void scheduleMinimumDisplaceDelay(Duration delay) {
    final notBefore = DateTime.now().add(delay);
    if (_minDisplaceNotBefore == null ||
        notBefore.isAfter(_minDisplaceNotBefore!)) {
      _minDisplaceNotBefore = notBefore;
      _log.fine(
        '[Display] min displace delay until +${delay.inMilliseconds}ms',
      );
    }
  }

  /// Cancels pending anti-flash delay (explicit exit, clear, recovery).
  void release() {
    if (_minDisplaceNotBefore != null) {
      _log.fine('[Display] min displace delay released');
    }
    _minDisplaceNotBefore = null;
  }

  /// Waits out the remaining anti-flash window before replacing latched content.
  ///
  /// [contentLatched] must reflect whether image/encounter is still the active
  /// intentional layout — persistence is driven by display state, not this timer.
  Future<void> awaitBeforeDisplace({required bool contentLatched}) async {
    if (!contentLatched) {
      return;
    }
    final notBefore = _minDisplaceNotBefore;
    if (notBefore == null) {
      return;
    }
    final remaining = notBefore.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      _minDisplaceNotBefore = null;
      return;
    }
    _log.fine(
      '[Display] min displace delay waiting ${remaining.inMilliseconds}ms',
    );
    await Future<void>.delayed(remaining);
    _minDisplaceNotBefore = null;
  }
}
