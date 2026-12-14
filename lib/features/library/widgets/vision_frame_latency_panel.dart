import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/vision_frame_latency_parts.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Vision counterpart of the voice turn latency panel: last capture + caption,
/// pipeline counters, and the latest frame's stage breakdown.
class VisionFrameLatencyPanel extends ConsumerWidget {
  const VisionFrameLatencyPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latency = ref.watch(vlmFrameLatencyTrackerProvider);
    final vlm = ref.watch(visionLanguageServiceProvider);
    final gate = ref.watch(imageSceneGateServiceProvider);
    final photosEnabled = ref.watch(
      liveKitControllerProvider.select((s) => s.photosEnabled),
    );
    final pendingEmbeds = ref
        .read(imageSceneGateServiceProvider.notifier)
        .pendingEmbedCount;
    final jpeg = ref
        .read(liveKitControllerProvider.notifier)
        .lastPhotoBytesSnapshot;
    final record = latency.latestTerminal ?? latency.latest;
    final c = latency.counters;
    final tier = UserPrefs().vlmPipelineTier;

    return BaseContainerWithHeader(
      title: 'Vision Frame Latency',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Text(
          '${tier.displayLabel} · VLM ${vlm.status.name} · '
          'CLIP ${gate.clipLoaded ? 'loaded' : 'off'} · '
          'Gemma ${gate.gemmaLoaded ? 'loaded' : 'off'}',
          style: LibraryDevPanelTheme.panelBody(context)
              .copyWith(fontSize: 11, color: Colors.grey[800]),
        ),
        const SizedBox(height: 2),
        if (photosEnabled)
          const VisionPhotoStatusLine()
        else
          Text(
            'Photo capture is off (Device Controls).',
            style: TextStyle(fontSize: 10, color: Colors.grey[700]),
          ),
        const SizedBox(height: 10),
        VisionCounterGrid(
          items: [
            ('captured', c.captured),
            ('raw uploaded', c.rawUploaded),
            ('CLIP skipped', c.clipSkipped),
            ('raw waiting', vlm.deferredBufferDepth),
            ('caption queue', vlm.queueDepth),
            ('embed pending', pendingEmbeds),
            ('sent + embedding', c.sentWithEmbedding),
            ('sent caption only', c.sentCaptionOnly),
            ('dropped / failed', c.dropped + c.failed),
          ],
        ),
        const SizedBox(height: 12),
        VisionLastCaptureCard(
          jpeg: jpeg,
          caption: vlm.lastCaption,
          latestCaptureAt: latency.latest?.captureAt,
        ),
        const SizedBox(height: 12),
        if (record == null)
          Text(
            'No frames yet. Turn photo capture on and wait for a shot.',
            style: LibraryDevPanelTheme.panelBody(context)
                .copyWith(fontStyle: FontStyle.italic, color: Colors.grey[700]),
          )
        else ...[
          VisionLatencyHero(record: record),
          const SizedBox(height: 12),
          VisionStageCard(record: record),
          const SizedBox(height: 12),
          _Actions(record: record),
          if (latency.history.length > 1) ...[
            const SizedBox(height: 16),
            VisionRecentFrames(history: latency.history),
          ],
        ],
      ],
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.record});

  final VlmFrameLatencyRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.copy, size: 14),
            label: const Text(
              'COPY ASCII SUMMARY',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: record.formatAsciiBox()));
              LocalNotification.showSuccess(
                'Frame #${record.frameIndex} latency copied to clipboard',
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Clear history and counters',
          icon: const Icon(Icons.delete_outline, size: 18),
          onPressed: () {
            ref.read(vlmFrameLatencyTrackerProvider.notifier).clear();
          },
        ),
      ],
    );
  }
}
