import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/firmware_versions.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/library/providers/halo_aec_tune_provider.dart';
import 'package:noa/features/library/providers/halo_mic_gain_provider.dart';
import 'package:noa/features/library/providers/halo_speaker_budget_provider.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/halo_aec_test_controls.dart';
import 'package:noa/features/library/widgets/mic_pipeline_rms_graph.dart';
import 'package:noa/services/vas_mic_pipeline_monitor.dart';
import 'package:noa/widgets/components/base_button.dart';

/// Halo AEC end-to-end test: firmware + mic gain + AEC A/B, live mic level,
/// echo while Noa speaks, barge-in counts, and WAVs / a report to share.
/// Off by default (no VAS overhead until "Measure" is on).
class MicPipelineMonitorPanel extends ConsumerStatefulWidget {
  const MicPipelineMonitorPanel({super.key});

  @override
  ConsumerState<MicPipelineMonitorPanel> createState() =>
      _MicPipelineMonitorPanelState();
}

class _MicPipelineMonitorPanelState
    extends ConsumerState<MicPipelineMonitorPanel> {
  String _report(String deviceFw, int micGain, HaloAecTune tune) {
    final monitor = ref.read(vasMicPipelineMonitorProvider.notifier);
    return [
      'Halo AEC test',
      'FW device=${deviceFw.isEmpty ? '?' : deviceFw} '
          'bundled=${DeviceFirmwareVersions.haloFirmwareVersion} · '
          'AEC=${tune.label} · mic gain=$micGain',
      monitor.aecTestSummary(),
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snap = ref.watch(vasMicPipelineMonitorProvider);
    final monitor = ref.read(vasMicPipelineMonitorProvider.notifier);
    final micGain = ref.watch(haloMicGainProvider);
    final haloConnected = ref.watch(haloMicGainAvailableProvider);
    final tune = ref.watch(haloAecTuneProvider);
    final deviceFw = ref.watch(
      deviceControllerProvider.select((s) => s.currentFirmwareVersion),
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.primaryColor, width: 2),
        borderRadius: BorderRadius.circular(8),
        color: const Color(0xFFF5F5F5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Halo AEC test',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.primaryColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Turn on Measure, talk to Noa and interrupt long replies '
            '(mid-reply and right at the start). Switch the firmware AEC, '
            'Reset, repeat, then Copy report for each side.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _statusRow(
            context,
            'FW',
            'device ${deviceFw.isEmpty ? '—' : deviceFw} · bundled '
                '${DeviceFirmwareVersions.haloFirmwareVersion}',
          ),
          const SizedBox(height: 8),
          _MicGainRow(
            gain: micGain,
            enabled: haloConnected,
            onStep: (delta) =>
                ref.read(haloMicGainProvider.notifier).step(delta),
            onReset: () => ref.read(haloMicGainProvider.notifier).reset(),
          ),
          const SizedBox(height: 12),
          _SpeakerBudgetRow(
            budget: ref.watch(haloSpeakerBudgetProvider),
            enabled: haloConnected,
            onStep: (delta) =>
                ref.read(haloSpeakerBudgetProvider.notifier).step(delta),
            onReset: () => ref.read(haloSpeakerBudgetProvider.notifier).reset(),
          ),
          const SizedBox(height: 12),
          HaloAecTuneRow(enabled: haloConnected),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Measure',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Switch(
                value: snap.monitorEnabled,
                onChanged: (val) async {
                  await monitor.setMonitorEnabled(val);
                },
                activeThumbColor: AppColors.primaryColor,
              ),
            ],
          ),
          if (snap.monitorEnabled) ...[
            _statusRow(context, 'Mic path', snap.micPathLabel),
            _statusRow(context, 'Noa', snap.ttsActive ? 'speaking' : '—'),
            _statusRow(
              context,
              'Level',
              '${_dbfs(snap.lastLevel)} dBFS · VAD '
                  '${(snap.lastVad * 100).toStringAsFixed(0)}%',
            ),
            _statusRow(
              context,
              'Echo',
              snap.hasTtsLevelStats
                  ? 'while Noa spoke: mean ${_dbfs(snap.ttsLevelMean)}, '
                        'max ${_dbfs(snap.ttsLevelMax)} dBFS'
                  : '— (let Noa reply)',
            ),
            _statusRow(
              context,
              'Barge',
              'stopped Noa ${snap.bargeStops} · rejected: speaker check '
                  '${snap.bargeRejectSid}, level ${snap.bargeRejectRmsGate}, '
                  'wipe ${snap.bargeRejectConfirmWipe}',
            ),
            const SizedBox(height: 8),
            MicPipelineRmsGraph(controller: monitor.graphController),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Keep mic audio for WAV',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Switch(
                  value: snap.recordingEnabled,
                  onChanged: (val) {
                    monitor.setRecordingEnabled(val);
                  },
                  activeThumbColor: AppColors.primaryColor,
                ),
              ],
            ),
            const HaloReplyWavRow(),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                BaseButton(
                  text: 'Copy report',
                  onPressed: () async {
                    final text = _report(deviceFw, micGain, tune);
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) {
                      showToast(
                        'Report copied',
                        context,
                        kind: AppToastKind.success,
                      );
                    }
                  },
                ),
                BaseButton(
                  text: 'Export mic WAV',
                  onPressed: !snap.recordingEnabled
                      ? null
                      : () async {
                          final path = await monitor.exportWav();
                          if (!context.mounted) {
                            return;
                          }
                          if (path == null) {
                            showToast(
                              'Nothing captured — let Noa reply with '
                              '"Keep mic audio" on',
                              context,
                              kind: AppToastKind.warning,
                            );
                            return;
                          }
                          await Clipboard.setData(ClipboardData(text: path));
                          if (context.mounted) {
                            showToast(
                              'Saved + path copied:\n$path',
                              context,
                              kind: AppToastKind.success,
                            );
                          }
                        },
                ),
                BaseButton(
                  text: 'Reset',
                  onPressed: () {
                    monitor.clear();
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _dbfs(double rms) {
    if (rms <= 0) {
      return '-inf';
    }
    return (20 * math.log(rms) / math.ln10).toStringAsFixed(1);
  }

  Widget _statusRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label, style: LibraryDevPanelTheme.panelLabel(context)),
          ),
          Expanded(
            child: Text(value, style: LibraryDevPanelTheme.panelValue(context)),
          ),
        ],
      ),
    );
  }
}

/// Halo speaker budget stepper (10..100, steps of 5). Sends on every tap;
/// default [HaloSpeakerBudget.defaultBudget]. Lower = quieter top end and
/// less frame vibration reaching the mic.
class _SpeakerBudgetRow extends StatelessWidget {
  const _SpeakerBudgetRow({
    required this.budget,
    required this.enabled,
    required this.onStep,
    required this.onReset,
  });

  final int budget;
  final bool enabled;
  final ValueChanged<int> onStep;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const step = HaloSpeakerBudget.step;
    final canLower = enabled && budget > HaloSpeakerBudget.min;
    final canRaise = enabled && budget < HaloSpeakerBudget.max;
    final isDefault = budget == HaloSpeakerBudget.defaultBudget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Halo speaker budget',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Lower budget',
              visualDensity: VisualDensity.compact,
              onPressed: canLower ? () => onStep(-step) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$budget',
                textAlign: TextAlign.center,
                style: LibraryDevPanelTheme.panelValue(context).copyWith(
                  fontWeight: FontWeight.w700,
                  color: isDefault ? null : AppColors.primaryColor,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Raise budget',
              visualDensity: VisualDensity.compact,
              onPressed: canRaise ? () => onStep(step) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
            TextButton(
              onPressed: enabled && !isDefault ? onReset : null,
              child: const Text('Reset'),
            ),
          ],
        ),
        Text(
          enabled
              ? 'Loudness ceiling, ${HaloSpeakerBudget.min}..'
                    '${HaloSpeakerBudget.max}, default '
                    '${HaloSpeakerBudget.defaultBudget}. Higher is louder but '
                    'can make Halo vibrate. Applies live (speaker restarts). '
                    'Not saved — back to ${HaloSpeakerBudget.defaultBudget} '
                    'on reconnect or relaunch.'
              : 'Connect a Halo to change the speaker budget.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Halo mic gain stepper (-10..10). Sends on every tap; default
/// [HaloMicGain.defaultGain]. Turn on "Measure" to watch the level react.
class _MicGainRow extends StatelessWidget {
  const _MicGainRow({
    required this.gain,
    required this.enabled,
    required this.onStep,
    required this.onReset,
  });

  final int gain;
  final bool enabled;
  final ValueChanged<int> onStep;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canLower = enabled && gain > HaloMicGain.min;
    final canRaise = enabled && gain < HaloMicGain.max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Halo mic gain',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Lower gain',
              visualDensity: VisualDensity.compact,
              onPressed: canLower ? () => onStep(-1) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$gain',
                textAlign: TextAlign.center,
                style: LibraryDevPanelTheme.panelValue(context).copyWith(
                  fontWeight: FontWeight.w700,
                  color: gain == HaloMicGain.defaultGain
                      ? null
                      : AppColors.primaryColor,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Raise gain',
              visualDensity: VisualDensity.compact,
              onPressed: canRaise ? () => onStep(1) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
            TextButton(
              onPressed: enabled && gain != HaloMicGain.defaultGain
                  ? onReset
                  : null,
              child: const Text('Reset'),
            ),
          ],
        ),
        Text(
          enabled
              ? 'Range ${HaloMicGain.min}..${HaloMicGain.max}, '
                    'default ${HaloMicGain.defaultGain}. '
                    'Applies live (mic restarts for a moment). Not saved — '
                    'back to ${HaloMicGain.defaultGain} on reconnect or '
                    'relaunch.'
              : 'Connect a Halo to change mic gain.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
