import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

final _log = Logger('HaloWakeFault');

/// Pure counter behind [haloWakeFaultProvider]: latches after [threshold]
/// wake failures inside [window]. One failure = one Lua line saying the
/// camera or display refused to leave power save (the display line already
/// stands for 8 firmware retries).
class HaloWakeFaultTracker {
  HaloWakeFaultTracker({
    this.threshold = 2,
    this.window = const Duration(minutes: 3),
  });

  final int threshold;
  final Duration window;
  final List<DateTime> _failures = [];

  static bool isWakeFailureLine(String line) {
    return line.contains('Failed to exit power save mode') ||
        line.trim() == 'DISPLAY_WAKE_FAIL';
  }

  /// The glasses rendered a layout after a wake: the bus is fine again.
  static bool isWakeSuccessLine(String line) =>
      line.trim() == 'Wake layout ready';

  /// Records one failure; true when the fault should latch.
  bool noteFailure(DateTime now) {
    _failures.removeWhere((t) => now.difference(t) > window);
    _failures.add(now);
    return _failures.length >= threshold;
  }

  void reset() => _failures.clear();
}

/// True while Halo's camera + display refuse to wake (shared I2C bus stuck;
/// only a device restart clears it). Latching puts the restart steps in the
/// Settings connection panel and pauses periodic photo requests. Cleared when
/// a wake layout renders or the device disconnects (restart / reconnect).
final haloWakeFaultProvider = NotifierProvider<HaloWakeFault, bool>(
  HaloWakeFault.new,
);

class HaloWakeFault extends Notifier<bool> {
  final _tracker = HaloWakeFaultTracker();

  @override
  bool build() {
    ref.listen(connectedBluetoothDeviceProvider, (previous, next) {
      if (next == null) {
        _clear(reason: 'device disconnected');
      }
    });
    return false;
  }

  /// Every Lua print line from the device.
  void onDeviceLine(String line) {
    if (HaloWakeFaultTracker.isWakeSuccessLine(line)) {
      _clear(reason: 'wake layout ready');
      return;
    }
    if (!HaloWakeFaultTracker.isWakeFailureLine(line)) {
      return;
    }
    if (!_tracker.noteFailure(DateTime.now()) || state) {
      return;
    }
    state = true;
    _log.warning('[HALO_WAKE_FAULT] latched — camera/display not waking');
    ref
        .read(bluetoothControllerProvider.notifier)
        .reportDeviceFault(BluetoothConstants.haloWakeFaultUserMessage);
  }

  void _clear({required String reason}) {
    _tracker.reset();
    if (!state) {
      return;
    }
    state = false;
    _log.info('[HALO_WAKE_FAULT] cleared ($reason)');
    ref
        .read(bluetoothControllerProvider.notifier)
        .clearDeviceFault(BluetoothConstants.haloWakeFaultUserMessage);
  }
}
