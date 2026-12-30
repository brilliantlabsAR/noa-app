import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// Per-model availability snapshot from [OnDeviceAiCapability] probe.
class AndroidModelAvailabilitySnapshot {
  const AndroidModelAvailabilitySnapshot({
    required this.modelLabel,
    required this.result,
  });

  /// Short label for dev tools (e.g. `vad`, `wake-word`, `whisper`, `phonon`).
  final String modelLabel;

  final ModelAvailabilityResult result;
}

/// Result of evaluating Android model availability probes.
class AndroidProbeTiers {
  const AndroidProbeTiers({
    required this.listeningOk,
    required this.speechProbeOk,
    required this.vlmProbeOk,
    required this.wakeWordDevice,
  });

  final bool listeningOk;
  final bool speechProbeOk;
  final bool vlmProbeOk;
  final String wakeWordDevice;
}

/// Qualcomm / NPU hardware probe for Android on-device AI.
///
/// iOS is always treated as hardware-capable when the platform gate passes.
/// Android uses [QlipSdk.checkModelAvailability] per VAS model (authoritative
/// SDK probe) plus a post-init NPU runtime [QlipSdk.getDiagnostics] check.
abstract final class OnDeviceAiCapability {
  OnDeviceAiCapability._();

  static final _log = Logger('OnDeviceAiCapability');

  /// HF repos for VAS gate models — keep aligned with [ModelConstants] /
  /// [VasPlatformModelSettings]. No revision: AndroidSDK 0.3+ resolves its
  /// own pin, and passing one would override it.
  /// - VAD: CPU
  /// - Wake-word: NPU (8 Gen 2+) + CPU fallback
  /// - Whisper: NPU (8 Gen 2+)
  /// - Voice (Phonon, English): `hexrt` for the 8 Gen 2+ SoCs, plus Tensor
  ///   G5/G6. Pocket TTS (every other language) may ship fewer SoCs, so the
  ///   language picker checks each language's voice on its own
  ///   (`offeredVoiceLanguagesProvider`).
  /// - VLM (LFM2.5-VL): NPU (8 Gen 2+)
  static const _vadProbe = (label: 'vad', enginesPath: 'TheStageAI/silero-vad');
  static const _wakeWordProbe = (
    label: 'wake-word',
    enginesPath: 'TheStageAI/wake-word',
  );
  static const _whisperProbe = (
    label: 'whisper',
    enginesPath: 'TheStageAI/thewhisper-large-v3-turbo',
  );
  static const _ttsProbe = (
    label: 'phonon',
    enginesPath: 'TheStageAI/phonon-31m-en',
  );

  /// Fully-on-device LFM2.5-VL — Gen 2+ SoCs (sm8550 / sm8650 / sm8750 / sm8850).
  static const _vlmProbe = (
    label: 'lfm2-vl',
    enginesPath: 'TheStageAI/LFM2.5-VL-450M',
  );

  static const _probeTargets = [
    _vadProbe,
    _wakeWordProbe,
    _whisperProbe,
    _ttsProbe,
    _vlmProbe,
  ];

  static Future<bool>? _startupProbeFuture;
  static bool? _listeningHardwareOk;
  static bool? _speechHardwareOk;
  static bool? _vlmHardwareOk;
  static String _resolvedWakeWordDevice = 'npu';
  static String? _lastProbeVariant;
  static String? _lastProbeSocModel;
  static String? _lastProbeDeviceModel;
  static bool? _lastNpuRuntimeReady;
  static List<AndroidModelAvailabilitySnapshot>? _lastProbeResults;
  static bool _lastProbeNetworkUnreachable = false;
  static bool _networkProbeToastShown = false;

  /// Message shown when availability probe cannot reach Hugging Face.
  static const String networkRequiredForProbeMessage =
      'No internet connection — on-device AI models require network to download';

  /// Cached listening tier (VAD + wake word) from the last decisive probe.
  static bool? get listeningHardwareSupported => _listeningHardwareOk;

  /// Cached speech tier (Whisper + voice + NPU runtime when checked) from last probe.
  static bool? get speechHardwareSupported => _speechHardwareOk;

  /// Cached VLM (LFM2.5-VL) NPU availability from last probe.
  static bool? get vlmHardwareSupported => _vlmHardwareOk;

  /// Last detected SoC variant from availability probe (Android only).
  static String? get lastProbeVariant => _lastProbeVariant;

  /// Last `getDiagnostics()['soc_model']` (post-init refresh only).
  static String? get lastProbeSocModel => _lastProbeSocModel;

  /// Last `getDiagnostics()['device_model']` (post-init refresh only).
  static String? get lastProbeDeviceModel => _lastProbeDeviceModel;

  /// Whether the NPU runtime libs were present on the last post-init refresh.
  static bool? get lastNpuRuntimeReady => _lastNpuRuntimeReady;

  /// Cached per-model availability from the last probe.
  static List<AndroidModelAvailabilitySnapshot>? get lastProbeResults =>
      _lastProbeResults;

  /// True when the last probe hit `network_unreachable` (inconclusive, not unsupported).
  static bool get lastProbeNetworkUnreachable => _lastProbeNetworkUnreachable;

  /// `npu` when wake-word NPU bundle exists; otherwise `cpu` (Android hybrid).
  static String get resolvedWakeWordDevice => _resolvedWakeWordDevice;

  /// Updates cached probe flags (testing / manual override only).
  static void setAndroidHardwareSupported(bool? supported) {
    _speechHardwareOk = supported;
    _listeningHardwareOk = supported;
    _vlmHardwareOk = supported;
  }

  /// Human-readable SoC label for dev tools when speech tier is supported.
  static String? get supportedSocLabel {
    final variant = _lastProbeVariant;
    if (variant == null) {
      return null;
    }
    return switch (variant) {
      'qualcomm_sm8550' => 'Snapdragon 8 Gen 2',
      'qualcomm_sm8650' => 'Snapdragon 8 Gen 3',
      'qualcomm_sm8750' => 'Snapdragon 8 Elite',
      'qualcomm_sm8850' => 'Snapdragon 8 Elite Gen 5',
      final v when v.startsWith('qualcomm_sm') => 'Snapdragon ($v)',
      _ => null,
    };
  }

  /// Listening tier: VAD + wake word on-device (CPU or NPU wake word).
  ///
  /// Offline probe is inconclusive — returns `true` so hybrid VAS is not blocked;
  /// speech tier stays off until a decisive probe (cloud STT/TTS).
  static bool isListeningHardwareSupportedSync() {
    if (Platform.isIOS) {
      return true;
    }
    if (!Platform.isAndroid) {
      return false;
    }
    if (_lastProbeNetworkUnreachable) {
      return true;
    }
    // Unprobed: optimistic true (diagnostic only — the listening tier always
    // runs; see VasCapability.isOnDeviceListeningSupported).
    // before the startup probe finishes (VAS still loads hybrid models).
    if (_listeningHardwareOk == null) {
      return true;
    }
    return _listeningHardwareOk == true;
  }

  /// Speech tier: Whisper + voice on NPU (+ NPU runtime after SDK init).
  static bool isSpeechHardwareSupportedSync() {
    if (Platform.isIOS) {
      return true;
    }
    if (!Platform.isAndroid) {
      return false;
    }
    if (_lastProbeNetworkUnreachable) {
      return false;
    }
    return _speechHardwareOk == true;
  }

  /// VLM tier: LFM2.5-VL NPU bundle (Snapdragon 8 Gen 2+).
  ///
  /// Falls back to speech-tier NPU when the VLM probe has not completed yet.
  static bool isVlmHardwareSupportedSync() {
    if (Platform.isIOS) {
      return true;
    }
    if (!Platform.isAndroid) {
      return false;
    }
    if (_lastProbeNetworkUnreachable) {
      return false;
    }
    if (_vlmHardwareOk != null) {
      return _vlmHardwareOk!;
    }
    return _speechHardwareOk == true;
  }

  /// Probes per-model availability via SDK (no model load, no token).
  static Future<bool> probeAndroidHardware() async {
    if (!Platform.isAndroid) {
      return true;
    }
    return _runProbe(label: 'startup', checkNpuRuntime: false);
  }

  /// Cached startup probe (runs at most once). Splash no longer awaits this;
  /// sync getters use cached results as they become available.
  static Future<bool> startupProbe() {
    if (!Platform.isAndroid) {
      return Future<bool>.value(true);
    }
    return _startupProbeFuture ??= probeAndroidHardware();
  }

  /// Re-runs availability probes and verifies the NPU runtime after [QlipSdk.initialize].
  static Future<bool> refreshAndroidHardwareProbe() async {
    if (!Platform.isAndroid) {
      return true;
    }
    return _runProbe(label: 'post-sdk-init', checkNpuRuntime: true);
  }

  static Future<bool> _runProbe({
    required String label,
    required bool checkNpuRuntime,
  }) async {
    try {
      final snapshots = await _collectSnapshots(label);
      _lastProbeResults = List.unmodifiable(snapshots);
      _lastProbeVariant = snapshots
          .map((s) => s.result.variant)
          .where((v) => v.isNotEmpty)
          .firstOrNull;

      final tiers = _evaluateTiers(snapshots);
      if (tiers == null) {
        _lastProbeNetworkUnreachable = true;
        _listeningHardwareOk = null;
        _speechHardwareOk = null;
        _vlmHardwareOk = null;
        _notifyNetworkRequiredForProbe();
        _log.info(
          'Android VAS hardware probe ($label): inconclusive (offline) '
          'variant=$_lastProbeVariant '
          'models=${_formatProbeSummary(snapshots)}',
        );
        return true;
      }

      _lastProbeNetworkUnreachable = false;
      _networkProbeToastShown = false;
      _resolvedWakeWordDevice = tiers.wakeWordDevice;
      _listeningHardwareOk = tiers.listeningOk;

      var speechOk = tiers.speechProbeOk;
      if (checkNpuRuntime && speechOk) {
        speechOk = await _verifyNpuRuntimeForSpeech(label);
      } else if (!checkNpuRuntime) {
        _lastNpuRuntimeReady = null;
      }

      _speechHardwareOk = speechOk;
      _vlmHardwareOk = tiers.vlmProbeOk && (!checkNpuRuntime || speechOk);

      _log.info(
        'Android VAS hardware probe ($label): '
        'listening=${tiers.listeningOk} speech=$speechOk '
        'vlm=$_vlmHardwareOk '
        'wwDevice=${tiers.wakeWordDevice} '
        'variant=$_lastProbeVariant '
        'soc=$_lastProbeSocModel device=$_lastProbeDeviceModel '
        'npuRuntime=$_lastNpuRuntimeReady '
        'models=${_formatProbeSummary(snapshots)}',
      );
      return tiers.listeningOk;
    } catch (e, st) {
      _log.warning('Android VAS hardware probe failed ($label): $e\n$st');
      _listeningHardwareOk = false;
      _speechHardwareOk = false;
      _vlmHardwareOk = false;
      return false;
    }
  }

  static Future<List<AndroidModelAvailabilitySnapshot>> _collectSnapshots(
    String label,
  ) async {
    final snapshots = <AndroidModelAvailabilitySnapshot>[];
    for (final target in _probeTargets) {
      final result = await QlipSdk.checkModelAvailability(
        enginesPath: target.enginesPath,
        revision: '',
      );
      snapshots.add(
        AndroidModelAvailabilitySnapshot(
          modelLabel: target.label,
          result: result,
        ),
      );
      _log.fine(
        'Android VAS availability ($label) ${target.label}: '
        '${result.availability.name} reason=${result.reason} '
        'variant=${result.variant}',
      );
    }
    return snapshots;
  }

  static Future<bool> _verifyNpuRuntimeForSpeech(String label) async {
    final diagnostics = await QlipSdk.getDiagnostics();
    _lastProbeSocModel = diagnostics['soc_model'] as String?;
    _lastProbeDeviceModel = diagnostics['device_model'] as String?;
    final runtimeOk = _isNpuRuntimeReady(diagnostics);
    _lastNpuRuntimeReady = runtimeOk;
    if (!runtimeOk) {
      _log.warning(
        'Android VAS ($label): NPU speech bundles available but the NPU '
        'runtime (libhexrt) is missing from the native lib dir — run '
        './scripts/setup_qlip_android.sh, then rebuild. Ensure '
        'android:extractNativeLibs="true" in AndroidManifest.',
      );
    }
    return runtimeOk;
  }

  /// Returns tier evaluation, or `null` when offline (`network_unreachable`).
  static AndroidProbeTiers? _evaluateTiers(
    List<AndroidModelAvailabilitySnapshot> snapshots,
  ) {
    for (final snap in snapshots) {
      if (snap.result.reason == 'network_unreachable') {
        _log.info(
          'Android VAS: ${snap.modelLabel} probe offline '
          '(network_unreachable) — inconclusive until online.',
        );
        return null;
      }
    }

    final vad = _findResult(snapshots, 'vad');
    final wakeWord = _findResult(snapshots, 'wake-word');
    final whisper = _findResult(snapshots, 'whisper');
    final tts = _findResult(snapshots, 'phonon');
    final vlm = _findResult(snapshots, 'lfm2-vl');

    final listeningOk = _isRunnable(vad) && _isRunnable(wakeWord);
    final wakeWordDevice = _requiresNpu(wakeWord) ? 'npu' : 'cpu';
    // Whisper's NPU bundle gates the SoC; the voice only has to be runnable
    // here (its one hexrt bundle serves the same 8 Gen 2+ set).
    final speechProbeOk = _requiresNpu(whisper) && _isRunnable(tts);
    final vlmProbeOk = _requiresNpu(vlm);

    if (!listeningOk) {
      _log.info(
        'Android VAS: listening tier unavailable '
        '(vad=${vad?.availability.name}, ww=${wakeWord?.availability.name}).',
      );
    }
    if (listeningOk && !speechProbeOk) {
      _log.info(
        'Android VAS: hybrid tier — local VAD+WW, cloud STT/TTS '
        '(whisper=${whisper?.availability.name}, phonon=${tts?.availability.name}).',
      );
    }
    if (speechProbeOk && !vlmProbeOk) {
      _log.info(
        'Android VAS: VLM NPU unavailable '
        '(lfm2-vl=${vlm?.availability.name}).',
      );
    }

    return AndroidProbeTiers(
      listeningOk: listeningOk,
      speechProbeOk: speechProbeOk,
      vlmProbeOk: vlmProbeOk,
      wakeWordDevice: wakeWordDevice,
    );
  }

  static ModelAvailabilityResult? _findResult(
    List<AndroidModelAvailabilitySnapshot> snapshots,
    String label,
  ) {
    return snapshots
        .where((s) => s.modelLabel == label)
        .map((s) => s.result)
        .firstOrNull;
  }

  /// True when [r] says this phone can run the model.
  static bool isRunnable(ModelAvailabilityResult? r) => _isRunnable(r);

  static bool _isRunnable(ModelAvailabilityResult? r) {
    if (r == null) {
      return false;
    }
    return r.availability == ModelAvailability.npu ||
        r.availability == ModelAvailability.cpu ||
        r.availability == ModelAvailability.local ||
        r.availability == ModelAvailability.deviceUnknown;
  }

  static bool _requiresNpu(ModelAvailabilityResult? r) {
    if (r == null) {
      return false;
    }
    return r.availability == ModelAvailability.npu ||
        r.availability == ModelAvailability.local;
  }

  /// SDK 0.6+ runs NPU models on TheStage's own Hexagon runtime, shipped in
  /// `TheStageCore.aar`. `getDiagnostics()['native_libs']` says whether its
  /// libraries made it into the installed native library directory.
  static bool _isNpuRuntimeReady(Map<String, dynamic> diagnostics) {
    final nativeLibs = diagnostics['native_libs'];
    if (nativeLibs is! Map) {
      return false;
    }
    return nativeLibs['libhexrt.so'] == true &&
        nativeLibs['libqlip_hexrt.so'] == true;
  }

  static String _formatProbeSummary(
    List<AndroidModelAvailabilitySnapshot> snapshots,
  ) {
    return snapshots
        .map(
          (s) =>
              '${s.modelLabel}=${s.result.availability.name}'
              '(${s.result.reason})',
        )
        .join(', ');
  }

  static void _notifyNetworkRequiredForProbe() {
    if (_networkProbeToastShown) {
      return;
    }
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      if (_networkProbeToastShown) {
        return;
      }
      _networkProbeToastShown = true;
      showAppToast(
        networkRequiredForProbeMessage,
        kind: AppToastKind.error,
        duration: const Duration(seconds: 6),
      );
    });
  }

  /// Shows the offline probe toast after [OverlaySupport] is mounted.
  static void showNetworkProbeToastIfNeeded() {
    if (!_lastProbeNetworkUnreachable) {
      return;
    }
    _networkProbeToastShown = false;
    _notifyNetworkRequiredForProbe();
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (iterator.moveNext()) {
      return iterator.current;
    }
    return null;
  }
}
