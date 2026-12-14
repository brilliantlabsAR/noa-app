import 'dart:io';

import 'package:noa/core/utils/vlm_capability.dart';

/// Gate for MobileCLIP + Embedding Gemma when VLM HW is available.
abstract final class ImageSceneGateCapability {
  ImageSceneGateCapability._();

  static bool get isSupported =>
      (Platform.isIOS || Platform.isAndroid) &&
      VlmCapability.isPlatformVlmCapable;
}
