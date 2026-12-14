import 'dart:typed_data';

/// Old Android SDK smart-turn infer packing.
///
/// `turn_detector.md` / README: `{audio: Float32List}` at 16 kHz, `[-1, 1]`.
/// Not [Float64List] (`qlipInferAudioInput` is for VAD / WW). Never
/// `input_features`.
abstract final class AndroidSmartTurnAudioInput {
  AndroidSmartTurnAudioInput._();

  static const packerId = 'android-f32';

  static Float32List pack(List<double> window) {
    if (window is Float32List) {
      return window;
    }
    return Float32List.fromList(window);
  }
}
