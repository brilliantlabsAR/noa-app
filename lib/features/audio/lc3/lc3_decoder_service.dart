import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:logging/logging.dart';

import 'lc3_bindings.dart';

final _log = Logger('Lc3DecoderService');

/// Configuration passed from the UI isolate to the decoder isolate.
class _IsolateConfig {
  final SendPort uiSendPort;
  final int sampleRateHz;
  final int frameDurationUs;
  final int bitrate;

  _IsolateConfig({
    required this.uiSendPort,
    required this.sampleRateHz,
    required this.frameDurationUs,
    required this.bitrate,
  });
}

///
/// Manages the LC3 decoding isolate.
///
class Lc3DecoderService {
  // Retained to prevent GC of the live isolate object.
  // ignore: unused_field
  Isolate? _isolate;
  final ReceivePort _uiReceivePort = ReceivePort();
  SendPort? _isolateSendPort;
  final Completer<void> _isolateReadyCompleter = Completer<void>();

  /// Emits decoded PCM frames as [Uint8List] (16-bit signed LE at [sampleRateHz]).
  final StreamController<Uint8List> _outputStreamController =
      StreamController.broadcast();
  Stream<Uint8List> get outputStream => _outputStreamController.stream;

  /// Spawns the decoder isolate.
  Future<void> init({
    int sampleRateHz = 16000,
    int frameDurationUs = 10000, // 10 ms frames
    int bitrate = 32000, // 32 kbps
  }) async {
    _log.info(
      '[LC3Decoder] Spawning isolate (${sampleRateHz}Hz ${frameDurationUs ~/ 1000}ms ${bitrate ~/ 1000}kbps)',
    );
    final config = _IsolateConfig(
      uiSendPort: _uiReceivePort.sendPort,
      sampleRateHz: sampleRateHz,
      frameDurationUs: frameDurationUs,
      bitrate: bitrate,
    );

    _uiReceivePort.listen(_handleIsolateMessage);
    _isolate = await Isolate.spawn(_lc3DecoderIsolate, config);
    return _isolateReadyCompleter.future;
  }

  void _handleIsolateMessage(dynamic message) {
    if (message is SendPort) {
      _isolateSendPort = message;
      _isolateReadyCompleter.complete();
    } else if (message is TransferableTypedData) {
      final pcmFrame = message.materialize().asUint8List();
      _outputStreamController.add(pcmFrame);
    } else if (message is String) {
      _log.info(message);
      if (message.contains(_resetAckMarker)) {
        final ack = _resetAck;
        _resetAck = null;
        if (ack != null && !ack.isCompleted) {
          ack.complete();
        }
      }
    }
  }

  final List<int> _buffer = [];
  Completer<void>? _resetAck;

  static const _resetAckMarker = 'Codec state reset';

  /// Flushes leftover bytes from a previous mic session.
  /// Call this whenever the Halo mic stops and restarts (e.g. after agent TTS)
  /// so stale bytes don't misalign the next LC3 frame assembly.
  void clearBuffer() => _buffer.clear();

  /// Resets the LC3 codec's internal state (MDCT overlap, spectral history)
  /// inside the decoder isolate WITHOUT destroying the isolate.
  ///
  /// Call this after a Halo mic stop→start cycle. The new LC3 stream starts
  /// from frame 0, but the decoder's stale overlap buffer from the previous
  /// stream causes it to produce zeros until the internal state flushes
  /// (which can take 10+ seconds). Re-calling lc3_setup_decoder on the
  /// same memory zeroes all internal state instantly.
  void resetDecoder() {
    _buffer.clear();
    _isolateSendPort?.send('RESET');
  }

  /// Like [resetDecoder] but waits until the isolate confirms MDCT state cleared.
  Future<void> resetDecoderAsync() async {
    _buffer.clear();
    if (_isolateSendPort == null) {
      return;
    }
    final ack = Completer<void>();
    _resetAck = ack;
    _isolateSendPort!.send('RESET');
    try {
      await ack.future.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () {
          _log.warning('[LC3Decoder] Reset ack timeout — proceeding anyway');
        },
      );
    } finally {
      if (_resetAck == ack) {
        _resetAck = null;
      }
    }
  }

  DateTime? _lastNotReadyLog;
  int _notReadyDropCount = 0;

  /// Receives raw BLE bytes. Accumulates them in a buffer and slices them
  void sendBytes(List<int> bytes) {
    if (_isolateSendPort == null) {
      _notReadyDropCount++;
      final now = DateTime.now();
      final last = _lastNotReadyLog;
      if (last == null || now.difference(last) >= const Duration(seconds: 2)) {
        _log.warning(
          'Decoder isolate not ready — dropped $_notReadyDropCount frame(s)',
        );
        _lastNotReadyLog = now;
        _notReadyDropCount = 0;
      }
      return;
    }

    _buffer.addAll(bytes);

    while (_buffer.length >= 40) {
      final frame = Uint8List.fromList(_buffer.sublist(0, 40));
      _buffer.removeRange(0, 40);

      try {
        _isolateSendPort!.send(TransferableTypedData.fromList([frame]));
      } catch (e) {
        _log.warning('Could not transfer LC3 frame zero-copy, copying. $e');
        _isolateSendPort!.send(
          TransferableTypedData.fromList([Uint8List.fromList(frame)]),
        );
      }
    }
  }

  /// Shuts down the isolate and cleans up resources.
  /// Send a `'CLOSE'` message so the isolate can exit the `await for` loop
  /// normally, clean up the LC3/calloc native memory, and shut down properly.
  ///
  /// Do NOT use `Isolate.kill(priority: Isolate.immediate)`. If the isolate
  /// gets killed while it's inside an FFI call (like `lc3_decode` or
  /// `calloc.free`), it may leave a native pthread mutex locked. Then the main
  /// thread can get stuck in `__psynch_mutexwait`, and iOS might kill the app.
  ///
  void dispose() {
    _log.info('[LC3Decoder] Disposing — sending CLOSE to isolate');
    _isolateSendPort?.send('CLOSE');
    _isolate = null;
    _uiReceivePort.close();
    _outputStreamController.close();
    _log.info('[LC3Decoder] Disposed (isolate message sent, ports closed)');
  }
}

// -----------------------------------------------------------------------------
// --- DECODER ISOLATE ENTRY POINT ---
// Runs on a separate isolate to keep decoding off the UI thread.
// -----------------------------------------------------------------------------

Future<void> _lc3DecoderIsolate(_IsolateConfig config) async {
  final uiSendPort = config.uiSendPort;
  final isolateReceivePort = ReceivePort();

  uiSendPort.send(isolateReceivePort.sendPort);

  final Lc3Bindings bindings;
  try {
    bindings = Lc3Bindings();
  } catch (e) {
    uiSendPort.send('Error: Could not load liblc3. $e');
    return;
  }

  // --- Calculate frame sizes ---
  const int bytesPerSample = 2; // 16-bit PCM
  const int channels = 1; // mono
  const int pcmFormat = LC3_PCM_FORMAT_S16;

  final int samplesPerFrame =
      (config.sampleRateHz * config.frameDurationUs) ~/ 1000000;
  final int pcmFrameSizeBytes = samplesPerFrame * channels * bytesPerSample;

  // LC3 frame size in bytes from bitrate and frame duration
  final int lc3FrameSizeBytes =
      (config.bitrate / 8 * (config.frameDurationUs / 1000000)).ceil();

  // --- Allocate native memory ---
  Pointer<Void> decoderMem;
  Pointer<Void> decoder;
  Pointer<Uint8> lc3InPtr;
  Pointer<Uint8> pcmOutPtr;

  try {
    final int decoderStructSize = bindings.lc3_decoder_size(
      config.frameDurationUs,
      config.sampleRateHz,
    );

    if (decoderStructSize <= 0) {
      uiSendPort.send('Error: lc3_decoder_size returned $decoderStructSize');
      return;
    }

    decoderMem = calloc<Uint8>(decoderStructSize).cast<Void>();

    decoder = bindings.lc3_setup_decoder(
      config.frameDurationUs,
      config.sampleRateHz,
      0, // sr_pcm_hz = 0 means same as sr_hz
      decoderMem,
    );

    if (decoder == nullptr) {
      uiSendPort.send('Error: Failed to setup LC3 decoder.');
      calloc.free(decoderMem);
      return;
    }

    lc3InPtr = calloc<Uint8>(lc3FrameSizeBytes);
    pcmOutPtr = calloc<Uint8>(pcmFrameSizeBytes);

    uiSendPort.send(
      'LC3 Decoder ready: ${config.sampleRateHz}Hz '
      '${config.frameDurationUs ~/ 1000}ms frames '
      '${config.bitrate ~/ 1000}kbps '
      '($lc3FrameSizeBytes→$pcmFrameSizeBytes bytes)',
    );
  } catch (e) {
    uiSendPort.send('Error: Failed to set up decoder: $e');
    return;
  }

  await for (final dynamic message in isolateReceivePort) {
    if (message is TransferableTypedData) {
      final lc3Frame = message.materialize().asUint8List();

      // Copy LC3 frame into native input buffer
      final lc3Dst = lc3InPtr.asTypedList(lc3FrameSizeBytes);
      final copyLen = lc3Frame.length.clamp(0, lc3FrameSizeBytes);
      lc3Dst.setRange(0, copyLen, lc3Frame);

      // Decode
      final result = bindings.lc3_decode(
        decoder,
        lc3InPtr.cast<Void>(),
        copyLen,
        pcmFormat,
        pcmOutPtr.cast<Void>(),
        1, // stride (samples, mono = 1)
      );

      if (result >= 0) {
        final pcmView = pcmOutPtr.asTypedList(pcmFrameSizeBytes);
        uiSendPort.send(TransferableTypedData.fromList([pcmView]));
      } else {
        uiSendPort.send('Error: lc3_decode failed with code $result');
      }
    } else if (message == 'RESET') {
      // Re-initialize the decoder on the same memory block.
      // lc3_setup_decoder zeroes all internal state (MDCT overlap,
      // spectral history) so the next frame decodes cleanly against
      // a fresh context instead of stale overlap from the old stream.
      decoder = bindings.lc3_setup_decoder(
        config.frameDurationUs,
        config.sampleRateHz,
        0,
        decoderMem,
      );
      uiSendPort.send('[LC3Decoder] Codec state reset (MDCT overlap cleared)');
    } else if (message == 'CLOSE') {
      break;
    }
  }

  // Cleanup
  calloc.free(decoderMem);
  calloc.free(lc3InPtr);
  calloc.free(pcmOutPtr);
  isolateReceivePort.close();
  uiSendPort.send('LC3 Decoder isolate shut down.');
}
