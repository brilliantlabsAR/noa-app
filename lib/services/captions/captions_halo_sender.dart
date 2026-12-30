import 'dart:async';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/services/captions/captions_screen.dart';
import 'package:noa/services/teleprompter/teleprompter_halo_sender.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

/// 0x5A payloads for the Lua caption view (`view/captions_view.lua`).
abstract final class CaptionsHaloWire {
  /// `[font][x][y][w][h][line h][n]` then n x `[kind][len][ascii]`.
  static Uint8List screen(
    TeleprompterGeometry geometry,
    List<CaptionLine> lines,
  ) {
    final bytes = <int>[
      geometry.fontPx,
      geometry.x,
      geometry.y,
      geometry.width,
      geometry.height,
      geometry.lineHeight,
      lines.length,
    ];
    for (final line in lines) {
      final text = line.text.codeUnits.take(255).toList();
      bytes
        ..add(line.kind.wire)
        ..add(text.length)
        ..addAll(text);
    }
    return Uint8List.fromList(bytes);
  }

  /// Font 0: leave the caption screen (back to the text layout).
  static Uint8List leave() => Uint8List.fromList(List.filled(7, 0));
}

/// Keeps Halo on the newest caption screen without queueing a backlog: one
/// write in flight, newer screens replace the waiting one, and a write the
/// bus skipped (Halo speaker audio owns the link) is retried.
class CaptionsHaloSender {
  CaptionsHaloSender(this._send, this.geometry);

  static final _log = Logger('CaptionsHaloSender');
  static const Duration _skipRetry = Duration(milliseconds: 150);
  static const int _maxRetries = 20;

  final TeleprompterBusSend _send;
  final TeleprompterGeometry geometry;

  List<CaptionLine>? _wanted;
  List<CaptionLine>? _shown;
  bool _inFlight = false;
  bool _closed = false;
  int _retries = 0;
  Timer? _retry;

  int sent = 0;
  int skipped = 0;
  int failed = 0;

  /// Shows [lines] (already wrapped to [geometry]).
  void show(List<CaptionLine> lines) {
    if (_closed) {
      return;
    }
    _wanted = lines;
    _retries = 0;
    unawaited(_pump());
  }

  /// Stops sending and leaves the last screen on Halo.
  void detach() {
    _closed = true;
    _retry?.cancel();
  }

  /// Leaves the caption screen on Halo.
  Future<void> close() async {
    detach();
    await _write(CaptionsHaloWire.leave());
  }

  Future<void> _pump() async {
    if (_inFlight || _closed) {
      return;
    }
    _inFlight = true;
    try {
      while (!_closed && _wanted != null && !_same(_wanted!, _shown)) {
        final lines = _wanted!;
        if (!await _write(CaptionsHaloWire.screen(geometry, lines))) {
          _retry?.cancel();
          if (++_retries <= _maxRetries) {
            _retry = Timer(_skipRetry, () => unawaited(_pump()));
          }
          return;
        }
        _retries = 0;
        _shown = lines;
      }
    } finally {
      _inFlight = false;
    }
  }

  static bool _same(List<CaptionLine> a, List<CaptionLine>? b) {
    if (b == null || a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  Future<bool> _write(Uint8List payload) async {
    try {
      final ok = await _send(DeviceProtocolFlags.captionsScreenFlag, payload);
      if (ok) {
        sent++;
      } else {
        skipped++;
      }
      return ok;
    } catch (e) {
      failed++;
      _log.warning('captions write failed: $e');
      return false;
    }
  }
}
