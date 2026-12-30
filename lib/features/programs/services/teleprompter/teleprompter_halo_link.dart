import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/services/teleprompter/teleprompter_active_provider.dart';
import 'package:noa/services/teleprompter/teleprompter_halo_sender.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/standby_coordinator.dart';

/// The Halo side of a Teleprompter step: holds the display, sends the text
/// (again after a reconnect) and moves the highlight.
class TeleprompterHaloLink {
  TeleprompterHaloLink(
    this._ref, {
    required this.script,
    required this.fontPx,
    required this.rows,
  });

  static final _log = Logger('Teleprompter');

  /// Script send skipped by a busy link: retry this often, this many times.
  static const int _sendTries = 25;
  static const Duration _retryGap = Duration(milliseconds: 120);

  final Ref _ref;
  final TeleprompterScript script;
  final int fontPx;
  final int rows;

  TeleprompterHaloSender? _sender;
  BrilliantDevice? _device;
  int _word = 0;
  bool _closed = false;

  int get sent => _sender?.sent ?? 0;
  int get skipped => _sender?.skipped ?? 0;
  int get failed => _sender?.failed ?? 0;

  /// Holds the display, leaves phone-side standby (a standby wake restores
  /// the speech layout over the text) and lays the text out at [word].
  Future<void> open(BrilliantDevice device, int word) async {
    _word = word;
    _ref.read(teleprompterActiveProvider.notifier).setActive(true);
    final standby = _ref.read(standbyCoordinatorProvider.notifier);
    if (standby.isInStandby) {
      await standby.exitStandbyForUserInteraction();
    }
    await _attach(device);
  }

  void setWord(int word) {
    _word = word;
    _sender?.setWord(word);
  }

  /// A Halo reconnect reloads its scripts and drops the text: send it again.
  /// Halo gone: the step goes on in the run popup.
  Future<void> follow() async {
    final device = _ref.read(connectedBluetoothDeviceProvider);
    if (_closed || device == null || identical(device, _device)) {
      return;
    }
    _log.info('[Teleprompter] Halo reconnected — sending the text again');
    await _attach(device);
  }

  /// Clears the text ([keepScreen] leaves the last screen) and gives the
  /// display back; the next layout change redraws from scratch.
  Future<void> close({required bool keepScreen}) async {
    _closed = true;
    final sender = _sender;
    if (sender != null) {
      if (keepScreen) {
        sender.detach();
      } else {
        await sender.close();
      }
    }
    _ref.read(teleprompterActiveProvider.notifier).setActive(false);
    _ref
        .read(displayControllerProvider.notifier)
        .invalidateLayoutCache(reason: 'teleprompter-end');
  }

  /// A send skipped while Halo speaker audio owns the link (Noa still
  /// talking) is retried for a few seconds: a highlight on Halo without its
  /// text shows nothing.
  Future<void> _attach(BrilliantDevice device) async {
    _device = device;
    final bus = _ref.read(haloDeviceBusProvider.notifier);
    final sender = TeleprompterHaloSender(
      (flag, payload) => bus.send(device, flag, payload),
    );
    _sender?.detach();
    _sender = sender;
    for (var attempt = 0; attempt < _sendTries && !_closed; attempt++) {
      if (await sender.showScript(script, fontPx: fontPx, rows: rows)) {
        sender.setWord(_word);
        return;
      }
      await Future<void>.delayed(_retryGap);
    }
    _log.warning('[Teleprompter] text not shown on Halo — link stayed busy');
  }
}
