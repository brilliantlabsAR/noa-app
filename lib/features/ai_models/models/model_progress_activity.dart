import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// Maps SDK download ticks / load-status phases to [ModelActivity]
/// without inventing stages.
///
/// Android engines are prebuilt QNN/CPU zips (no CoreML compile). Do **not**
/// freeze on [ModelActivity.loading] when ticks resume — a 2s no-tick UI flip
/// must not hide Hugging Face % for Whisper / TTS / VLM.
abstract final class ModelProgressActivity {
  ModelProgressActivity._();

  static const double nativeStartProgress = 0.99;

  static ModelActivity fromSdkProgress({
    required ModelActivity prior,
    required double progress,
    required bool isIos,
  }) {
    if (prior == ModelActivity.warmingUp || prior == ModelActivity.unloading) {
      return prior;
    }
    // iOS: progress-only ticks never invent Compiling. Real phases come
    // from [fromSdkLoadStatus]. Keep native stages if a 1.0 download tick
    // arrives after unpacking/preparing/compiling/loading already started.
    if (isIos) {
      switch (prior) {
        case ModelActivity.unpacking:
        case ModelActivity.preparing:
        case ModelActivity.compiling:
        case ModelActivity.loading:
          return prior;
        case ModelActivity.waitingForWifi:
        case ModelActivity.waitingForConfirmation:
        case ModelActivity.waitingForNetwork:
        case ModelActivity.retrying:
        case ModelActivity.downloading:
        case ModelActivity.none:
        case ModelActivity.warmingUp:
        case ModelActivity.unloading:
          return ModelActivity.downloading;
      }
    }
    // Play parked fetch resumed — a progress tick means bytes are moving.
    if (prior == ModelActivity.waitingForWifi ||
        prior == ModelActivity.waitingForConfirmation ||
        prior == ModelActivity.waitingForNetwork ||
        prior == ModelActivity.retrying) {
      if (progress >= nativeStartProgress) {
        return ModelActivity.loading;
      }
      return ModelActivity.downloading;
    }
    if (progress >= nativeStartProgress) {
      return ModelActivity.loading;
    }
    return ModelActivity.downloading;
  }

  /// Maps SDK [ModelLoadPhase] events. Returns null for [ModelLoadPhase.ready]
  /// (Noa owns ready after warm-up) and [ModelLoadPhase.unknown] (fall back to
  /// [fromSdkProgress]).
  ///
  /// [isAndroid]: Play waiting phases exist only in the Android SDK. Apple
  /// `on_status` never emits them — treat as unknown. Apple Background
  /// Assets [ModelLoadPhase.waitingForNetwork] / [ModelLoadPhase.retrying]
  /// are mapped on every platform (Android will not emit them).
  static ModelActivity? fromSdkLoadStatus({
    required ModelActivity prior,
    required ModelLoadPhase phase,
    bool isAndroid = false,
  }) {
    if (prior == ModelActivity.warmingUp || prior == ModelActivity.unloading) {
      return prior;
    }
    switch (phase) {
      case ModelLoadPhase.downloading:
        return ModelActivity.downloading;
      case ModelLoadPhase.unpacking:
        return ModelActivity.unpacking;
      case ModelLoadPhase.preparing:
        return ModelActivity.preparing;
      case ModelLoadPhase.compiling:
        return ModelActivity.compiling;
      case ModelLoadPhase.loading:
        return ModelActivity.loading;
      case ModelLoadPhase.waitingForWifi:
        if (!isAndroid) {
          return null;
        }
        return ModelActivity.waitingForWifi;
      case ModelLoadPhase.waitingForConfirmation:
        if (!isAndroid) {
          return null;
        }
        return ModelActivity.waitingForConfirmation;
      case ModelLoadPhase.waitingForNetwork:
        return ModelActivity.waitingForNetwork;
      case ModelLoadPhase.retrying:
        return ModelActivity.retrying;
      case ModelLoadPhase.ready:
      case ModelLoadPhase.unknown:
        return null;
    }
  }
}
