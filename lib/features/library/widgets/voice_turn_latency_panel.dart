import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/latency_stage_row.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Developer Tools dashboard panel displaying real-time end-to-end voice turn
/// latency breakdown, milestone timings, and turnaround latency for Phone & Halo mode.
class VoiceTurnLatencyPanel extends ConsumerWidget {
  const VoiceTurnLatencyPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latencyState = ref.watch(voiceTurnLatencyTrackerProvider);
    final activeRecord =
        latencyState.currentTurn ?? latencyState.lastCompletedTurn;

    return BaseContainerWithHeader(
      title: 'Voice Turn Latency',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        if (activeRecord == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No voice turns recorded yet. Speak to Noa in Phone or Halo mode '
              'to measure end-to-end latency.',
              style: LibraryDevPanelTheme.panelBody(
                context,
              ).copyWith(fontStyle: FontStyle.italic, color: Colors.grey[700]),
            ),
          )
        else ...[
          _buildHeroTurnaround(context, activeRecord),
          const SizedBox(height: 12),
          _buildBreakdownCard(context, activeRecord),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.copy, size: 14),
                  label: const Text(
                    'COPY ASCII SUMMARY',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: activeRecord.formatAsciiBox()),
                    );
                    LocalNotification.showSuccess(
                      'Turn #${activeRecord.turnIndex} latency copied to clipboard',
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              if (latencyState.history.isNotEmpty)
                IconButton(
                  tooltip: 'Clear history',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () {
                    ref
                        .read(voiceTurnLatencyTrackerProvider.notifier)
                        .clearHistory();
                  },
                ),
            ],
          ),
          if (latencyState.history.length > 1) ...[
            const SizedBox(height: 16),
            _buildHistorySection(context, latencyState.history),
          ],
        ],
      ],
    );
  }

  Widget _buildHeroTurnaround(
    BuildContext context,
    VoiceTurnLatencyRecord record,
  ) {
    // Prefer last-word → heard. turnaroundLatencyMs starts at COMMIT, so it
    // omits the EOT ladder and under-reports what the user actually felt.
    final trueLatency = record.trueTurnaroundMs;
    final turnaround = record.isTextTurn
        ? record.typedToFirstTokenMs
        : (trueLatency ?? record.turnaroundLatencyMs);
    final turnaroundStr = turnaround != null
        ? formatVoiceLatencyDuration(turnaround)
        : 'In Flight…';
    final heroLabel = record.isTextTurn
        ? 'TYPED ➔ FIRST TOKEN'
        : trueLatency != null
        ? 'TRUE LATENCY (Last Word ➔ First Sound Heard)'
        : 'TURNAROUND (COMMIT ➔ First Sound Heard)';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E24),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFF6B35), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'TURN #${record.turnIndex}  •  ${record.isTextTurn ? 'TYPED' : 'VOICE'}  •  ${record.mode.name.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: Color(0xFFFF6B35),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${record.device}  [${record.route}]',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            heroLabel,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            turnaroundStr,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownCard(
    BuildContext context,
    VoiceTurnLatencyRecord record,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        children: [
          if (record.isTextTurn) ...[
            LatencyStageRow(
              label: '1. Typed → lk.chat sent',
              valueMs: record.typedToDispatchMs,
              suffix: '(attention ack + output mode)',
            ),
            LatencyStageRow(
              label: '2. Cloud send → 1st token',
              valueMs: record.cloudLlmTtftMs,
            ),
            LatencyStageRow(
              label: '3. Reply stream (1st → final)',
              valueMs: record.replyStreamMs,
              suffix: '(lk.chat final)',
            ),
            const Divider(height: 12),
            LatencyStageRow(
              label: '★ TYPED → 1st token',
              valueMs: record.typedToFirstTokenMs,
            ),
            LatencyStageRow(
              label: '  TYPED → reply complete',
              valueMs: record.typedToReplyDoneMs,
            ),
          ] else ...[
            // Same rows, labels, values and notes as the ASCII box.
            for (final row in record.voiceRows()) ...[
              if (row.section) const Divider(height: 12),
              LatencyStageRow(
                label: row.label,
                valueMs: row.ms,
                suffix: row.note.isEmpty ? null : row.note,
              ),
            ],
            const Divider(height: 12),
            LatencyStageRow(
              label: '21. Agent audio duration',
              valueMs: record.agentPlaybackDurationMs,
              suffix: record.playbackTokSec != null
                  ? '${record.playbackTokSec!.toStringAsFixed(1)} tok/s'
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistorySection(
    BuildContext context,
    List<VoiceTurnLatencyRecord> history,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RECENT TURNS',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: Colors.black54,
          ),
        ),
        const SizedBox(height: 6),
        ...history.map((record) {
          final t = record.turnaroundLatencyMs;
          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.grey[200]!),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Turn #${record.turnIndex}  (${record.device})',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  t != null
                      ? '${formatVoiceLatencyDuration(t)} turnaround'
                      : 'In flight',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: t != null ? const Color(0xFFFF6B35) : Colors.grey,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
