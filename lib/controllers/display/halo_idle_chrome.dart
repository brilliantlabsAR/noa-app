import 'package:noa/controllers/display/halo_display_kind.dart';
import 'package:noa/controllers/display/tx_hud_chrome.dart';
import 'package:noa/core/constants/interaction_constants.dart';

/// Phone-owned idle / status HUD payloads (firmware Dogica, one 0x71 packet).
abstract final class HaloIdleChrome {
  HaloIdleChrome._();

  /// Capturing idle: empty body. Lua pulses when [capturingDot] is true.
  /// [showListeningHint] is unused; wake-word copy lives in Settings.
  static HudChromeRequest capturing({
    required bool showListeningHint,
    required bool capturingDot,
  }) {
    final _ = showListeningHint;
    return HudChromeRequest(
      text: '',
      capturingDot: capturingDot,
      kind: HaloDisplayKind.idleChrome,
    );
  }

  /// Status body (connecting / loading / listening). Dot off.
  ///
  /// [persist] keeps the line until the next HUD — used for model load.
  static HudChromeRequest status(String text, {bool persist = false}) {
    return HudChromeRequest(
      text: text,
      capturingDot: false,
      kind: HaloDisplayKind.statusText,
      persist: persist,
    );
  }

  /// Encounter name overlay on EncounterLayout. Dot off.
  static HudChromeRequest encounterName(String text) {
    return HudChromeRequest(
      text: text,
      capturingDot: false,
      kind: HaloDisplayKind.encounter,
    );
  }

  static bool isCapturingIdleHint(String text) {
    final normalized = text.replaceAll('"', '').toLowerCase().trim();
    if (normalized.isEmpty) {
      return false;
    }
    return normalized == InteractionConstants.listeningPrompt.toLowerCase();
  }
}
