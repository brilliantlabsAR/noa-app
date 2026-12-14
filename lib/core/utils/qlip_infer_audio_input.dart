import 'dart:io';
import 'dart:typed_data';

/// Builds the QlipSdk infer `audio` value for VAD, wake word, and Whisper.
///
/// Android's TypesConverter expects a raw numeric buffer ([Float64List] or
/// [List<double>]). The typed `{data, shape, dtype}` map is treated as a
/// non-numeric tensor and fails with "Cannot parse 'audio' input."
///
/// iOS expects the typed float32 tensor map.
dynamic qlipInferAudioInput(List<double> samples) {
  if (Platform.isAndroid) {
    if (samples is Float64List) {
      return samples;
    }
    return Float64List.fromList(samples);
  }
  return qlipInferTypedAudioTensor(samples);
}

/// Typed float32 tensor for iOS Qlip infer (VAD / WW / Whisper).
Map<String, dynamic> qlipInferTypedAudioTensor(List<double> samples) {
  final data = Float32List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    data[i] = samples[i];
  }
  return {
    'data': data,
    'shape': [samples.length],
    'dtype': 'float32',
  };
}

/// Same as [qlipInferAudioInput] but accepts a pre-built [Float32List] (e.g. WW gain).
dynamic qlipInferAudioInputFromFloat32(Float32List samples) {
  if (Platform.isAndroid) {
    final out = Float64List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      out[i] = samples[i];
    }
    return out;
  }
  return {
    'data': samples,
    'shape': [samples.length],
    'dtype': 'float32',
  };
}
