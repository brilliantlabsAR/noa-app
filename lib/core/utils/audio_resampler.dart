import 'dart:typed_data';

/// Standalone audio resampling utilities.
/// Primary use-case: downsample 16kHz/16-bit signed PCM from the Halo mic
/// to 8kHz/8-bit unsigned PCM for LiveKit STT, which was designed for the
/// original 8kHz audio format.
class AudioResampler {
  // Private constructor — static utility only.
  const AudioResampler._();

  /// Downsample 16kHz 16-bit signed LE PCM → 8kHz 8-bit **signed** PCM.
  ///
  /// Output matches the encoding the Halo mic natively produces at 8kHz/8-bit
  /// and what the LiveKit agent's STT is configured to receive:
  ///   • Signed int8 stored as uint8 twos-complement (DC centre = 0x00).
  ///
  /// Algorithm:
  ///   1. Average adjacent sample pairs (2-tap box filter) — reduces aliasing.
  ///   2. Right-shift 8 bits (int16 → int8 range).
  ///   3. Reinterpret as uint8 via `& 0xFF` (twos-complement, no DC offset).
  static Uint8List downsample16to8(Uint8List bytes) {
    final sampleCount16k = bytes.length ~/ 2;
    if (sampleCount16k < 2) {
      return Uint8List(0);
    }

    // Each output sample comes from averaging two consecutive 16-bit inputs.
    final sampleCount8k = sampleCount16k ~/ 2;
    final out = Uint8List(sampleCount8k);
    final view = ByteData.sublistView(bytes);

    for (int i = 0; i < sampleCount8k; i++) {
      // Average a pair of adjacent 16-bit samples (simple anti-aliasing)
      final int16a = view.getInt16(i * 4, Endian.little);
      final int16b = view.getInt16(i * 4 + 2, Endian.little);
      final avg = (int16a + int16b) >> 1; // Dart ints are 64-bit — no overflow
      // Shift to 8-bit range; reinterpret as signed uint8 (twos-complement)
      out[i] = (avg >> 8) & 0xFF;
    }
    return out;
  }

  /// Downsample a [List<double>] of normalised float samples at 16kHz
  /// to 8kHz by simple 2:1 decimation.
  ///
  /// Input/output values are in the range [-1.0, 1.0].
  ///
  /// Useful for feeding the VAD or WW model with downsampled audio if ever
  /// needed, or for direct float-domain processing.
  static List<double> downsampleFloats16to8(List<double> samples) {
    final count = samples.length ~/ 2;
    final out = List<double>.filled(count, 0.0);
    for (int i = 0; i < count; i++) {
      out[i] = samples[i * 2];
    }
    return out;
  }

  /// Convert 16kHz 16-bit signed LE PCM bytes to normalised float samples.
  ///
  /// Each pair of bytes is interpreted as a signed little-endian int16
  /// and mapped to the range [-1.0, 1.0].
  static List<double> pcm16ToFloat(Uint8List bytes) {
    final n = bytes.length ~/ 2;
    if (n == 0) {
      return const [];
    }
    final floats = pcm16LeToFloat32(bytes);
    return floats.map((s) => s.toDouble()).toList(growable: false);
  }

  /// True when [bytes] begins with a RIFF/WAVE header.
  static bool isWav(Uint8List bytes) {
    if (bytes.length < 12) {
      return false;
    }
    return bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45;
  }

  /// Extracts raw PCM payload from a WAV container (RIFF/WAVE).
  ///
  /// Returns `null` when the buffer is not WAV or the data chunk is missing.
  static Uint8List? extractWavPcm(Uint8List bytes) {
    if (!isWav(bytes) || bytes.length < 44) {
      return null;
    }

    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = ByteData.sublistView(
        bytes,
        offset + 4,
        offset + 8,
      ).getUint32(0, Endian.little);
      offset += 8;
      if (offset + chunkSize > bytes.length) {
        break;
      }
      if (chunkId == 'data') {
        return bytes.sublist(offset, offset + chunkSize);
      }
      offset += chunkSize;
      if (chunkSize.isOdd) {
        offset++;
      }
    }
    return null;
  }

  /// 16-bit signed little-endian PCM → normalised [Float64List] in [-1, 1].
  static Float64List pcm16LeToFloat64(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount == 0) {
      return Float64List(0);
    }
    final view = ByteData.sublistView(pcmBytes, 0, sampleCount * 2);
    final out = Float64List(sampleCount);
    for (var i = 0; i < sampleCount; i++) {
      out[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return out;
  }

  /// Upsample normalised float samples to [targetRate] via linear interpolation.
  static Float64List upsampleFloat64(
    Float64List samples,
    int sourceRate,
    int targetRate,
  ) {
    if (samples.isEmpty || sourceRate == targetRate) {
      return samples;
    }
    if (sourceRate <= 0 || targetRate <= 0) {
      return samples;
    }
    final ratio = targetRate / sourceRate;
    final outLen = (samples.length * ratio).ceil();
    final out = Float64List(outLen);
    for (var i = 0; i < outLen; i++) {
      final srcPos = i / ratio;
      final idx = srcPos.floor();
      final frac = srcPos - idx;
      if (idx + 1 < samples.length) {
        out[i] = samples[idx] * (1.0 - frac) + samples[idx + 1] * frac;
      } else if (idx < samples.length) {
        out[i] = samples[idx];
      }
    }
    return out;
  }

  /// 16-bit signed little-endian PCM → normalised [Float32List] in [-1, 1].
  static Float32List pcm16LeToFloat32(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount == 0) {
      return Float32List(0);
    }
    final view = ByteData.sublistView(pcmBytes, 0, sampleCount * 2);
    final out = Float32List(sampleCount);
    for (var i = 0; i < sampleCount; i++) {
      out[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return out;
  }

  /// Converts microphone / file bytes into Whisper-ready float32 mono samples.
  ///
  /// Priority:
  /// 1. WAV (RIFF) from [SimpleDeviceExecutor] mic recordings
  /// 2. Raw 16-bit PCM LE (even byte length)
  /// 3. Raw float32 LE (legacy / pipeline buffers)
  /// 4. 8-bit unsigned PCM fallback
  static Float32List bytesToWhisperFloat32(Uint8List bytes) {
    if (bytes.isEmpty) {
      return Float32List(0);
    }

    if (isWav(bytes)) {
      final pcm = extractWavPcm(bytes);
      if (pcm != null && pcm.isNotEmpty) {
        return pcm16LeToFloat32(pcm);
      }
      return Float32List(0);
    }

    if (bytes.length >= 2 && bytes.length.isEven) {
      return pcm16LeToFloat32(bytes);
    }

    if (bytes.length >= 4 && bytes.lengthInBytes % 4 == 0) {
      return bytes.buffer.asFloat32List(
        bytes.offsetInBytes,
        bytes.lengthInBytes ~/ 4,
      );
    }

    final out = Float32List(bytes.length);
    for (var i = 0; i < bytes.length; i++) {
      out[i] = (bytes[i] - 128) / 128.0;
    }
    return out;
  }
}
