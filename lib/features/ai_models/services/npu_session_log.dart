import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// Writes each NPU session loss and recovery the Android SDK reports to the
/// app log, with the runtime's mapping counts, so a field report shows
/// whether the SDK got the NPU back by itself (AndroidSDK 0.7.2 retries a
/// hit call once on a new session).
///
/// Only in builds that can open Dev Tools ([developerModeAllowed]): store
/// builds log nothing, so the listener would be wasted there.
abstract final class NpuSessionLog {
  NpuSessionLog._();

  static final _log = Logger('NpuSessionLog');
  static StreamSubscription<NpuSessionEvent>? _sub;

  /// Starts listening once per process; later calls do nothing.
  static void start() {
    if (_sub != null || !Platform.isAndroid || !developerModeAllowed) {
      return;
    }
    _sub = QlipSdk.npuSessionEvents.listen(
      _onEvent,
      onError: (Object e) => _log.fine('NPU session events ended: $e'),
    );
  }

  static Future<void> _onEvent(NpuSessionEvent event) async {
    Map<String, dynamic>? state;
    try {
      state = await QlipSdk.npuSessionState();
    } catch (e) {
      _log.fine('NPU session state read failed: $e');
    }
    final maps = state == null
        ? ''
        : ' dsp_maps=${state['dsp_maps']}/${state['dsp_maps_max']} '
              'evictions=${state['dsp_evictions']} '
              'mapped_bytes=${state['mapped_bytes']}';
    final line =
        '[NPU_SESSION] ${event.kind} generation=${event.generation} '
        'recoverable=${event.recoverable}$maps'
        '${event.message.isEmpty ? '' : ' (${event.message})'}';
    if (event.kind == 'lost') {
      _log.warning(line);
    } else {
      _log.info(line);
    }
  }
}
