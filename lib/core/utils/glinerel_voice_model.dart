import 'package:flutter/foundation.dart';

/// GLiNEREL (on-device memory tags) ships as a voice model in every build,
/// on iOS and Android: it downloads and loads with the other voice models.
/// Kept as one switch so a platform can be left out again without touching
/// the load sequence.
abstract final class GlinerelVoiceModel {
  GlinerelVoiceModel._();

  /// Tests pin the answer; null means every build.
  @visibleForTesting
  static bool? inBuildOverride;

  /// True when this build carries GLiNEREL in its voice model set.
  static bool get inBuild => inBuildOverride ?? true;
}
