import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';

/// Dev Tools: GLiNEREL on captured speech — Off, Immediate (tag each note
/// line before it is sent) or Later (hold lines on disk, tag and send when
/// idle). Conversation turns get IDs and their tags go in `user_nlp` batches
/// (right away, or when idle).
///
/// Builds that carry GLiNEREL only ([GlinerelVoiceModel.inBuild]); Later
/// until a tester picks another. The model loads with the voice models;
/// picking a mode starts it if it is not up yet.
class CapturedSpeechNlpSwitch extends ConsumerStatefulWidget {
  const CapturedSpeechNlpSwitch({super.key});

  @override
  ConsumerState<CapturedSpeechNlpSwitch> createState() =>
      _CapturedSpeechNlpSwitchState();
}

class _CapturedSpeechNlpSwitchState
    extends ConsumerState<CapturedSpeechNlpSwitch> {
  late CapturedSpeechNlpMode _mode = CapturedSpeechNlpMode.fromToken(
    UserPrefs().capturedSpeechNlpModeToken,
  );

  Future<void> _apply(CapturedSpeechNlpMode mode) async {
    if (mode == _mode) {
      return;
    }
    await UserPrefs().saveCapturedSpeechNlpModeToken(mode.token);
    if (!mounted) {
      return;
    }
    setState(() {
      _mode = mode;
    });
    // The agent marks Noa's replies nlp_expected only while this is on.
    ref.read(liveKitControllerProvider.notifier).syncGlinerelBatchAttribute();
    if (mode != CapturedSpeechNlpMode.off) {
      CapturedSpeechNlp.requestModel(ref.read(modelRegistryProvider.notifier));
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(
      modelRegistryProvider.select((s) => s[ModelId.glinerel]),
    );
    final tagged = ref.watch(
      glinerelLatencyTrackerProvider.select((s) => s.tagged),
    );
    final untagged = ref.watch(
      glinerelLatencyTrackerProvider.select((s) => s.untagged),
    );
    final held = ref.watch(
      glinerelLatencyTrackerProvider.select((s) => s.laterQueueDepth),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        const Text(
          'On-device GLiNEREL (memory notes)',
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppColors.textColorBlack,
          ),
        ),
        const SizedBox(height: 6),
        SegmentedButton<CapturedSpeechNlpMode>(
          segments: [
            for (final mode in CapturedSpeechNlpMode.values)
              ButtonSegment(value: mode, label: Text(mode.label)),
          ],
          selected: {_mode},
          onSelectionChanged: (selection) => _apply(selection.first),
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
        ),
        const SizedBox(height: 4),
        Text(
          glinerelStatusText(
            mode: _mode,
            english: CapturedSpeechNlp.isEnglish,
            onDeviceSpeech: VasCapability.isOnDeviceSpeechSupported(),
            model: model,
            tagged: tagged,
            untagged: untagged,
            held: held,
          ),
          style: const TextStyle(fontSize: 11, color: AppColors.textColorGrey),
        ),
      ],
    );
  }
}

/// Text under the selector: what the mode does, then model and line counts.
String glinerelStatusText({
  required CapturedSpeechNlpMode mode,
  required bool english,
  required bool onDeviceSpeech,
  required ModelStatus? model,
  required int tagged,
  required int untagged,
  required int held,
}) {
  final what = switch (mode) {
    CapturedSpeechNlpMode.off => 'Off — note lines are sent as text only.',
    CapturedSpeechNlpMode.immediate =>
      'Immediate — each English note line is sent at once and tagged right '
          'after (no conversation or Halo audio on); conversation turns are '
          'tagged right away. Tags go in a batch.',
    CapturedSpeechNlpMode.later =>
      'Later (default) — each English note line is sent at once; its tags '
          'follow when the phone is idle (kept on disk, safe if the app is '
          'killed). Conversation turns are tagged in quiet gaps or when idle. '
          'Tags go in a batch.',
  };
  if (mode == CapturedSpeechNlpMode.off) {
    return what;
  }
  if (!english) {
    return '$what\nApp language is not English: GLiNEREL stays off and '
        'notes use the server path.';
  }
  if (!onDeviceSpeech) {
    return '$what\nNeeds full on-device speech: notes use the server path.';
  }
  final state = switch (model?.phase) {
    ModelPhase.ready => 'ready',
    ModelPhase.loading => 'downloading / starting…',
    ModelPhase.error =>
      'failed — retried with the voice models (${model?.errorMessage})',
    _ => 'loads with the voice models',
  };
  final lines = StringBuffer(
    'Model: $state\nNote lines: $tagged tagged · $untagged without',
  );
  if (mode == CapturedSpeechNlpMode.later || held > 0) {
    lines.write(' · $held waiting');
  }
  return '$what\n$lines';
}
