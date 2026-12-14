import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/theme/bluetooth_theme.dart';
import 'package:noa/features/bluetooth/utils/connect_modal_display_policy.dart';
import 'package:noa/features/bluetooth/widgets/connect_model_checklist_panel.dart';
import 'package:noa/features/bluetooth/widgets/vas_ai_loading_ui.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Connect-time VAS model UI — unified Halo setup panel for download and load.
class AIModelLoadingContent extends ConsumerStatefulWidget {
  final BluetoothControllerState bluetoothState;
  final VoidCallback onLoadingComplete;

  const AIModelLoadingContent({
    super.key,
    required this.bluetoothState,
    required this.onLoadingComplete,
  });

  @override
  ConsumerState<AIModelLoadingContent> createState() =>
      _AIModelLoadingContentState();
}

class _AIModelLoadingContentState extends ConsumerState<AIModelLoadingContent> {
  bool _loadingCompleteDispatched = false;
  bool _didInitialProgressCheck = false;

  bool get _includeVision =>
      SessionConnectModelGate.shouldIncludeVisionOnConnect(
        glasslessPhone: ref.read(glasslessModeNotifierProvider),
        mode: ref.read(liveKitControllerProvider).voiceSessionMode,
      );

  void _tryDispatchLoadingComplete(
    BluetoothStatusState status,
    ModelRegistryState registry,
    VoiceSessionMode sessionMode,
    double effectiveProgress,
    bool sessionSettled,
  ) {
    if (_loadingCompleteDispatched || !mounted) {
      return;
    }
    if (status.displayState != ModalDisplayState.aiModelLoading &&
        status.displayState != ModalDisplayState.connected) {
      return;
    }
    final voiceReady = SessionConnectModelGate.isVoicePipelineReady(
      registry,
      sessionMode,
      includeVision: _includeVision,
    );
    // Never complete on progress alone — Whisper Prefetch can stall near 100%.
    if (!voiceReady) {
      return;
    }
    if (!sessionSettled) {
      return;
    }
    _loadingCompleteDispatched = true;
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) {
        return;
      }
      widget.onLoadingComplete();
    });
  }

  double _effectiveProgress(
    ModelRegistryState registry,
    VoiceSessionMode sessionMode,
  ) {
    // Registry is source of truth — do not keep a stale Halo/voice-only
    // bluetooth % after vision models join the combined bar.
    return SessionConnectModelGate.connectUiProgress(
      registry,
      sessionMode,
      includeVision: _includeVision,
      visionPrepActive: _visionPrepActive,
    ).clamp(0.0, 1.0);
  }

  /// CLIP/Gemma start + park on connect — invisible to the model registry.
  bool get _visionPrepActive =>
      ref.read(imageSceneGateServiceProvider).preparingForConnect;

  void _pushConnectStatus(ModelRegistryState registry) {
    final sessionMode = ref.read(liveKitControllerProvider).voiceSessionMode;
    final registryProgress = SessionConnectModelGate.connectUiProgress(
      registry,
      sessionMode,
      includeVision: _includeVision,
      visionPrepActive: _visionPrepActive,
    );
    final label = SessionConnectModelGate.connectUiPhaseLabel(
      registry,
      sessionMode,
      includeVision: _includeVision,
      visionPrepActive: _visionPrepActive,
    );
    final bt = ref.read(bluetoothStatusProvider);
    if (bt.displayState != ModalDisplayState.aiModelLoading &&
        bt.displayState != ModalDisplayState.connected) {
      return;
    }
    // Always refresh phase text (Whisper unload → AI Voice). Combined
    // voice+vision % may drop after voice-only 100% so the bar can catch up.
    final progressChanged = (registryProgress - bt.progress).abs() > 0.001;
    final labelChanged = label != bt.currentPhase;
    if (progressChanged || labelChanged) {
      ref
          .read(bluetoothStatusProvider.notifier)
          .setProgress(progressChanged ? registryProgress : bt.progress, label);
    }
  }

  void _wireProgressListeners() {
    ref.listen<ModelRegistryState>(modelRegistryProvider, (_, next) {
      _pushConnectStatus(next);
    });
    ref.listen<bool>(
      imageSceneGateServiceProvider.select((s) => s.preparingForConnect),
      (_, _) {
        _pushConnectStatus(ref.read(modelRegistryProvider));
      },
    );

    ref.listen<BluetoothStatusState>(bluetoothStatusProvider, (_, next) {
      final sessionMode = ref.read(liveKitControllerProvider).voiceSessionMode;
      final registry = ref.read(modelRegistryProvider);
      final sessionSettled = ref.read(connectSessionSettledProvider);
      final effectiveProgress = _effectiveProgress(registry, sessionMode);
      _tryDispatchLoadingComplete(
        next,
        registry,
        sessionMode,
        effectiveProgress,
        sessionSettled,
      );
    });

    ref.listen<bool>(connectSessionSettledProvider, (_, next) {
      if (!next) {
        return;
      }
      final bt = ref.read(bluetoothStatusProvider);
      final sessionMode = ref.read(liveKitControllerProvider).voiceSessionMode;
      final registry = ref.read(modelRegistryProvider);
      _tryDispatchLoadingComplete(
        bt,
        registry,
        sessionMode,
        _effectiveProgress(registry, sessionMode),
        next,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    _wireProgressListeners();

    if (!_didInitialProgressCheck) {
      _didInitialProgressCheck = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        final bt = ref.read(bluetoothStatusProvider);
        final registry = ref.read(modelRegistryProvider);
        final sessionMode = ref
            .read(liveKitControllerProvider)
            .voiceSessionMode;
        final sessionSettled = ref.read(connectSessionSettledProvider);
        _tryDispatchLoadingComplete(
          bt,
          registry,
          sessionMode,
          _effectiveProgress(registry, sessionMode),
          sessionSettled,
        );
      });
    }

    final registry = ref.watch(modelRegistryProvider);
    final sessionMode = ref.watch(
      liveKitControllerProvider.select((s) => s.voiceSessionMode),
    );
    final sessionSettled = ref.watch(connectSessionSettledProvider);
    final visionPrepActive = ref.watch(
      imageSceneGateServiceProvider.select((s) => s.preparingForConnect),
    );
    final needsSpeakerEnrollment = !ref.watch(speakerEnrollmentSettledProvider);
    final downloadPhase = SessionConnectModelGate.connectUiIsDownloadPhase(
      registry,
      sessionMode,
      includeVision: _includeVision,
    );
    final overallProgress = _effectiveProgress(registry, sessionMode);
    final modelsReady = SessionConnectModelGate.isVoicePipelineReady(
      registry,
      sessionMode,
      includeVision: _includeVision,
    );
    final isComplete = modelsReady && sessionSettled;

    final title = isComplete
        ? 'Voice AI Ready'
        : (modelsReady
              ? 'Connecting NOA…'
              : (downloadPhase
                    ? VasAiLoadingUi.downloadTitle
                    : VasAiLoadingUi.loadTitle));
    final subtitle = isComplete
        ? _completeSubtitle(needsSpeakerEnrollment: needsSpeakerEnrollment)
        : (modelsReady
              ? (visionPrepActive
                    ? 'Preparing vision — the first time can take a few minutes'
                    : 'Waiting for Halo and LiveKit session…')
              : VasAiLoadingUi.keepOpenHint);

    return ConnectModelChecklistPanel(
      downloadPhase: downloadPhase,
      titleOverride: title,
      subtitleOverride: subtitle,
      subtitleChild: _keepOpenSubtitleChild(
        context: context,
        isComplete: isComplete,
        modelsReady: modelsReady,
      ),
      hideLiveStatus: isComplete || modelsReady,
      showActivity: !isComplete,
      progressOverride: isComplete ? null : overallProgress,
      scrollable: true,
    );
  }

  String _completeSubtitle({required bool needsSpeakerEnrollment}) {
    if (needsSpeakerEnrollment) {
      return 'Next: set up your voice profile';
    }
    return 'Say "Hey Noa" to get started';
  }

  Widget? _keepOpenSubtitleChild({
    required BuildContext context,
    required bool isComplete,
    required bool modelsReady,
  }) {
    if (isComplete || modelsReady) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        VasAiLoadingUi.keepOpenHint,
        textAlign: TextAlign.center,
        style: BluetoothTheme.deviceMeta(context).copyWith(height: 1.4),
        softWrap: true,
      ),
    );
  }
}
