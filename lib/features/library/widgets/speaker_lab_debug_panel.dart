import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/library/widgets/speaker_lab_id_live_panel.dart';
import 'package:noa/features/speaker_segmentation/providers/speaker_lab_trace_provider.dart';

enum _SpeakerLabTab { heard, liveId }

/// Dev Tools speaker-id lab. Off by default.
class SpeakerLabDebugPanel extends ConsumerStatefulWidget {
  const SpeakerLabDebugPanel({super.key});

  @override
  ConsumerState<SpeakerLabDebugPanel> createState() =>
      _SpeakerLabDebugPanelState();
}

class _SpeakerLabDebugPanelState extends ConsumerState<SpeakerLabDebugPanel> {
  late bool _enabled;
  late bool _notesLive;
  late bool _notesPreview;
  _SpeakerLabTab _tab = _SpeakerLabTab.heard;

  @override
  void initState() {
    super.initState();
    _enabled = UserPrefs().speakerLabDebugEnabled;
    _notesLive = UserPrefs().notesDiarizationLive;
    _notesPreview = UserPrefs().notesLivePreview;
  }

  Future<void> _onNotesPreviewToggle(bool value) async {
    await UserPrefs().saveNotesLivePreview(value);
    if (mounted) {
      setState(() => _notesPreview = value);
    }
  }

  Future<void> _onNotesLiveToggle(bool value) async {
    await UserPrefs().saveNotesDiarizationLive(value);
    if (mounted) {
      setState(() => _notesLive = value);
    }
  }

  Future<void> _onToggle(bool value) async {
    await UserPrefs().saveSpeakerLabDebugEnabled(value);
    if (!value) {
      ref.read(speakerLabTraceProvider.notifier).clear();
    }
    if (mounted) {
      setState(() {
        _enabled = value;
        if (!value) {
          _tab = _SpeakerLabTab.heard;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Text(
          'SPEAKER LAB',
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Color(0xFF00E676),
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Off: no traces and no extra infers. On: Heard is a live tap of '
          'the production pipeline. Live ID pauses VAS — it is a lab probe, '
          'not a second Halo view at the same time.',
          style: TextStyle(fontSize: 10, color: AppColors.textColorGrey),
        ),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Enable speaker lab',
                style: TextStyle(
                  fontFamily: AppFonts.pixel,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textColorBlack,
                ),
              ),
            ),
            Switch(
              value: _enabled,
              onChanged: _onToggle,
              activeThumbColor: const Color(0xFF00E676),
            ),
          ],
        ),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Notes: live Nemotron stream',
                style: TextStyle(
                  fontFamily: AppFonts.pixel,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textColorBlack,
                ),
              ),
            ),
            Switch(
              value: _notesLive,
              onChanged: _onNotesLiveToggle,
              activeThumbColor: const Color(0xFF00E676),
            ),
          ],
        ),
        const Text(
          'On: one stream per note, split on each pause (SDK live mode). '
          'Off: each finished clip is split offline. Applies from the next '
          'note.',
          style: TextStyle(fontSize: 10, color: AppColors.textColorGrey),
        ),
        Row(
          children: [
            const Expanded(
              child: Text(
                'LIVE WORDS PREVIEW',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textColorBlack,
                ),
              ),
            ),
            Switch(
              value: _notesPreview,
              onChanged: _onNotesPreviewToggle,
              activeThumbColor: const Color(0xFF00E676),
            ),
          ],
        ),
        const Text(
          'On: a Whisper stream paints the words as they are spoken; the '
          'labelled line replaces them when Nemotron commits. Off: text '
          'only at commit. Applies from the next note.',
          style: TextStyle(fontSize: 10, color: AppColors.textColorGrey),
        ),
        if (_enabled) ...[
          const SizedBox(height: 8),
          SegmentedButton<_SpeakerLabTab>(
            segments: const [
              ButtonSegment(value: _SpeakerLabTab.heard, label: Text('Heard')),
              ButtonSegment(
                value: _SpeakerLabTab.liveId,
                label: Text('Live ID'),
              ),
            ],
            selected: {_tab},
            onSelectionChanged: (s) {
              setState(() => _tab = s.first);
            },
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
          const SizedBox(height: 8),
          if (_tab != _SpeakerLabTab.heard)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Live ID pauses the voice pipeline (same as Wake Word test). '
                'It is not a simultaneous view of the live Halo path.',
                style: TextStyle(fontSize: 10, color: AppColors.textColorGrey),
              ),
            ),
          if (_tab == _SpeakerLabTab.heard) const _HeardFeed(),
          if (_tab == _SpeakerLabTab.liveId) const SpeakerLabIdLivePanel(),
        ],
      ],
    );
  }
}

class _HeardFeed extends ConsumerWidget {
  const _HeardFeed();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(speakerLabTraceProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Talk to Noa. Wake/barge-in speaker-id scores from production — '
          'Heard does not pause VAS.',
          style: TextStyle(fontSize: 10, color: AppColors.textColorGrey),
        ),
        const SizedBox(height: 12),
        const Text(
          'LIVE EVENTS',
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 9,
            letterSpacing: 1,
            color: AppColors.textColorGrey,
          ),
        ),
        const SizedBox(height: 6),
        if (events.isEmpty)
          const Text(
            'No SID events yet',
            style: TextStyle(fontSize: 12, color: AppColors.textColorGrey),
          )
        else
          for (final e in events.take(12))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '${_hhmmss(e.at)}  ${e.summary}',
                style: TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 10,
                  color: e.accepted == true
                      ? const Color(0xFF2E7D32)
                      : e.accepted == false
                      ? const Color(0xFFC62828)
                      : AppColors.textColorBlack,
                ),
              ),
            ),
      ],
    );
  }

  static String _hhmmss(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    final s = t.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
