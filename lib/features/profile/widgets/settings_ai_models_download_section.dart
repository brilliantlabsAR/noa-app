import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/on_device_model_issues_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/utils/format_download_bytes.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';
import 'package:noa/features/bluetooth/widgets/vas_ai_loading_ui.dart';
import 'package:noa/features/onboarding/providers/settings_privacy_tour_step_provider.dart';
import 'package:noa/widgets/download_bytes_pair.dart';

/// Settings progress for on-device model download (synced with header pill).
class SettingsAiModelsDownloadSection extends ConsumerWidget {
  const SettingsAiModelsDownloadSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!VasCapability.isPlatformSupported()) {
      return const SizedBox.shrink();
    }

    final isComplete = ref.watch(
      modelPrefetchUiProvider.select((s) => s.isComplete),
    );
    final hasIssues = ref.watch(hasOnDeviceModelIssuesProvider);
    // The tour Privacy coach shows the finished checklist too.
    final tourStep = ref.watch(settingsPrivacyTourStepProvider);
    if (isComplete && !hasIssues && !tourStep) {
      return const SizedBox.shrink();
    }

    final order = VasAiLoadingUi.modelOrder(includeVlm: true);
    ref.watch(modelPrefetchCheckpointRevisionProvider);
    ref.watch(
      modelRegistryProvider.select(
        (registry) => VasAiLoadingUi.registryFingerprint(registry, order),
      ),
    );
    final registry = ref.read(modelRegistryProvider);
    final checkpoint = ModelPrefetchCheckpoint();
    final tier = VisionPipelineConfig.currentTier();
    final downloadPhase = VasAiLoadingUi.isDownloadPhase(checkpoint);
    final steps = VasAiLoadingUi.stepsFor(registry, order);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Text(
          'AI MODEL DOWNLOAD',
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          tier == VlmPipelineTier.rawOnly
              ? 'Voice models only — raw camera upload to server.'
              : 'Vision tier: ${tier.displayLabel}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
          ),
        ),
        const SizedBox(height: 10),
        const _PrefetchDownloadSummaryLine(),
        const SizedBox(height: 12),
        HaloSetupProgressPanel(
          title: downloadPhase
              ? VasAiLoadingUi.downloadTitle
              : VasAiLoadingUi.loadTitle,
          subtitle: VasAiLoadingUi.subtitleFor(
            downloadPhase: downloadPhase,
            registry: registry,
            phaseLabel: null,
          ),
          steps: steps,
        ),
      ],
    );
  }
}

class _PrefetchDownloadSummaryLine extends ConsumerWidget {
  const _PrefetchDownloadSummaryLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      modelPrefetchUiProvider.select(
        (s) => (
          percent: s.aggregatePercent,
          got: s.progressDetail.downloadedBytes,
          total: s.progressDetail.totalBytes,
        ),
      ),
    );
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: snap.percent / 100,
          minHeight: 6,
          borderRadius: BorderRadius.circular(4),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('${snap.percent}%', style: style),
            Text(' · ', style: style),
            DownloadBytesPair(
              downloadedLabel: formatDownloadBytes(snap.got),
              totalLabel: formatDownloadBytes(snap.total),
              style: style ?? const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }
}
