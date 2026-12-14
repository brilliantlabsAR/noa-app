import 'package:noa/features/bluetooth/utils/connect_modal_display_policy.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';

/// What the home bubble shows for the first-run guide. Null when the guide has
/// nothing to say right now (normal chat bubble shows instead).
typedef FirstRunGuideBubble = ({
  String message,
  bool offerNext,
  String nextLabel,
  // "Open Settings" to watch the model download (talk lesson waiting on it).
  bool openSettings,
});

final firstRunGuideBubbleProvider = Provider<FirstRunGuideBubble?>((ref) {
  final guide = ref.watch(firstRunGuideProvider);
  if (!guide.hydrated) {
    return null;
  }
  final step = guide.step;
  // A note in progress keeps its own copy even if chat just moved.
  final noteInProgress =
      step == FirstRunGuideStep.voiceNote && guide.noteActive;
  // The "how to end the chat" hint is for mid-conversation — it must show
  // over the fresh reply.
  final talkEndHint = step == FirstRunGuideStep.talkToNoa && guide.talkEndHint;
  // Talk lesson waiting on connect models (download / load).
  final modelsLoading =
      step == FirstRunGuideStep.talkToNoa &&
      ref.watch(connectModelsLoadingProvider);
  // The voice-note lesson follows a chat the user just read in full, and
  // MiniApps ends on its own once MiniApps opens: a late chat message must
  // not hide either until the user has moved past it.
  if (guide.chatRecent &&
      !noteInProgress &&
      !talkEndHint &&
      step != FirstRunGuideStep.voiceNote &&
      step != FirstRunGuideStep.miniApps) {
    return null;
  }
  if (step == FirstRunGuideStep.awaitHatch) {
    final ceremonyUp = ref.watch(
      chatOverlayNotifierProvider.select(
        (d) =>
            d.showingQuestionnaire ||
            d.genesisHatchRevealPending ||
            d.genesisHatchMeetPrompt != null,
      ),
    );
    if (ceremonyUp) {
      return null;
    }
  }
  if (step == FirstRunGuideStep.meetNpc) {
    final toursDone = ref.watch(
      postTabWalkthroughProvider.select((w) => w.isPostTabWalkthroughComplete),
    );
    if (!toursDone) {
      return null;
    }
  }
  final message = firstRunGuideMessage(
    step: step,
    phoneMode: ref.watch(glasslessModeNotifierProvider),
    noteActive: guide.noteActive,
    hatchSlow: guide.hatchSlow,
    hatchFailed: guide.hatchFailed,
    hatchRefusalMessage: guide.hatchRefusal?.message,
    talkEndHint: talkEndHint,
    afterHatch: ref.watch(
      profileProvider.select((p) => profileGenesisNamingComplete(p.value)),
    ),
    voiceReady:
        step != FirstRunGuideStep.talkToNoa ||
        ref.watch(connectSessionSettledProvider),
    modelsLoading: modelsLoading,
  );
  if (message == null) {
    return null;
  }
  final hatchFailed = guide.hatchFailed && step.waitsOnHatch;
  return (
    message: message,
    // The closing message is read-and-dismiss: [Got it] shows right away.
    // No "Next" while models load: the lesson starts once they are ready
    // (Next re-arms when the voice session settles).
    offerNext:
        (guide.offerNext && !modelsLoading) ||
        hatchFailed ||
        step == FirstRunGuideStep.meetNpc,
    nextLabel: hatchFailed
        ? (guide.hatchRefusal != null ? 'Change answers' : 'Try again')
        : (step == FirstRunGuideStep.meetNpc ? 'Got it' : 'Next'),
    openSettings: modelsLoading && !talkEndHint,
  );
});
