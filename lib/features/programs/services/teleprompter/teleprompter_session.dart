import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/providers/teleprompter_live_provider.dart';
import 'package:noa/features/programs/services/teleprompter/teleprompter_halo_link.dart';
import 'package:noa/features/programs/services/teleprompter/teleprompter_listener.dart';
import 'package:noa/features/programs/services/teleprompter/teleprompter_mic.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/services/teleprompter/teleprompter_active_provider.dart';
import 'package:noa/services/teleprompter/teleprompter_aligner.dart';
import 'package:noa/services/teleprompter/teleprompter_cursor.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';
import 'package:noa/services/route_aware_sound_service.dart';

part 'teleprompter_run.dart';

/// Settings of one Teleprompter step (already clamped).
typedef TeleprompterSettings = ({
  TeleprompterMode mode,
  int wpm,
  int fontPx,
  int rows,
  TeleprompterEnd end,
});

/// Runs Teleprompter (`teleprompter`) steps, one at a time.
class TeleprompterSession {
  TeleprompterSession(this._ref);

  final Ref _ref;
  bool _busy = false;

  /// Voice mode needs on-device speech (Whisper); else steady pace.
  static bool get voiceAvailable => VasCapability.isOnDeviceSpeechSupported();

  /// No speech (voice), no button press (button) or a paused scroll (pace)
  /// this long closes the step by itself, so a forgotten run does not keep
  /// the mic and Halo busy.
  static const Duration idleLimit = Duration(seconds: 60);

  /// The countdown shows (and a sound plays) this long before closing.
  static const Duration idleWarning = Duration(seconds: 15);

  bool get isBusy => _busy;

  /// Follows [script] until it ends, the user finishes it (hold the Halo
  /// button, or the popup), nothing happens for [idleLimit], or [cancelled]
  /// turns true. Returns the step result map.
  Future<Map<String, dynamic>> run({
    required TeleprompterScript script,
    required TeleprompterSettings settings,
    required bool Function() cancelled,
  }) async {
    if (_busy) {
      throw StateError('A Teleprompter step is already running.');
    }
    _busy = true;
    try {
      return await _TeleprompterRun(_ref, script, settings, cancelled).run();
    } finally {
      _busy = false;
    }
  }

  /// "Try on glasses" from the editor: the text at its size for a few
  /// seconds with the third word highlighted, then the idle screen again.
  /// False when no Halo is connected or a step is running.
  Future<bool> previewOnGlasses({
    required TeleprompterScript script,
    required int fontPx,
    required int rows,
  }) async {
    final device = _ref.read(connectedBluetoothDeviceProvider);
    if (_busy || device == null || _ref.read(glasslessModeNotifierProvider)) {
      return false;
    }
    _busy = true;
    final link = TeleprompterHaloLink(
      _ref,
      script: script,
      fontPx: fontPx,
      rows: rows,
    );
    try {
      await link.open(device, math.min(3, script.length));
      await Future<void>.delayed(const Duration(seconds: 4));
      return true;
    } finally {
      await link.close(keepScreen: false);
      unawaited(
        _ref
            .read(displayControllerProvider.notifier)
            .enterCapturingState(showListeningHint: true),
      );
      _busy = false;
    }
  }
}

final teleprompterSessionProvider = Provider<TeleprompterSession>(
  TeleprompterSession.new,
);
