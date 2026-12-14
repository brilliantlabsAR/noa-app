import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/models/getting_started_models.dart';
import 'package:noa/features/onboarding/persistence/first_run_order_store.dart';
import 'package:noa/features/onboarding/persistence/getting_started_store.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('GettingStarted');

/// The Home "Getting started" checklist for the short first run.
///
/// Every row is ticked from what really happened (a message to Noa, a named
/// avatar, a character talk, a match you took part in, a mini app made since
/// the first run started) and stays ticked. Only short-first-run accounts past the closing map card get
/// it — people updating the app never see a checklist appear.
class GettingStartedNotifier extends Notifier<GettingStartedState> {
  @override
  GettingStartedState build() {
    final uid = ref.watch(appStateManagerProvider.select((s) => s.userId));
    // Watched before the short-order check: that flag is plain storage, set
    // after this provider first builds, so the guide moving is what brings
    // the checklist back here to see it.
    final guideStep = ref.watch(firstRunGuideProvider.select((g) => g.step));
    // Moments, not lasting facts: saved the first time they happen, even
    // before the checklist shows.
    final onWorldMap = ref.watch(
      mapZoomLevelNotifierProvider.select((l) => l == MapZoomLevel.global),
    );
    final statsOpen = ref.watch(growthHudOpenProvider);
    if (uid == null || uid.isEmpty || !FirstRunOrderStore.isShortOrder(uid)) {
      return const GettingStartedState();
    }
    if (guideStep != FirstRunGuideStep.none) {
      if (onWorldMap) {
        _recordFirstUse(uid, GettingStartedItem.exploreWorld);
      }
      if (statsOpen) {
        _recordFirstUse(uid, GettingStartedItem.checkStats);
      }
    }
    final eligible =
        guideStep == FirstRunGuideStep.meetNpcLater ||
        guideStep == FirstRunGuideStep.done;
    if (!eligible) {
      return const GettingStartedState();
    }

    final talked = ref.watch(
      chatOverlayNotifierProvider.select(
        (c) => c.messages.any((m) => m.isUser),
      ),
    );
    final named = ref.watch(
      profileProvider.select((p) => profileGenesisNamingComplete(p.value)),
    );
    // A challenge someone sent you does not count until you play it.
    final battled = ref.watch(
      pvpMatchesProvider.select(
        (matches) => matches.any(
          (m) => m.relation.state != PvpRelationState.challengeReceived,
        ),
      ),
    );
    // Only programs made after the first run started: starter programs on a
    // new account (or ones that load late) are older and never count.
    final startedAt = FirstRunOrderStore.startedAt(uid);
    final madeMiniApp = ref.watch(
      programsNotifierProvider.select(
        (s) =>
            startedAt != null &&
            s.programs.any(
              (p) =>
                  p.forkedFromId == null &&
                  (p.createdAt?.isAfter(startedAt) ?? false),
            ),
      ),
    );
    final stored = GettingStartedStore.done(uid);
    final live = {
      if (talked) GettingStartedItem.talkToNoa,
      if (named) GettingStartedItem.hatchAvatar,
      if (battled) GettingStartedItem.battleFriend,
      if (madeMiniApp) GettingStartedItem.makeMiniApp,
    };
    final done = {...stored, ...live};
    if (done.length != stored.length) {
      GettingStartedStore.saveDone(uid, done);
      _log.info(
        '[GETTING_STARTED] ticked ${live.difference(stored).map((i) => i.name)}',
      );
    }

    return GettingStartedState(
      eligible: true,
      dismissed: GettingStartedStore.dismissed(uid),
      done: done,
    );
  }

  /// Ticks [item] the first time it happens and shows its one-time tip.
  /// The tick is the "seen" flag, so the tip never repeats.
  void _recordFirstUse(String uid, GettingStartedItem item) {
    final stored = GettingStartedStore.done(uid);
    if (stored.contains(item)) {
      return;
    }
    GettingStartedStore.saveDone(uid, {...stored, item});
    _log.info('[GETTING_STARTED] first ${item.name}');
    final tip = item.firstUseTip;
    if (tip == null) {
      return;
    }
    // Not during build: the toast mounts an overlay.
    Future.microtask(
      () =>
          LocalNotification.showInfo(tip, duration: const Duration(seconds: 7)),
    );
  }

  /// "Hide" in the sheet: the Home chip goes away for good.
  void dismiss() {
    final uid = ref.read(appStateManagerProvider).userId;
    if (uid == null || uid.isEmpty) {
      return;
    }
    GettingStartedStore.dismiss(uid);
    state = GettingStartedState(
      eligible: state.eligible,
      dismissed: true,
      done: state.done,
    );
    _log.info('[GETTING_STARTED] hidden');
  }
}

final gettingStartedProvider =
    NotifierProvider<GettingStartedNotifier, GettingStartedState>(
      GettingStartedNotifier.new,
    );
