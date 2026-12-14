import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_audio.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_engine.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_models.dart';

class SmartTurnLabLiveStatus extends StatelessWidget {
  const SmartTurnLabLiveStatus({super.key, required this.engine});

  final SmartTurnLabEngine engine;

  @override
  Widget build(BuildContext context) {
    final trial = engine.lastTrial;
    final recSec = (engine.bufferMs / 1000).toStringAsFixed(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          engine.status,
          style: LibraryDevPanelTheme.panelValue(context).copyWith(
            color: engine.awaitingContinuation
                ? Colors.red
                : (engine.phase == SmartTurnLabPhase.pausing
                      ? Colors.orange
                      : Colors.blue),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'REC ${recSec}s · silence ${engine.silenceMs}ms · '
          '${engine.awaitingContinuation ? 'AFTER COMMIT ${engine.commitSilenceMs}ms' : (engine.lastHold ? 'HOLD' : '—')} · '
          'prod split ${engine.wouldSplit ? 'YES' : 'no'}',
          style: LibraryDevPanelTheme.panelLabel(context),
        ),
        const SizedBox(height: 8),
        SmartTurnLabMeter(
          label: 'VAD',
          value: engine.lastVad,
          active: engine.lastVad >= PipelineConfig.vadThreshold,
          color: Colors.green,
        ),
        const SizedBox(height: 6),
        SmartTurnLabMeter(
          label: 'EOT',
          value: engine.lastEot,
          active: engine.lastEot >= PipelineConfig.smartTurnEotThreshold,
          color: Colors.deepOrange,
        ),
        if (trial != null) ...[
          const SizedBox(height: 12),
          SmartTurnLabTrialCard(
            key: ValueKey(
              trial.combinedWavPath ??
                  '${trial.durationMs}-${trial.combinedTranscript}',
            ),
            trial: trial,
          ),
        ],
        if (engine.logLines.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Events', style: LibraryDevPanelTheme.panelLabel(context)),
          const SizedBox(height: 4),
          ...engine.logLines
              .take(8)
              .map(
                (line) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    line,
                    style: LibraryDevPanelTheme.panelBody(context)
                        .copyWith(fontSize: 11, height: 1.3),
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

class SmartTurnLabMeter extends StatelessWidget {
  const SmartTurnLabMeter({
    super.key,
    required this.label,
    required this.value,
    required this.active,
    required this.color,
  });

  final String label;
  final double value;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 36,
          child: Text(label, style: LibraryDevPanelTheme.panelBody(context)),
        ),
        Expanded(
          child: LinearProgressIndicator(
            value: value.clamp(0.0, 1.0),
            backgroundColor: Colors.grey[300],
            valueColor: AlwaysStoppedAnimation<Color>(
              active ? color : Colors.grey,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 36,
          child: Text(
            value.toStringAsFixed(2),
            style: LibraryDevPanelTheme.panelValue(context),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}

class SmartTurnLabTrialCard extends StatelessWidget {
  const SmartTurnLabTrialCard({super.key, required this.trial});

  final SmartTurnLabTrial trial;

  @override
  Widget build(BuildContext context) {
    final body = LibraryDevPanelTheme.panelBody(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(
          color: trial.wouldJumpIn
              ? Colors.red
              : (trial.isMismatch ? Colors.orange : Colors.green),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trial.verdictLabel,
            style: LibraryDevPanelTheme.panelLabel(context).copyWith(
              color: trial.wouldJumpIn
                  ? Colors.red
                  : (trial.isMismatch ? Colors.orange : Colors.green),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Clip A (Noah would answer)',
            style: LibraryDevPanelTheme.panelLabel(context),
          ),
          Text(
            trial.combinedTranscript.isEmpty
                ? '(empty)'
                : trial.combinedTranscript,
            style: body,
          ),
          const SizedBox(height: 8),
          Text(
            'How expected (each pause)',
            style: LibraryDevPanelTheme.panelLabel(context),
          ),
          Text(trial.expectedJoined, style: body),
          if (trial.postCommitTranscript.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'After COMMIT (clip B)',
              style: LibraryDevPanelTheme.panelLabel(context),
            ),
            Text(trial.postCommitTranscript, style: body),
          ],
          const SizedBox(height: 8),
          Text(
            'Pauses: ${trial.pauseMsList.isEmpty ? 'none' : trial.pauseMsList.map((ms) => '${ms}ms').join(', ')}'
            ' · COMMIT silence: ${trial.commitSilenceMs}ms'
            ' · production split: ${trial.wouldProductionSplit ? 'YES' : 'NO'}',
            style: body.copyWith(fontSize: 11),
          ),
          if (trial.hasAudio) ...[
            const SizedBox(height: 10),
            SmartTurnLabAudioBar(trial: trial),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: trial.shareText));
                if (context.mounted) {
                  showToast('Copied comparison', context);
                }
              },
              child: const Text('Copy for Slack'),
            ),
          ),
        ],
      ),
    );
  }
}
