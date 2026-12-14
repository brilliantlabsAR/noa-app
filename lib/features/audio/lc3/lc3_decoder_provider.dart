import 'dart:async';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'lc3_decoder_service.dart';

part 'lc3_decoder_provider.g.dart';

/// Global flag: set `true` when the Halo mic streams LC3-encoded audio,
/// `false` for raw 16-bit PCM. Kept here so every consumer (VAS, LiveKit,
/// MiniApp, …)
const bool kMicUsesLc3 = true;

const Duration kLc3DecoderReadyTimeout = Duration(seconds: 12);

/// Singleton Riverpod provider for the shared [Lc3DecoderService] isolate.
///
/// ### Design
/// One isolate decodes all LC3 frames from the Halo mic. Any number of
/// consumers (VAS, LiveKit, MiniApp, Game, Genesis Etc) can subscribe to [outputStream]
/// simultaneously — it is a Dart broadcast stream so every subscriber
/// receives every decoded PCM frame with zero extra decoding work.
///
/// ### Lifecycle
/// * **[ensureReady]** — await until isolate is ready before feeding BLE.
/// * **[initialize]** — idempotent spawn; concurrent callers share one Future.
/// * **[sendBytes]** / **[clearBuffer]** / **[disposeDecoder]** — see methods.
@Riverpod(keepAlive: true)
class Lc3DecoderNotifier extends _$Lc3DecoderNotifier {
  static final _log = Logger('Lc3DecoderNotifier');
  Lc3DecoderService? _service;

  Future<void>? _initializeFuture;

  @override
  bool build() {
    // State is "isReady" — consumers can watch() this to react when the
    // decoder becomes available.
    ref.onDispose(() {
      _log.info(
        '[LC3DecoderProvider] Riverpod onDispose — tearing down decoder',
      );
      _doDispose();
    });
    return false;
  }

  // ── Public API ─────────────────────────────────────────────────

  /// Await until the shared decoder isolate is ready.
  Future<void> ensureReady({Duration timeout = kLc3DecoderReadyTimeout}) async {
    final awaited = initialize();
    try {
      await awaited.timeout(timeout);
    } on TimeoutException {
      _log.warning(
        '[LC3DecoderProvider] ensureReady timed out after '
        '${timeout.inMilliseconds}ms — discarding stuck decoder',
      );
      // Concurrent callers share one init Future: a spawn that never reports
      // ready (10-05, under model-compile load) made every later retry wait
      // on it and time out too. Drop it so the next attempt spawns fresh —
      // but only that one: a second waiter timing out later must not kill
      // the fresh spawn the first retry already started.
      if (identical(_initializeFuture, awaited)) {
        _doDispose();
      }
      throw TimeoutException(
        'LC3 decoder init timed out after ${timeout.inMilliseconds}ms',
        timeout,
      );
    }
    if (state && _service != null) {
      return;
    }
    try {
      await initialize().timeout(timeout);
    } on TimeoutException {
      _doDispose();
      throw TimeoutException(
        'LC3 decoder init timed out after retry '
        '(${timeout.inMilliseconds}ms)',
        timeout,
      );
    }
    if (!state || _service == null) {
      throw StateError('LC3 decoder failed to become ready');
    }
  }

  /// Idempotent isolate spawn; concurrent callers await the same Future.
  Future<void> initialize({
    int sampleRateHz = 16000,
    int frameDurationUs = 10000, // 10 ms frames
    int bitrate = 32000, // 32 kbps
  }) async {
    while (true) {
      if (state && _service != null) {
        return;
      }
      final inFlight = _initializeFuture;
      if (inFlight != null) {
        _log.fine(
          '[LC3DecoderProvider] initialize() — awaiting in-flight init',
        );
        try {
          await inFlight;
        } catch (_) {}
        continue;
      }
      final future = _initializeLocked(
        sampleRateHz: sampleRateHz,
        frameDurationUs: frameDurationUs,
        bitrate: bitrate,
      );
      _initializeFuture = future;
      try {
        await future;
      } finally {
        if (identical(_initializeFuture, future)) {
          _initializeFuture = null;
        }
      }
      return;
    }
  }

  Future<void> _initializeLocked({
    required int sampleRateHz,
    required int frameDurationUs,
    required int bitrate,
  }) async {
    if (state && _service != null) {
      return;
    }
    _log.info('[LC3DecoderProvider] Initializing shared decoder isolate');
    final service = Lc3DecoderService();
    _service = service;
    try {
      await service.init(
        sampleRateHz: sampleRateHz,
        frameDurationUs: frameDurationUs,
        bitrate: bitrate,
      );
      if (!identical(_service, service)) {
        service.dispose();
        return;
      }
      _log.info('[LC3DecoderProvider] Decoder ready');
      state = true;
    } catch (e, st) {
      _log.warning('[LC3DecoderProvider] initialize failed: $e', e, st);
      if (identical(_service, service)) {
        _service = null;
        state = false;
      }
      rethrow;
    }
  }

  /// Feed raw BLE bytes from the Halo mic into the decoder.
  /// Call from the consumer that owns the BLE audio subscription.
  void sendBytes(List<int> bytes) => _service?.sendBytes(bytes);

  /// Flush the internal byte accumulator.
  /// Call whenever the Halo mic restarts (mute/unmute) to prevent
  /// stale bytes from misaligning the next frame.
  void clearBuffer() => _service?.clearBuffer();

  /// Reset the LC3 codec's internal state (MDCT overlap, spectral history).
  /// Call after a Halo mic stop→start cycle to prevent stale decoder state
  /// from producing zeros on the new stream.
  void resetDecoder() => _service?.resetDecoder();

  /// Reset and wait for the isolate to confirm codec state is cleared.
  Future<void> resetDecoderAsync() async {
    final service = _service;
    if (service != null) {
      await service.resetDecoderAsync();
    }
  }

  /// Broadcast stream of decoded 16-bit signed LE PCM frames
  /// (16 kHz, mono, 10 ms / frame = 320 bytes each).
  ///
  /// Returns `null` before [initialize] is called.
  Stream<Uint8List>? get outputStream => _service?.outputStream;

  /// Tear down the isolate and release native memory.
  /// The provider itself (Riverpod) stays alive; call [initialize] again
  /// to restart.
  void disposeDecoder() {
    _log.info(
      '[LC3DecoderProvider] disposeDecoder() called — shutting down isolate',
    );
    _doDispose();
    state = false;
  }

  // ── Internals ──────────────────────────────────────────────────

  void _doDispose() {
    _initializeFuture = null;
    if (_service == null) {
      return;
    }
    _service!.dispose();
    _service = null;
    _log.info('[LC3DecoderProvider] Decoder service disposed');
  }
}
