import 'dart:async';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';

/// Sends one message through `HaloDeviceBus.send`; false = the bus skipped it.
typedef TeleprompterBusSend = Future<bool> Function(
  int flag,
  Uint8List payload,
);

/// Payloads for the Lua Teleprompter view (`view/teleprompter_view.lua`).
abstract final class TeleprompterHaloWire {
  /// `[font][rows][ascii words]`, clamped like [TeleprompterGeometry]. An
  /// empty [script] leaves Teleprompter.
  static Uint8List script(
    TeleprompterScript script, {
    required int fontPx,
    required int rows,
  }) {
    final font = TeleprompterGeometry.normalizeFont(fontPx);
    final text = script.text.codeUnits;
    return Uint8List.fromList([
      font,
      TeleprompterGeometry.clampRows(font, rows),
      ...text,
    ]);
  }

  /// `[hi][lo]` 1-based current word.
  static Uint8List cursor(int word) {
    final w = word.clamp(0, 0xFFFF);
    return Uint8List.fromList([w >> 8, w & 0xFF]);
  }
}

/// Keeps the Halo highlight on the newest word without queueing a backlog:
/// one cursor write in flight, later moves coalesce into the next write, and
/// a write the bus skipped (Halo speaker audio owns the link) is retried.
class TeleprompterHaloSender {
  TeleprompterHaloSender(this._send);

  static final _log = Logger('TeleprompterHaloSender');
  static const Duration _skipRetry = Duration(milliseconds: 120);

  /// Retries before giving up until the next move (~3 s: Halo is gone or
  /// speaker audio holds the link for long).
  static const int _maxRetries = 25;

  final TeleprompterBusSend _send;

  int _wanted = 0;
  int _shown = -1;
  bool _inFlight = false;
  bool _closed = false;
  Timer? _retry;
  int _retries = 0;

  int sent = 0;
  int skipped = 0;
  int failed = 0;
  final List<int> sendMs = [];

  /// Lays the script out on Halo (and resets the highlight). Returns false
  /// when the bus skipped it or the write failed.
  Future<bool> showScript(
    TeleprompterScript script, {
    required int fontPx,
    required int rows,
  }) async {
    _closed = false;
    _shown = 0;
    _wanted = 0;
    return _write(
      DeviceProtocolFlags.teleprompterScriptFlag,
      TeleprompterHaloWire.script(script, fontPx: fontPx, rows: rows),
    );
  }

  /// Moves the highlight to the 1-based [word].
  void setWord(int word) {
    if (_closed) {
      return;
    }
    _wanted = word;
    _retries = 0;
    unawaited(_pump());
  }

  /// Stops sending and leaves the last screen on Halo.
  void detach() {
    _closed = true;
    _retry?.cancel();
    _retry = null;
  }

  /// Leaves Teleprompter on Halo (back to the text layout).
  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    _retry = null;
    await _write(
      DeviceProtocolFlags.teleprompterScriptFlag,
      TeleprompterHaloWire.script(
        TeleprompterScript.parse(''),
        fontPx: 16,
        rows: 4,
      ),
    );
  }

  Future<void> _pump() async {
    if (_inFlight || _closed) {
      return;
    }
    _inFlight = true;
    try {
      while (!_closed && _wanted != _shown) {
        final word = _wanted;
        final ok = await _write(
          DeviceProtocolFlags.teleprompterCursorFlag,
          TeleprompterHaloWire.cursor(word),
        );
        if (!ok) {
          _retry?.cancel();
          if (++_retries <= _maxRetries) {
            _retry = Timer(_skipRetry, () => unawaited(_pump()));
          }
          return;
        }
        _retries = 0;
        _shown = word;
      }
    } finally {
      _inFlight = false;
    }
  }

  Future<bool> _write(int flag, Uint8List payload) async {
    final watch = Stopwatch()..start();
    try {
      final ok = await _send(flag, payload);
      if (ok) {
        sent++;
        sendMs.add(watch.elapsedMilliseconds);
        if (sendMs.length > 200) {
          sendMs.removeAt(0);
        }
      } else {
        skipped++;
      }
      return ok;
    } catch (e) {
      failed++;
      _log.warning('Teleprompter write 0x${flag.toRadixString(16)} failed: $e');
      return false;
    }
  }
}
