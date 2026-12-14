import 'package:noa/core/utils/qlip_infer_audio_input.dart';

/// Old Apple SDK smart-turn infer packing: typed float32 tensor.
abstract final class IosSmartTurnAudioInput {
  IosSmartTurnAudioInput._();

  static const packerId = 'ios-typed';

  static Map<String, dynamic> pack(List<double> window) {
    return qlipInferTypedAudioTensor(window);
  }
}
