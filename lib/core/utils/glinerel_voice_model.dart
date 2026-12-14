import 'package:flutter/foundation.dart';

/// GLiNEREL (on-device memory tags) ships as a voice model in every build, on
/// iOS and Android: it downloads and loads with the other voice models
/// wherever full on-device speech is supported.
///
/// On Android, with every voice and vision model resident on the NPU, one
/// more model can push the cDSP past its mapping limit, after which no NPU
/// model opens until the app process restarts. Set [inBuildOverride] to
/// false (or return false here) to leave it out.
abstract final class GlinerelVoiceModel {
  GlinerelVoiceModel._();

  /// Tests pin the answer; null means the default (carried).
  @visibleForTesting
  static bool? inBuildOverride;

  /// True when this build carries GLiNEREL in its voice model set.
  static bool get inBuild => inBuildOverride ?? true;
}
