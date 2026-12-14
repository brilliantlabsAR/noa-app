import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/latency_stage_row.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// GLiNEREL counterpart of the voice and vision latency panels: the latest
/// run's stages (wait, call A, call B, total), note-line counts, and recent
/// runs. Always shown on platforms with on-device voice (empty until a run).
class GlinerelLatencyPanel extends ConsumerWidget {
  const GlinerelLatencyPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latency = ref.watch(glinerelLatencyTrackerProvider);
    final last = latency.last;
    return BaseContainerWithHeader(
      title: 'GLiNEREL Latency',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Text(
          'Mode ${CapturedSpeechNlp.mode.label} · note lines '
          '${latency.tagged} tagged / ${latency.untagged} without · '
          '${latency.laterQueueDepth} waiting',
          style: LibraryDevPanelTheme.panelBody(context)
              .copyWith(fontSize: 11, color: Colors.grey[800]),
        ),
        const SizedBox(height: 10),
        if (latency.startup case final startup?) ...[
          Text(
            'Startup · ${startup.device}',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          LatencyStageRow(
            label: 'Model start',
            valueMs: startup.startModelMs,
            suffix: 'startModel (compiled once per install)',
          ),
          LatencyStageRow(
            label: 'Warm-up',
            valueMs: startup.warmupMs,
            suffix: startup.warmupMs == null
                ? 'failed, see logs'
                : '1 short sample line, 1 call',
          ),
          LatencyStageRow(
            label: 'First run',
            valueMs: startup.firstRunMs,
            suffix: startup.firstRunChars == null
                ? 'waiting for the first line'
                : 'first real line, ${startup.firstRunChars} chars',
          ),
          const SizedBox(height: 12),
        ],
        if (last == null)
          Text(
            'No runs yet. Pick Immediate or Later, then take a note or talk '
            'to Noa in full on-device mode (English).',
            style: LibraryDevPanelTheme.panelBody(context)
                .copyWith(fontStyle: FontStyle.italic, color: Colors.grey[700]),
          )
        else ...[
          Text(
            '${last.source.label} · ${last.mode.label} · ${last.chars} chars',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          if (last.queuedMs != null)
            LatencyStageRow(
              label: 'Waited (Later)',
              valueMs: last.queuedMs,
              suffix: 'held until idle',
            ),
          LatencyStageRow(
            label: 'Call A',
            valueMs: last.callAMs,
            suffix: 'entities + relations 1–8',
          ),
          LatencyStageRow(
            label: 'Call B',
            valueMs: last.callBMs,
            suffix: 'entities + relations 9–15',
          ),
          LatencyStageRow(
            label: 'Total',
            valueMs: last.totalMs,
            suffix: 'both calls + merge',
          ),
          LatencyStageRow(
            label: 'Found',
            valueText: last.entities == null
                ? null
                : '${last.entities} / ${last.relations}',
            suffix: 'entities / relations',
          ),
          LatencyStageRow(
            label: 'Outcome',
            valueText: last.tagged ? 'tagged' : 'none',
            suffix: last.outcome,
          ),
          if (last.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              glinerelFoundText(last),
              style: LibraryDevPanelTheme.panelBody(context)
                  .copyWith(fontSize: 11, color: Colors.grey[800]),
            ),
          ],
          if (latency.records.length > 1) ...[
            const SizedBox(height: 12),
            const Text(
              'Earlier runs (newest first, last '
              '${GlinerelLatencyTracker.maxRecords} kept)',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            for (final r in latency.records.skip(1))
              LatencyStageRow(
                label: '${_clock(r.at)} ${r.source.label} · ${r.chars} ch',
                valueMs: r.totalMs,
                suffix: r.entities == null
                    ? r.outcome
                    : 'found ${r.entities}/${r.relations} · ${r.outcome}',
              ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.copy, size: 14),
                  label: const Text(
                    'COPY SUMMARY',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: glinerelLatencySummary(latency)),
                    );
                    LocalNotification.showSuccess(
                      'GLiNEREL latency copied to clipboard',
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Clear runs and counts',
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () {
                  ref.read(glinerelLatencyTrackerProvider.notifier).clear();
                },
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// `HH:mm:ss` of [at].
String _clock(DateTime at) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
}

/// The tagged line and what the run found, to compare with the graph.
String glinerelFoundText(GlinerelRunRecord r) {
  final b = StringBuffer('Line: "${r.text}"');
  if (r.foundEntities.isNotEmpty) {
    b.write('\nEntities: ${r.foundEntities.join(', ')}');
  }
  if (r.foundRelations.isNotEmpty) {
    b.write('\nLinks: ${r.foundRelations.join('; ')}');
  }
  if (r.tagged && r.foundEntities.isEmpty && r.foundRelations.isEmpty) {
    b.write('\nNothing found');
  }
  return b.toString();
}

/// Plain-text summary of [state] for sharing (one line per run, then what
/// it found).
String glinerelLatencySummary(GlinerelLatencyState state) {
  final b = StringBuffer(
    'GLiNEREL: ${state.tagged} note lines tagged, ${state.untagged} without, '
    '${state.laterQueueDepth} waiting\n',
  );
  if (state.startup case final s?) {
    b.writeln(
      'Startup on ${s.device}: model start ${s.startModelMs} ms, '
      'warm-up ${s.warmupMs ?? '-'} ms, first run ${s.firstRunMs ?? '-'} ms'
      '${s.firstRunChars == null ? '' : ' (${s.firstRunChars} chars)'}',
    );
  }
  for (final r in state.records) {
    b.writeln(
      '${r.at.toIso8601String()} ${r.source.name} ${r.mode.token} '
      'chars=${r.chars} wait=${r.queuedMs ?? '-'} '
      'a=${r.callAMs ?? '-'} b=${r.callBMs ?? '-'} total=${r.totalMs ?? '-'} '
      'found=${r.entities ?? '-'}/${r.relations ?? '-'} — ${r.outcome}',
    );
    if (r.text.isNotEmpty) {
      for (final line in glinerelFoundText(r).split('\n')) {
        b.writeln('  $line');
      }
    }
  }
  return b.toString();
}
