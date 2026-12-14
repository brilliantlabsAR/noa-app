import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/library/widgets/latency_stage_row.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart'
    show formatVoiceLatencyDuration;
import 'package:noa/widgets/local_notification_overlay.dart';

const Color visionAccent = Color(0xFF00C853);

/// Dark hero card: shutter → record sent, split into the four buckets.
class VisionLatencyHero extends StatelessWidget {
  const VisionLatencyHero({super.key, required this.record});

  final VlmFrameLatencyRecord record;

  @override
  Widget build(BuildContext context) {
    final total = record.shutterToPublishMs;
    final kb = (record.jpegBytes / 1024).round();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E24),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: visionAccent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'FRAME #${record.frameIndex}  •  ${record.device.toUpperCase()}'
            '  •  $kb KB  •  ${record.outcome.label.toUpperCase()}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: visionAccent,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'SHUTTER ➔ RECORD SENT',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            total != null ? formatVoiceLatencyDuration(total) : 'In Flight…',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          if (total != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _BucketChip('load', record.loadUnloadTotalMs),
                _BucketChip('infer', record.inferenceTotalMs),
                _BucketChip('wait', record.waitingTotalMs),
                _BucketChip('transfer', record.transferTotalMs),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _BucketChip extends StatelessWidget {
  const _BucketChip(this.label, this.ms);

  final String label;
  final int ms;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$label ${formatVoiceLatencyDuration(ms)}',
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10,
          color: Colors.white70,
        ),
      ),
    );
  }
}

/// Session counters and live queue depths in one compact grid.
class VisionCounterGrid extends StatelessWidget {
  const VisionCounterGrid({super.key, required this.items});

  final List<(String, int)> items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 420 ? 4 : 3;
        final cellWidth = (constraints.maxWidth - (columns - 1) * 6) / columns;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (label, value) in items)
              SizedBox(
                width: cellWidth,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$value',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Stage rows grouped exactly like the ASCII box.
class VisionStageCard extends StatelessWidget {
  const VisionStageCard({super.key, required this.record});

  final VlmFrameLatencyRecord record;

  @override
  Widget build(BuildContext context) {
    final sections = record.stageSections();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            if (i > 0) const Divider(height: 12),
            Text(
              sections[i].title,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: Colors.black54,
              ),
            ),
            for (final row in sections[i].rows)
              LatencyStageRow(
                label: row.label.trim(),
                valueMs: row.ms,
                valueText: row.text,
                suffix: row.note,
              ),
          ],
        ],
      ),
    );
  }
}

/// Last captured JPEG, with the newest caption under it.
class VisionLastCaptureCard extends StatelessWidget {
  const VisionLastCaptureCard({
    super.key,
    required this.jpeg,
    required this.caption,
    required this.latestCaptureAt,
  });

  static const int maxPreviewBytes = 350 * 1024;

  final Uint8List? jpeg;
  final VlmCaptionRecord? caption;
  final DateTime? latestCaptureAt;

  @override
  Widget build(BuildContext context) {
    final bytes = jpeg;
    final cap = caption;
    final sameFrame =
        cap != null &&
        latestCaptureAt != null &&
        cap.captureTimestamp.millisecondsSinceEpoch ==
            latestCaptureAt!.millisecondsSinceEpoch;
    final captionText = cap == null
        ? 'No caption yet.'
        : cap.success
        ? cap.caption
        : (cap.errorMessage ?? 'Caption failed');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[300]!),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bytes != null && bytes.length <= maxPreviewBytes)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                cacheWidth: 640,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Image decode failed'),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                bytes == null
                    ? 'No capture yet.'
                    : 'Capture too large to preview.',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ),
          InkWell(
            onLongPress: cap == null
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: captionText));
                    LocalNotification.showSuccess('Caption copied');
                  },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cap == null
                        ? 'CAPTION'
                        : sameFrame
                        ? 'CAPTION · THIS FRAME'
                        : 'CAPTION · EARLIER FRAME',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _ExpandableCaptionText(
                    text: captionText,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: cap?.success == false
                          ? Colors.red.shade400
                          : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Photo timer state. The defer reason lives on the LiveKit notifier (not in
/// Riverpod state), so it polls every 2 s — only while photos are on.
class VisionPhotoStatusLine extends ConsumerStatefulWidget {
  const VisionPhotoStatusLine({super.key});

  @override
  ConsumerState<VisionPhotoStatusLine> createState() =>
      _VisionPhotoStatusLineState();
}

class _VisionPhotoStatusLineState extends ConsumerState<VisionPhotoStatusLine> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) {
        return;
      }
      if (ref.read(liveKitControllerProvider).photosEnabled) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(
      liveKitControllerProvider.select(
        (s) => (s.photosEnabled, s.sessionPhase),
      ),
    );
    final label = ref
        .read(liveKitControllerProvider.notifier)
        .photoCaptureDebugLabel;
    return Text(
      'Photo: $label',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'monospace',
        fontSize: 10,
        color: Colors.grey[800],
      ),
    );
  }
}

/// Recent frames — tap to copy that frame's ASCII box.
class VisionRecentFrames extends StatelessWidget {
  const VisionRecentFrames({super.key, required this.history});

  final List<VlmFrameLatencyRecord> history;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RECENT FRAMES',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: Colors.black54,
          ),
        ),
        const SizedBox(height: 6),
        for (final record in history)
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: record.formatAsciiBox()));
              LocalNotification.showSuccess(
                'Frame #${record.frameIndex} latency copied',
              );
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Frame #${record.frameIndex}  (${record.outcome.label})',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    record.shutterToPublishMs != null
                        ? formatVoiceLatencyDuration(record.shutterToPublishMs!)
                        : record.isTerminal
                        ? '—'
                        : 'In flight',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: record.shutterToPublishMs != null
                          ? visionAccent
                          : Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Caption body: first 5 lines, tap to show the whole caption (and back).
class _ExpandableCaptionText extends StatefulWidget {
  const _ExpandableCaptionText({required this.text, required this.style});

  static const int collapsedLines = 5;

  final String text;
  final TextStyle style;

  @override
  State<_ExpandableCaptionText> createState() => _ExpandableCaptionTextState();
}

class _ExpandableCaptionTextState extends State<_ExpandableCaptionText> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _ExpandableCaptionText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: _ExpandableCaptionText.collapsedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: overflows || _expanded
              ? () => setState(() => _expanded = !_expanded)
              : null,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.text,
                  maxLines: _expanded
                      ? null
                      : _ExpandableCaptionText.collapsedLines,
                  overflow: _expanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: widget.style,
                ),
                if (overflows || _expanded)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _expanded ? 'Show less' : 'Show full caption',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.black54,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
