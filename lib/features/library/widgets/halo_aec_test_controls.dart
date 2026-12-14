import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/library/providers/halo_aec_tune_provider.dart';
import 'package:noa/services/halo_tts_capture.dart';
import 'package:share_plus/share_plus.dart';

/// Firmware AEC A/B on the same firmware: shipped defaults, the 0.8.17
/// value set, or the Halo 04 kappa 0.40 set.
class HaloAecTuneRow extends ConsumerWidget {
  const HaloAecTuneRow({super.key, required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tune = ref.watch(haloAecTuneProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Firmware AEC',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        SegmentedButton<HaloAecTune>(
          segments: [
            for (final t in HaloAecTune.values)
              ButtonSegment(value: t, label: Text(t.label)),
          ],
          selected: {tune},
          onSelectionChanged: enabled
              ? (s) => ref.read(haloAecTuneProvider.notifier).apply(s.first)
              : null,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
        ),
        const SizedBox(height: 4),
        Text(
          enabled
              ? 'Needs FW 0.8.19+. Defaults is what ships. κ 0.40 is '
                    "tuned to the developer's Halo 04 only. Applies at once; "
                    'back to Defaults on reconnect.'
              : 'Connect a Halo to switch.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Saves the exact audio Noa sent to Halo for the last reply, to line up
/// with the mic WAV (echo vs what was played).
class HaloReplyWavRow extends StatefulWidget {
  const HaloReplyWavRow({super.key});

  @override
  State<HaloReplyWavRow> createState() => _HaloReplyWavRowState();
}

class _HaloReplyWavRowState extends State<HaloReplyWavRow> {
  late bool _capture = UserPrefs().haloTtsCaptureLastReply;

  Future<void> _setCapture(bool value) async {
    await UserPrefs().saveHaloTtsCaptureLastReply(value);
    if (!mounted) {
      return;
    }
    setState(() {
      _capture = value;
    });
  }

  Future<void> _share() async {
    final file = await HaloTtsCapture.lastFile();
    if (!await file.exists()) {
      if (mounted) {
        showToast('No reply saved yet', context, kind: AppToastKind.warning);
      }
      return;
    }
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Save last Noa reply WAV',
                style: theme.textTheme.titleSmall,
              ),
            ),
            Switch(
              value: _capture,
              activeThumbColor: AppColors.primaryColor,
              onChanged: _setCapture,
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _capture ? _share : null,
            child: const Text('Share last reply WAV'),
          ),
        ),
      ],
    );
  }
}
