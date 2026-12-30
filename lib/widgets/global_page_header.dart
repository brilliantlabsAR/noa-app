import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_sheet.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/play_hub_open_request_provider.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/overlay/providers/overlay_speech_mute_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/widgets/candy/candy.dart';
import 'package:noa/widgets/header_brand_crossfade.dart';
import 'package:noa/widgets/model_download_header_indicator.dart';

/// Global page header — Noa / LAB crossfade + settings actions.
class GlobalPageHeader extends ConsumerStatefulWidget {
  const GlobalPageHeader({super.key});

  @override
  ConsumerState<GlobalPageHeader> createState() => _GlobalPageHeaderState();
}

class _GlobalPageHeaderState extends ConsumerState<GlobalPageHeader> {
  static final GlobalKey _headerKey = GlobalKey(
    debugLabel: 'global_page_header',
  );

  /// Page scroll position: 0 = Home, 1 = Lab/tools. A notifier so a swipe
  /// rebuilds only the brand crossfade, not the whole header.
  final ValueNotifier<double> _pagePosition = ValueNotifier(
    HeaderBrandConstants.homePageIndex.toDouble(),
  );

  /// Cached controller reference so we don't need ref in the listener
  PageController? _pageController;

  static const Duration _growthHudHeaderSlideDuration = Duration(
    milliseconds: 320,
  );

  @override
  void initState() {
    super.initState();
    // Listen to page controller for position updates
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _pageController = ref.read(pageControllerProvider);
      if (_pageController!.hasClients) {
        _pagePosition.value =
            _pageController!.page ??
            HeaderBrandConstants.homePageIndex.toDouble();
      }
      _pageController!.addListener(_onPageScroll);
    });
  }

  @override
  void dispose() {
    // Remove listener using cached reference (no ref needed)
    _pageController?.removeListener(_onPageScroll);
    _pagePosition.dispose();
    super.dispose();
  }

  void _onPageScroll() {
    // Check mounted first before doing anything
    if (!mounted) {
      return;
    }
    final controller = _pageController;
    if (controller != null && controller.hasClients) {
      _pagePosition.value =
          controller.page ?? HeaderBrandConstants.homePageIndex.toDouble();
    }
  }

  void _schedulePublishHeaderBounds({Duration delay = Duration.zero}) {
    void publish() {
      if (!mounted) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _publishHeaderBounds();
      });
    }

    publish();
    if (delay > Duration.zero) {
      Future<void>.delayed(delay, publish);
    }
  }

  void _publishHeaderBounds() {
    if (!mounted) {
      return;
    }

    final growthHudOpen = ref.read(growthHudOpenProvider);
    if (growthHudOpen) {
      return;
    }

    final ctx = _headerKey.currentContext;
    if (ctx == null) {
      ref.read(pageBoundsProvider.notifier).restoreDefaultHeaderRect(context);
      return;
    }
    final box = ctx.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.maybeOf(ctx)?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null || !box.attached || !overlay.attached) {
      ref.read(pageBoundsProvider.notifier).restoreDefaultHeaderRect(context);
      return;
    }
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final rect = topLeft & box.size;
    if (rect.top < -8 || rect.height < 8) {
      ref.read(pageBoundsProvider.notifier).restoreDefaultHeaderRect(context);
      return;
    }
    ref.read(pageBoundsProvider.notifier).setHeaderRect(rect);
  }

  /// The "+" action: Play hub sheet (also run by [playHubOpenRequestProvider]).
  void _openPlayHub() {
    unawaited(showPlayHubSheet(context, ref));
  }

  @override
  Widget build(BuildContext context) {
    // Tutorial "+" coach: a tap on the spotlit button runs the real action.
    ref.listen<int>(playHubOpenRequestProvider, (previous, next) {
      if (mounted) {
        _openPlayHub();
      }
    });
    ref.listen<bool>(growthHudOpenProvider, (previous, next) {
      if (previous == true && next == false) {
        _schedulePublishHeaderBounds(
          delay:
              _growthHudHeaderSlideDuration + const Duration(milliseconds: 40),
        );
      }
    });

    final settingsOpen = ref.watch(settingsOverlayOpenProvider);

    final path = GoRouterState.of(context).uri.path;

    // ── Header Close Icon visibility
    final encounterStatus = ref.watch(
      encounterControllerProvider.select((s) => s.status),
    );
    final chatOverlaySnapshot = ref.watch(
      chatOverlayNotifierProvider.select((s) => s.state),
    );
    final encounterActive = encounterStatus != EncounterStatus.idle;
    final genesisQuestionnaire = ref.watch(
      chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
    );
    final genesisSubmitError = ref.watch(
      chatOverlayNotifierProvider.select((s) => s.genesisSubmitError),
    );
    final genesisHatchRevealPending = ref.watch(
      chatOverlayNotifierProvider.select((s) => s.genesisHatchRevealPending),
    );
    final genesisHatchMeetPrompt = ref.watch(
      chatOverlayNotifierProvider.select((s) => s.genesisHatchMeetPrompt),
    );
    final hatchingPhase = ref.watch(hatchingStateProvider);
    final namePromptLoadError =
        genesisSubmitError == InteractionConstants.genesisNamePromptLoadError;
    // Name-load error is recoverable (Retry/Close / header X) — not locked.
    final genesisCeremonyLocked =
        (genesisQuestionnaire && !namePromptLoadError) ||
        genesisHatchRevealPending ||
        (genesisHatchMeetPrompt != null && genesisHatchMeetPrompt.isNotEmpty) ||
        hatchingPhase == HatchingPhase.waitingForAvatar ||
        hatchingPhase == HatchingPhase.blasting ||
        hatchingPhase == HatchingPhase.revealingAvatar;
    final evolutionQaActive = ref.watch(
      evolutionNotifierProvider.select((s) => s.isConversationActive),
    );
    final namePromptActive = ref.watch(
      namePromptNotifierProvider.select((s) => s.isConversationActive),
    );
    // Evolution Q&A or the name prompt: the avatar asking, closable.
    final evolutionActive = evolutionQaActive || namePromptActive;
    final npcTalkActive = ref.watch(npcTalkProvider.select((s) => s.isActive));
    // An NPC that speaks gets the speaker (mute) button; a shadow does not.
    final showMuteButton = ref.watch(
      npcTalkProvider.select((s) => s.talk?.speaks ?? false),
    );
    final speechMuted = showMuteButton
        ? ref.watch(overlaySpeechMuteProvider)
        : false;

    final chatOverlayFullscreen =
        chatOverlaySnapshot == ChatOverlayState.expanded ||
        chatOverlaySnapshot == ChatOverlayState.transitioning;

    // Genesis questionnaire + hatch ceremony are mandatory — no header X.
    final chatNeedsHeaderClose =
        chatOverlayFullscreen && !genesisCeremonyLocked;

    final wizardActive = ref.watch(
      challengeWizardProvider.select((s) => s.isActive),
    );

    final onMainTabWithCloseSupport =
        path.startsWith(RouteConstants.world) ||
        path.startsWith(RouteConstants.avatar) ||
        path.startsWith(RouteConstants.home) ||
        (path.startsWith(RouteConstants.tools) &&
            !path.startsWith(RouteConstants.programEditorPrefix));

    final showCloseButton =
        onMainTabWithCloseSupport &&
        (encounterActive ||
            chatNeedsHeaderClose ||
            wizardActive ||
            evolutionActive ||
            npcTalkActive);

    // Mandatory journey: header SKIP removed (Genesis / Halo / product tour).

    final onMainTabs =
        path.startsWith(RouteConstants.world) ||
        path.startsWith(RouteConstants.avatar) ||
        path.startsWith(RouteConstants.home);

    // 👾 Play lives in the capsule above the bottom bar (HomeActionCapsule).
    final bleConnected = ref.watch(
      bluetoothControllerProvider.select(
        (s) =>
            s.connectionState == BluetoothConnectionState.connected &&
            s.connectedDevice != null,
      ),
    );
    // The ring picks its own phase (voice, then vision). Voice steps aside
    // while connected — Settings' connect screen shows it then.
    final showModelDownloadIndicator =
        VasCapability.isPlatformSupported() && onMainTabs;
    final allowVoiceDownloadRing =
        !bleConnected &&
        ref.watch(liveKitRoomStatusProvider) != RoomConnectionStatus.connected;

    _schedulePublishHeaderBounds();

    return Padding(
      // add a little more breathing room above the logo
      padding: const EdgeInsets.only(top: 2, bottom: 0),
      child: Stack(
        children: [
          // Page brand logos — crossfade while swiping Home ↔ Lab.
          Align(
            alignment: Alignment.topCenter,
            child: KeyedSubtree(
              key: _headerKey,
              // Just the brand: Settings open from the dock's Halo tile and
              // close by swiping the sheet down.
              child: ValueListenableBuilder<double>(
                valueListenable: _pagePosition,
                builder: (context, pagePosition, _) => HeaderBrandCrossfade(
                  pagePosition: pagePosition,
                  settingsOpen: settingsOpen,
                ),
              ),
            ),
          ),

          if (showModelDownloadIndicator && !showMuteButton)
            Positioned(
              left: 16,
              top: 0,
              child: ModelDownloadHeaderIndicator(
                allowVoicePhase: allowVoiceDownloadRing,
              ),
            ),

          if (showMuteButton)
            Positioned(
              left: 16,
              top: 0,
              child: _HeaderCandyButton(
                label: speechMuted ? 'Unmute' : 'Mute',
                icon: speechMuted ? Icons.volume_off : Icons.volume_up,
                onTap: () {
                  ref.read(overlaySpeechMuteProvider.notifier).toggle();
                },
              ),
            ),

          if (showCloseButton)
            Positioned(
              right: 16,
              top: 0,
              child: _HeaderCandyButton(
                label: 'Close',
                icon: Icons.close,
                onTap: () {
                  // Stop in-flight TTS BEFORE clearing overlay state for
                  // encounter / Genesis only. Normal expanded LiveKit chat
                  // must keep speaking after dismiss.
                  // Without early stop on those modes, a queued microtask can
                  // fire ~190 ms after state clears and push
                  // ConversationCoordinator into a 15 s postResponse window
                  // while VAS is already in WW-listening mode (mic appears deaf).
                  final shouldStopTts =
                      encounterActive ||
                      evolutionActive ||
                      ref
                          .read(chatOverlayNotifierProvider.notifier)
                          .shouldStopTtsOnUiDismiss;
                  if (shouldStopTts && VasCapability.isSupported()) {
                    ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
                    // Local TTS stop schedules ConversationCoordinator.postResponse
                    // on a microtask; clear it after overlay dismiss so wake-word
                    // listening works (Genesis cross and encounter exit).
                    final headerState = this;
                    Future<void>.delayed(const Duration(milliseconds: 250), () {
                      if (!headerState.mounted) {
                        return;
                      }
                      headerState.ref
                          .read(conversationCoordinatorProvider.notifier)
                          .notifyConversationEnded();
                    });
                  }
                  if (encounterStatus == EncounterStatus.introPrompt) {
                    // Force-close: skip declineEncounterChat() which shows the
                    // NPC "declined" response for 2s before exiting.
                    ref
                        .read(encounterControllerProvider.notifier)
                        .declineEncounter();
                  } else if (encounterActive) {
                    ref
                        .read(encounterControllerProvider.notifier)
                        .exitEncounter();
                  }
                  // Challenge wizard: dismiss and return to normal view.
                  if (wizardActive) {
                    ref.read(challengeWizardProvider.notifier).dismiss();
                  }
                  // Evolution Q&A: close; pending question keeps its bubble.
                  if (evolutionQaActive) {
                    ref.read(evolutionNotifierProvider.notifier).dismiss();
                  }
                  // Name prompt: close; it asks again next app run.
                  if (namePromptActive) {
                    ref.read(namePromptNotifierProvider.notifier).dismiss();
                  }
                  // An NPC talking: close (stops its voice).
                  if (npcTalkActive) {
                    ref.read(npcTalkProvider.notifier).closeByPlayer();
                  }
                  // Genesis / retro chat: collapse expanded UI or clear in-flight reply.
                  if (chatNeedsHeaderClose) {
                    unawaited(
                      ref
                          .read(chatOverlayNotifierProvider.notifier)
                          .dismissFromHeaderClose(),
                    );
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Header ✕ / mute: a small cream candy square (the dock's ✕) that
/// presses in, centred in the header's 48 px tap area.
class _HeaderCandyButton extends StatelessWidget {
  const _HeaderCandyButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  static const double _face = 38;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: CandyButton(
          color: CandyStyle.cream,
          width: _face,
          faceHeight: _face,
          radius: 11,
          semanticLabel: label,
          onTap: onTap,
          child: Icon(icon, size: 20),
        ),
      ),
    );
  }
}
