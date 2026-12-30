import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/services/captions/captions_halo_sender.dart';
import 'package:noa/services/captions/captions_screen.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

/// The Halo side of a Live Captions / Translator step: holds the display,
/// leaves phone-side standby (a standby wake restores the speech layout over
/// the captions), sends the newest screen, and sends it again after a
/// reconnect (Halo reloads its scripts and drops it).
class CaptionsHaloLink {
  CaptionsHaloLink(this._ref, this.geometry);

  static final _log = Logger('LiveCaptions');

  final Ref _ref;
  final TeleprompterGeometry geometry;

  CaptionsHaloSender? _sender;
  BrilliantDevice? _device;
  List<CaptionLine> _lines = const [];
  bool _closed = false;

  Future<void> open(BrilliantDevice device) async {
    _ref.read(haloTextHoldProvider.notifier).setActive(true);
    final standby = _ref.read(standbyCoordinatorProvider.notifier);
    if (standby.isInStandby) {
      await standby.exitStandbyForUserInteraction();
    }
    _attach(device);
  }

  void show(List<CaptionLine> lines) {
    _lines = lines;
    _sender?.show(lines);
  }

  void follow() {
    final device = _ref.read(connectedBluetoothDeviceProvider);
    if (_closed || device == null || identical(device, _device)) {
      return;
    }
    _log.info('[LiveCaptions] Halo reconnected — sending the screen again');
    _attach(device);
  }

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
    _ref.read(haloTextHoldProvider.notifier).setActive(false);
    _ref
        .read(displayControllerProvider.notifier)
        .invalidateLayoutCache(reason: 'live-captions-end');
  }

  void _attach(BrilliantDevice device) {
    _device = device;
    final bus = _ref.read(haloDeviceBusProvider.notifier);
    _sender?.detach();
    final sender = CaptionsHaloSender(
      (flag, payload) => bus.send(device, flag, payload),
      geometry,
    );
    _sender = sender;
    // An empty screen still enters the caption layout and shows "CC".
    sender.show(_lines);
  }
}
