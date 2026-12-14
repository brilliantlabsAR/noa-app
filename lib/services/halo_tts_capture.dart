import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/core/utils/bytes_to_wav.dart';
import 'package:noa/core/utils/save_file_directory.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// Dev Tools: keeps the PCM of the last Halo TTS reply (lead-in + speech,
/// before loudness conditioning) and writes it as a WAV when the reply ends.
///
/// Pair with the mic pipeline recording to tell "TTS never said the first
/// word" from "Halo speaker never played it".
abstract final class HaloTtsCapture {
  static final _log = Logger('HaloTtsCapture');
  static const fileName = 'halo-tts-last-reply.wav';
  static const _sampleRateHz = 16000;

  /// ~2 min of 16 kHz mono PCM16.
  static const _maxBytes = _sampleRateHz * 2 * 120;

  static final BytesBuilder _buffer = BytesBuilder(copy: true);

  static bool get enabled => UserPrefs().haloTtsCaptureLastReply;

  /// New reply: drop the previous one.
  static void begin() {
    if (!enabled) {
      return;
    }
    _buffer.clear();
  }

  static void add(Uint8List pcm, {required int sampleRateHz}) {
    if (!enabled || sampleRateHz != _sampleRateHz) {
      return;
    }
    if (_buffer.length + pcm.length > _maxBytes) {
      return;
    }
    _buffer.add(pcm);
  }

  /// Writes the captured reply; no-op when disabled or empty.
  static Future<void> finish() async {
    if (!enabled || _buffer.isEmpty) {
      return;
    }
    final pcm = _buffer.takeBytes();
    try {
      final file = await lastFile();
      await file.writeAsBytes(bytesToWav(pcm, 16, _sampleRateHz), flush: true);
      _log.info(
        '[TTS_CAPTURE] saved ${pcm.length ~/ 2} samples '
        '(${pcm.length ~/ 2 * 1000 ~/ _sampleRateHz} ms) → ${file.path}',
      );
    } catch (e) {
      _log.warning('[TTS_CAPTURE] save failed: $e');
    }
  }

  static Future<File> lastFile() async {
    final docs = await SaveFileDirectory.resolve('documents');
    return File('${docs.path}/$fileName');
  }
}
