import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/utils/qlip_call_trace.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// Cross-platform model lifecycle helpers for TheStage SDK.
///
/// iOS uses component load/unload APIs; Android uses [QlipSdk.prepareModel]
/// (mapped inside unified [QlipSdk.loadModelComponents]).
///
/// ### Android NPU layout (TheStage SDK)
///
/// Every model stays on Hexagon for the whole session — Whisper, the voice,
/// VAD, wake word, speaker ID, VLM, CLIP, EmbeddingGemma (Stage ran that set
/// together for 15 h on AndroidSDK 39643ab, well under the 4 GiB DSP limit).
/// No racing group: swapping Whisper with the voice model every turn cost
/// ~0.8–1.3 s when the user spoke right after a reply.
abstract final class QlipLifecycleAdapter {
  QlipLifecycleAdapter._();

  static final _log = Logger('QlipLifecycleAdapter');

  /// Call once immediately after [QlipSdk.initialize].
  static Future<void> configureAfterInitialize() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      // SDK default is off; we explicitly disable throttle while VAS tuning
      // (throttleOnSevere was blocking VAD/WW infer on warm devices).
      await QlipSdk.setThermalPolicy(ThermalPolicy.off);
      _log.info('Android: thermal throttle off, all models resident');
    } catch (e) {
      _log.warning('Android SDK lifecycle setup failed (non-fatal): $e');
    }
  }

  /// Load one or more model components (e.g. the Whisper encoder).
  static Future<void> loadComponents({
    required String modelName,
    required List<String> componentIds,
  }) async {
    await traceQlipCall(
      'loadModelComponents',
      modelName,
      () => QlipSdk.loadModelComponents(
        modelName: modelName,
        componentIds: componentIds,
      ),
    );
  }

  /// Ensures Whisper is on the NPU (a no-op once resident).
  static Future<void> prepareWhisperForInference() async {
    if (!Platform.isAndroid) {
      return;
    }
    await QlipSdk.prepareModel('whisper');
  }
}
