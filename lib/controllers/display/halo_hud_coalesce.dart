import 'package:noa/controllers/display/tx_hud_chrome.dart';

/// Latest-wins HUD coalesce: queued work may still occupy FIFO slots, but
/// superseded generations skip BLE.
class HaloHudCoalesce {
  HudChromeRequest? pending;
  int generation = 0;

  int submit(HudChromeRequest request) {
    pending = request;
    generation++;
    return generation;
  }

  /// Returns [pending] when [gen] is still the latest; otherwise null.
  HudChromeRequest? takeIfCurrent(int gen) {
    if (gen != generation) {
      return null;
    }
    final req = pending;
    pending = null;
    return req;
  }

  void clear() {
    pending = null;
    generation++;
  }
}
