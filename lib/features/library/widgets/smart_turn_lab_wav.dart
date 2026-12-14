import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/utils/bytes_to_wav.dart';
import 'package:noa/core/utils/save_file_directory.dart';

/// Float PCM → WAV for the Smart Turn lab (16 kHz mono 16-bit).
abstract final class SmartTurnLabWav {
  static final _log = Logger('SmartTurnLab');
  static const folderName = 'smart_turn_lab';

  static Uint8List int16Bytes(List<double> samples) {
    final out = ByteData(samples.length * 2);
    for (var i = 0; i < samples.length; i++) {
      final clipped = samples[i].clamp(-1.0, 1.0);
      out.setInt16(i * 2, (clipped * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  static Uint8List wavBytes(
    List<double> samples, {
    int sampleRate = SpeakerIdConstants.sampleRate,
  }) {
    return bytesToWav(int16Bytes(samples), 16, sampleRate);
  }

  static String fileStamp(DateTime at) {
    return at.toIso8601String().replaceAll(':', '-').replaceAll('.', '-');
  }

  static String sanitizeName(String raw) {
    final name = raw.trim().replaceAll(RegExp(r'[/\\]+'), '_');
    if (name.isEmpty || name == '.' || name == '..') {
      return 'clip.wav';
    }
    return name;
  }

  static Future<Directory> directory() async {
    final docs = await SaveFileDirectory.resolve('documents');
    final dir = Directory('${docs.path}/$folderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String> writeWavFile({
    required List<double> samples,
    required String fileName,
  }) async {
    if (samples.isEmpty) {
      throw StateError('No audio to save');
    }
    final dir = await directory();
    final file = File('${dir.path}/${sanitizeName(fileName)}');
    await file.writeAsBytes(wavBytes(samples), flush: true);
    _log.info('Wrote ${file.path} (${samples.length} samples)');
    return file.path;
  }

  static Future<String> writeTextFile({
    required String text,
    required String fileName,
  }) async {
    final dir = await directory();
    final file = File('${dir.path}/${sanitizeName(fileName)}');
    await file.writeAsString(text, flush: true);
    return file.path;
  }
}
