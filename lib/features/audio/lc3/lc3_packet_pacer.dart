import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:logging/logging.dart';

final _log = Logger("packet_pacer");

class Lc3PacketPacer {
  final Queue<Uint8List> _buffer = Queue();
  Timer? _pacerTimer;
  final int intervalMs;
  bool _reportWhenDone = false;
  Function? _doneCallback;
  bool _sending = false;
  bool _disposed = false;

  // Max ms of audio to buffer before dropping oldest packets
  // NB: if whole clips are encoded for playback, this buffer should
  // be large (e.g. 30s), so we're just protecting against infinite buildup
  final int maxBufferDelayFrames;

  // Function to call to send data
  final Function(Uint8List) sendAudio;

  // Optional function to check if Bluetooth is connected
  final bool Function()? isConnected;

  /// Creates an LC3 packet pacer that sends packets at regular intervals.
  /// [intervalMs] is the target interval between packets (e.g. 10ms).
  /// [maxBufferDelayFrames] is the max buffer size in lc3 frames before dropping packets (e.g. 3000 for 30s at 10ms).
  /// [sendAudio] is the function to call to send each packet.
  /// [isConnected] is an optional function to check if Bluetooth is connected before sending.
  Lc3PacketPacer({
    required this.intervalMs,
    required this.maxBufferDelayFrames,
    required this.sendAudio,
    this.isConnected,
  });

  void onNewPacketReceived(Uint8List packet) {
    if (_disposed) {
      return;
    }
    // afety: Prevent infinite lag (and memory exhaustion) if buffer is full, skip adding new packets
    // Safety: Prevent infinite lag (and memory exhaustion)
    // If buffer is full, drop oldest packets to make room (sliding window)
    // instead of rejecting new ones (which causes gaps at the end).
    if (_buffer.length >= maxBufferDelayFrames) {
      _buffer.removeFirst();
      if (_buffer.length % 100 == 0) {
        _log.warning(
          "[HALO_BACKPRESSURE] Buffer full (${_buffer.length}), dropping oldest packet to catch up",
        );
      }
    }

    // Only drop oldest if buffer is extremely overfilled (redundant safety)
    if (_buffer.length > maxBufferDelayFrames + 20) {
      while (_buffer.length > maxBufferDelayFrames) {
        _buffer.removeFirst();
      }
    }
    _buffer.add(packet);
    // 3. Start the pacer if not running
    if (_pacerTimer == null || !_pacerTimer!.isActive) {
      _startPacing();
    }
  }

  void setDoneCallback(Function doneCallback) {
    // When the user indicates no more packets will be added,
    // we can check to see if the buffer is already empty
    // (already played out) and call the doneCallback immediately.
    // Otherwise, we set a flag so that the periodic timer checks
    // for buffer emptiness on each tick,and calls the doneCallback when empty.
    if (_buffer.isEmpty) {
      doneCallback();
      _reportWhenDone = false;
    } else {
      _reportWhenDone = true;
      _doneCallback = doneCallback;
    }
  }

  void _startPacing() {
    _pacerTimer?.cancel();

    // Use periodic timer for the "metronome" beat
    _pacerTimer = Timer.periodic(Duration(milliseconds: intervalMs), (
      timer,
    ) async {
      // Skip if previous send is still in progress (prevents concurrent BLE writes)
      if (_sending || _disposed) {
        return;
      }

      // Check if Bluetooth is still connected
      final connected = isConnected?.call() ?? true;
      if (!connected) {
        _log.info(
          "Bluetooth disconnected - stopping packet pacer and clearing buffer",
        );
        timer.cancel();
        _buffer.clear();
        _reportWhenDone = false;
        _doneCallback = null;
        return;
      }

      if (_buffer.isEmpty) {
        // Buffer underrun: Stop timer to save resources
        timer.cancel();

        if (_reportWhenDone && _doneCallback != null) {
          _doneCallback!();
          _reportWhenDone = false;
          _doneCallback = null;
        }

        return;
      }

      final packet = _buffer.removeFirst();

      // Double-check connection right before sending to catch race conditions
      final stillConnected = isConnected?.call() ?? true;
      if (!stillConnected) {
        // Connection lost while processing buffer - stop immediately
        timer.cancel();
        _buffer.clear();
        _reportWhenDone = false;
        _doneCallback = null;
        return;
      }

      _sending = true;
      try {
        await sendAudio(packet);
        //_log.finest(() => "Sent LC3 packet of size ${packet.length}");
      } catch (e) {
        // Only log if we think we're still connected (avoids spam during disconnect)
        final connected = isConnected?.call() ?? true;
        if (connected) {
          _log.info("BLE Error: $e");
        }
      } finally {
        _sending = false;
      }
    });
  }

  void clear() {
    _buffer.clear();
  }

  void dispose() {
    _disposed = true;
    _pacerTimer?.cancel();
    _buffer.clear();
  }
}
