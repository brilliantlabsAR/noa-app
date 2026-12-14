import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';
import 'package:noa/features/bluetooth/widgets/model_live_download_bytes.dart';
import 'package:noa/features/bluetooth/widgets/vas_ai_loading_ui.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/widgets/ai_model_reload_button.dart';

/// Shared Phone + Halo connect checklist — download / load chrome.
///
/// Owns split status (anti-flicker), step count, per-row retry, and top
/// error banner. NOA / Voice / Start stay session-level elsewhere.
class ConnectModelChecklistPanel extends ConsumerStatefulWidget {
  const ConnectModelChecklistPanel({
    super.key,
    this.downloadPhase,
    this.titleOverride,
    this.subtitleOverride,
    this.subtitleChild,
    this.hideLiveStatus = false,
    this.showActivity = true,
    this.progressOverride,
    this.scrollable = false,
  });

  /// When null, derived from [SessionConnectModelGate.connectUiIsDownloadPhase].
  final bool? downloadPhase;

  final String? titleOverride;
  final String? subtitleOverride;
  final Widget? subtitleChild;
  final bool hideLiveStatus;
  final bool showActivity;
  final double? progressOverride;
  final bool scrollable;

  @override
  ConsumerState<ConnectModelChecklistPanel> createState() =>
      _ConnectModelChecklistPanelState();
}

class _ConnectModelChecklistPanelState
    extends ConsumerState<ConnectModelChecklistPanel> {
  bool _reloadAllBusy = false;
  ModelId? _retryingId;

  Future<void> _retryOne(ModelId id) async {
    if (_retryingId != null || _reloadAllBusy) {
      return;
    }
    setState(() {
      _retryingId = id;
    });
    try {
      await ref.read(modelPrefetchCoordinatorProvider).retryModelFromUser(id);
    } catch (_) {
      // Errors stay in registry state.
    } finally {
      if (mounted) {
        setState(() {
          _retryingId = null;
        });
      }
    }
  }

  Future<void> _reloadAll() async {
    if (_reloadAllBusy || _retryingId != null) {
      return;
    }
    setState(() {
      _reloadAllBusy = true;
    });
    try {
      await ref
          .read(modelPrefetchCoordinatorProvider)
          .retryFailedModelsFromUser();
    } catch (_) {
      // Errors stay in registry state.
    } finally {
      if (mounted) {
        setState(() {
          _reloadAllBusy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionMode = ref.watch(
      liveKitControllerProvider.select((s) => s.voiceSessionMode),
    );
    final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
      glasslessPhone: ref.watch(glasslessModeNotifierProvider),
      mode: sessionMode,
    );
    final order = SessionConnectModelGate.connectUiModelOrder(
      sessionMode,
      includeVision: includeVision,
    );
    ref.watch(modelPrefetchCheckpointRevisionProvider);
    ref.watch(
      modelRegistryProvider.select(
        (reg) => VasAiLoadingUi.registryFingerprint(reg, order),
      ),
    );
    final registry = ref.read(modelRegistryProvider);
    final visionPrepActive = ref.watch(
      imageSceneGateServiceProvider.select((s) => s.preparingForConnect),
    );
    final downloadPhase =
        widget.downloadPhase ??
        SessionConnectModelGate.connectUiIsDownloadPhase(
          registry,
          sessionMode,
          includeVision: includeVision,
        );
    final progress =
        widget.progressOverride ??
        SessionConnectModelGate.connectUiProgress(
          registry,
          sessionMode,
          includeVision: includeVision,
          visionPrepActive: visionPrepActive,
        );
    final statusParts = VasAiLoadingUi.statusPartsFor(
      registry: registry,
      mode: sessionMode,
      includeVision: includeVision,
      hideStatus: widget.hideLiveStatus,
      visionPrepActive: visionPrepActive,
    );
    final errorCount = VasAiLoadingUi.errorCount(registry, order);
    final hasError = errorCount > 0;
    final focusId = widget.hideLiveStatus
        ? null
        : SessionConnectModelGate.connectUiFocusModelId(
            registry,
            sessionMode,
            includeVision: includeVision,
          );

    final title =
        widget.titleOverride ??
        (downloadPhase
            ? VasAiLoadingUi.downloadTitle
            : VasAiLoadingUi.loadTitle);
    final subtitle =
        widget.subtitleOverride ??
        VasAiLoadingUi.subtitleFor(
          downloadPhase: downloadPhase,
          registry: registry,
          phaseLabel: statusParts.phase,
        );

    final panel = HaloSetupProgressPanel(
      title: title,
      subtitle: subtitle,
      subtitleChild: widget.subtitleChild,
      statusPhase: statusParts.phase,
      statusProgressLabel: statusParts.progressLabel,
      statusProgressChild: focusId == null
          ? null
          : ModelLiveDownloadBytes(modelId: focusId),
      statusIsError: hasError,
      stepCountLabel: VasAiLoadingUi.stepCountLabel(registry, order),
      showProgressBar: widget.showActivity,
      steps: VasAiLoadingUi.stepsFor(
        registry,
        order,
        onRetryModel: (_reloadAllBusy || _retryingId != null)
            ? null
            : _retryOne,
      ),
      progress: widget.showActivity ? progress : null,
      showActivity: widget.showActivity,
      activityStyle: downloadPhase
          ? HaloSetupActivityStyle.download
          : HaloSetupActivityStyle.working,
      banner: hasError
          ? _ConnectModelErrorBanner(
              message: VasAiLoadingUi.errorBannerMessage(registry, order),
              showReloadAll: errorCount >= 2,
              reloadAllBusy: _reloadAllBusy,
              onReloadAll: _reloadAll,
            )
          : null,
    );

    if (!widget.scrollable) {
      return panel;
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: panel,
    );
  }
}

class _ConnectModelErrorBanner extends StatelessWidget {
  const _ConnectModelErrorBanner({
    required this.message,
    required this.showReloadAll,
    required this.reloadAllBusy,
    required this.onReloadAll,
  });

  final String message;
  final bool showReloadAll;
  final bool reloadAllBusy;
  final VoidCallback onReloadAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppColors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: AppTypography.bodySmall(context).copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: AppColors.textPrimary(context),
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
          if (showReloadAll) ...[
            const SizedBox(height: 10),
            AiModelReloadButton(
              busy: reloadAllBusy,
              onPressed: reloadAllBusy ? null : onReloadAll,
            ),
          ],
        ],
      ),
    );
  }
}
