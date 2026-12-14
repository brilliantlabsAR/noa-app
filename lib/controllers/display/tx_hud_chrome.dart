import 'dart:convert';
import 'dart:typed_data';

import 'package:noa/controllers/display/halo_display_kind.dart';

/// One-packet Halo HUD chrome: capturing-dot bit + UTF-8 body (may be empty).
///
/// Wire format on [DeviceProtocolFlags.lightStatusFlag] (0x71):
/// `[capturingDot: u8][utf8 text...]`
abstract final class TxHudChrome {
  TxHudChrome._();

  static Uint8List pack({required bool capturingDot, required String text}) {
    final textBytes = utf8.encode(text);
    final out = Uint8List(1 + textBytes.length);
    out[0] = capturingDot ? 1 : 0;
    if (textBytes.isNotEmpty) {
      out.setRange(1, out.length, textBytes);
    }
    return out;
  }
}

/// Latest-wins HUD payload coalesced on the display queue.
class HudChromeRequest {
  const HudChromeRequest({
    required this.text,
    required this.capturingDot,
    required this.kind,
    this.persist = false,
  });

  final String text;
  final bool capturingDot;
  final HaloDisplayKind kind;

  /// When true, status text stays until the next HUD (no 3s idle revert).
  final bool persist;
}
