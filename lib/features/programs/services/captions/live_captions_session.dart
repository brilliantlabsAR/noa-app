import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/providers/live_captions_live_provider.dart';
import 'package:noa/features/programs/services/captions/caption_translation_engine.dart';
import 'package:noa/features/programs/services/captions/caption_translator.dart';
import 'package:noa/features/programs/services/captions/captions_halo_link.dart';
import 'package:noa/features/programs/services/live_speech_listener.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/services/captions/captions_screen.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:noa/services/route_aware_sound_service.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

part 'live_captions_run.dart';

/// Settings of one Live Captions / Live Translator step (already clamped).
typedef LiveCaptionsSettings = ({
  /// Live Translator when true.
  bool translate,

  /// Whisper code of the speech, or `auto` (the user's voice language).
  String language,

  /// Translator only: the language to translate into (code).
  String targetLanguage,

  /// Translator only.
  bool showOriginal,
  TranslationEngine engine,
  int fontPx,
  int rows,
  int idleSeconds,
  TeleprompterEnd end,

  /// The step, for the cloud translate call (the server uses its stored
  /// target language).
  String programId,
  String nodeId,
});

/// Runs Live Captions / Live Translator steps, one at a time.
class LiveCaptionsSession {
  LiveCaptionsSession(this._ref);

  final Ref _ref;
  bool _busy = false;

  /// Captions need on-device speech-to-text: there is no fallback.
  static bool get available => VasCapability.isOnDeviceSpeechSupported();

  /// The countdown shows (and a sound plays) this long before closing.
  static const Duration idleWarning = Duration(seconds: 15);

  bool get isBusy => _busy;

  Future<Map<String, dynamic>> run({
    required LiveCaptionsSettings settings,
    required bool Function() cancelled,
  }) async {
    if (_busy) {
      throw StateError(GuidedUiStrings.liveCaptionsBusy);
    }
    _busy = true;
    try {
      return await _LiveCaptionsRun(_ref, settings, cancelled).run();
    } finally {
      _busy = false;
    }
  }
}

final liveCaptionsSessionProvider = Provider<LiveCaptionsSession>(
  LiveCaptionsSession.new,
);
