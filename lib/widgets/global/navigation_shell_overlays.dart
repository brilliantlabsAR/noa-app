part of 'package:noa/widgets/global/navigation_shell.dart';

// The overlays stacked over every shell page.
extension on _NavigationShellState {
  /// Builds root-level overlay portals so overlays render above avatar/content
  Widget _buildRootOverlays() {
    // Controllers
    final controllers = ref.watch(overlayControllersProvider);
    final overlayController = controllers.overlayController;
    final modalController = controllers.modalController;

    // State signals
    final overlaySet = ref.watch(globalOverlayLayerProvider);
    final settingsOpen = ref.watch(settingsOverlayOpenProvider);
    final chatOpen = ref.watch(
      chatOverlayNotifierProvider.select(
        (overlay) => overlay.state != ChatOverlayState.hidden,
      ),
    );
    final growthHudOpen = ref.watch(growthHudOpenProvider);
    final wizardActive = ref.watch(
      challengeWizardProvider.select((s) => s.isActive),
    );
    final locationGateBlocks = ref.watch(
      locationGateProvider.select((s) => s.blocksApp),
    );
    ref.watch(chatOverlayStreamTickProvider);
    final showHeaders = _shouldShowHeaders();

    // Keep the overlay portal up for chat/settings/XP/encounter and for the
    // location gate (it must sit above OverlayPortal children — bubble / avatar).
    // Also keep it up on the map shell so Search Friends input stays mounted
    // when Talk-to-Noa chrome / chat bubble is hidden.
    final encounterKeepsPortal = ref.watch(
      encounterControllerProvider.select(
        (s) => s.status != EncounterStatus.idle,
      ),
    );
    final isLoggedIn = ref.watch(
      appStateManagerProvider.select((s) => s.isLoggedIn),
    );
    final pathNow = GoRouterState.of(context).uri.path;
    final onMapShell =
        pathNow.startsWith(RouteConstants.home) ||
        pathNow.startsWith(RouteConstants.avatar);
    final isEditorPath = pathNow.startsWith(RouteConstants.programEditorPrefix);
    final keepPortalForMapSearchFriends =
        isLoggedIn && onMapShell && !isEditorPath;
    final friendProfileOpen = ref.watch(
      mapMarkerUiProvider.select((s) => s.openProfile != null),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      // The header lives in this portal, so the portal is up whenever the
      // header is.
      if (showHeaders ||
          settingsOpen ||
          overlaySet.isNotEmpty ||
          chatOpen ||
          growthHudOpen ||
          wizardActive ||
          locationGateBlocks ||
          encounterKeepsPortal ||
          keepPortalForMapSearchFriends ||
          friendProfileOpen) {
        overlayController.show();
      } else {
        overlayController.hide();
      }
    });

    return OverlayPortal(
      key: const Key('global_overlay_portal'),
      controller: overlayController,
      overlayChildBuilder: (context) {
        final path = GoRouterState.of(context).uri.path;
        final isEditor = path.startsWith(RouteConstants.programEditorPrefix);
        final onAvatarHome =
            path.startsWith(RouteConstants.home) ||
            path.startsWith(RouteConstants.avatar);
        final encounterStatus = ref.watch(
          encounterControllerProvider.select((s) => s.status),
        );
        // Show Growth HUD on avatar/home when idle, OR whenever a post-fight
        // narrative has been set (covers PvP result arriving on any page).
        final hasPendingPostFight = ref.watch(postFightStatProvider) != null;

        final showGrowthHud =
            encounterStatus == EncounterStatus.idle &&
            (onAvatarHome || hasPendingPostFight);
        final growthHudOpen = ref.watch(growthHudOpenProvider);
        final settingsOpen = ref.watch(settingsOverlayOpenProvider);

        final wizardActive = ref.watch(
          challengeWizardProvider.select((s) => s.isActive),
        );
        final isNoaTutorialActive = ref.watch(
          noaTutorialProvider.select((s) => s.isActive),
        );
        final chatOverlayState = ref.watch(
          chatOverlayNotifierProvider.select((overlay) => overlay.state),
        );

        // Check if chat input should be shown (same logic as outer scope)
        final isLoggedIn = ref.watch(
          appStateManagerProvider.select((s) => s.isLoggedIn),
        );

        // Hide input when NOA modal layer is up (BT sheet, etc). Do NOT use
        // Navigator.canPop — OverlayPortal context often canPop while idle,
        // which permanently hid Search Friends.
        final hasModal = ref.watch(
          modalLayerProvider.select((m) => m.hasActiveModal),
        );

        // Any encounter owns the bottom bar (accept Y/N, combat, cinematics):
        // the overlay draws its own input once a prompt arms, so the shell
        // field stays hidden throughout.
        final encounterBlocksMapInput = encounterStatus != EncounterStatus.idle;
        // Same for an NPC talking: its reply field takes this place, so the
        // two never stack.
        final npcTalkActive = ref.watch(
          npcTalkProvider.select((t) => t.isActive),
        );

        final friendProfileOpen = ref.watch(
          mapMarkerUiProvider.select((s) => s.openProfile != null),
        );
        // Cinematic / hatch ceremony / consent / location gate / Halo coach —
        // blocking flows that do not own the input hide it entirely.
        // (Genesis questionnaire keeps it: HomeChatInput IS the answer input.)
        // Lifted on setup's "open Settings" steps so the Halo tile shows.
        final chatInputLocked = ref.watch(shellChatInputLockProvider);
        final showInput =
            isLoggedIn &&
            !isEditor &&
            !settingsOpen &&
            !hasModal &&
            !growthHudOpen &&
            !friendProfileOpen &&
            !encounterBlocksMapInput &&
            !npcTalkActive &&
            !chatInputLocked;

        return Stack(
          fit: StackFit.expand,
          children: [
            // Chat overlay: suppress on full-height editor screens
            if (!isEditor) const GlobalChatOverlay(),

            // Header right above the chat, so the transcript (Home) and the
            // chat over Mini Apps scroll *under* the logo and its buttons.
            // Everything below keeps its old place above the header. The
            // shell's coach-mark AbsorbPointer does not reach in here.
            if (showHeaders)
              ..._buildHeaderLayers(
                growthHudOpen: growthHudOpen,
                headerAction: ref.watch(headerActionSlotProvider),
                path: path,
                tapsBlocked:
                    ref.watch(
                      noaTutorialProvider.select((s) => s.isCoachMarkStep),
                    ) ||
                    ref.watch(
                      postTabWalkthroughProvider.select(
                        (s) => s.isTabCoachActive,
                      ),
                    ),
              ),

            // Unified interaction overlay: handles Genesis, PvE intro, PvP intro,
            // combat HUD, VS screen, and victory/defeat — all in one tree.
            if (!isEditor)
              UniversalInteractionOverlay(key: _universalOverlayKey),

            // Overlays waiting their turn (chip) + "Leave?" confirm. Above
            // the overlay, below the input; paints nothing when idle.
            if (!isEditor) const OverlayQueueLayer(),

            // Chat input: AFTER unified overlay (so bubbles scroll under it), but BEFORE settings (so settings is on top)
            if (showInput)
              Positioned(
                left: 12,
                right: 12,
                bottom:
                    MediaQuery.of(context).padding.bottom +
                    // Lifted so the oversized mic disc clears the home
                    // indicator and reads as floating above the bottom edge.
                    18.0 +
                    MediaQuery.of(context).viewInsets.bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Home carries its buttons in [HomeDock]; MiniApps has
                    // its 🏠 in the search bar ([HomeChatInput]).
                    KeyedSubtree(
                      key: ref.read(coachMarkKeysProvider).textInputKey,
                      child: Consumer(
                        builder: (context, ref, _) {
                          final wizardActive = ref.watch(
                            challengeWizardProvider.select((w) => w.isActive),
                          );
                          // Genesis, evolution and the name prompt answer in
                          // the text bar.
                          final showingQuestionnaire = ref.watch(
                            chatOverlayNotifierProvider.select(
                              (s) => s.showingQuestionnaire,
                            ),
                          );
                          final evolutionActive =
                              ref.watch(
                                evolutionNotifierProvider.select(
                                  (e) => e.isConversationActive,
                                ),
                              ) ||
                              ref.watch(
                                namePromptNotifierProvider.select(
                                  (p) => p.isConversationActive,
                                ),
                              );
                          return AnimatedBuilder(
                            animation: ref.read(pageControllerProvider),
                            builder: (context, _) {
                              final page = HeaderBrandConstants.pageValue(
                                ref.read(pageControllerProvider),
                              );
                              final nearest = page.round().clamp(
                                0,
                                HeaderBrandConstants.miniAppPageIndex,
                              );
                              final onHome =
                                  nearest == HeaderBrandConstants.homePageIndex;
                              // Home (Local and Global): ⏺️ · 👋 · 👾 🛠️ tiles, no
                              // text bar. The wizard draws its own card.
                              if (onHome &&
                                  !wizardActive &&
                                  !showingQuestionnaire &&
                                  !evolutionActive) {
                                return const HomeDock();
                              }
                              return HomeChatInput(
                                isProgramsMode:
                                    nearest ==
                                    HeaderBrandConstants.miniAppPageIndex,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

            // Friend profile above chat input (state: mapMarkerUiProvider.openProfile).
            if (!isEditor) const FriendProfileShellHost(),

            // Settings overlay (bounded between header and bottom nav); suppress on editor
            if (!isEditor && settingsOpen)
              const Positioned.fill(child: SettingsOverlayInTree()),

            // Avatar tap + tab swipe — disabled while Growth HUD is open so horizontal
            // gestures go to the carousel PageView, not [pageControllerProvider].
            // Must be in the overlay (not main tree) because Flutter always
            // hit-tests the Overlay before the main widget tree.
            //
            // Attributes hit target aligned to PersistentAvatarLayer home
            // planting (feet below center), shrunk to the character body so
            // empty map around the sprite does not open Attributes.
            //
            // Horizontal drags are forwarded to the PageController so tab
            // swipes on the avatar area keep working normally.
            //
            // Comprehensive guard: disabled whenever ANY modal/dialog/overlay is
            // active so it never interferes with permissions prompts, bluetooth
            // sheets, expanded notifications, or settings.
            // Attributes hit only while hero avatar box is visible; otherwise
            // it steals map multitouch (hatched users use native self pin).
            // Never under an NPC talk: it takes the avatar slot, so a tap
            // there must not open Attributes.
            if (showGrowthHud &&
                !npcTalkActive &&
                ref.watch(heroAvatarLayerVisibleProvider) &&
                ref.watch(mapHomeChromeProvider) &&
                !growthHudOpen &&
                !settingsOpen &&
                !hasModal &&
                !wizardActive &&
                !isNoaTutorialActive &&
                !tourFlowBlocksMapMarkerTaps(
                  ref.watch(postTabWalkthroughProvider.select((s) => s.flow)),
                ) &&
                !ref.watch(locationGateProvider.select((s) => s.blocksApp)) &&
                chatOverlayState != ChatOverlayState.expanded &&
                chatOverlayState != ChatOverlayState.transitioning &&
                !ref.watch(modalLayerProvider).hasActiveModal &&
                !friendProfileOpen)
              Builder(
                builder: (context) {
                  // Anchor the hit target to the real avatar render box
                  // (coach-mark avatarKey). Layout-constant math is only the
                  // first-frame fallback before the avatar lays out.
                  final avatarRect = _avatarKeyGlobalRect(ref);
                  final double hitW;
                  final double hitH;
                  final double hitLeft;
                  final double hitTop;
                  if (avatarRect != null) {
                    hitW =
                        avatarRect.width *
                        AvatarMapLayoutConstants.attributesHitWidthFraction;
                    hitH =
                        avatarRect.height *
                        AvatarMapLayoutConstants.attributesHitHeightFraction;
                    hitLeft = avatarRect.left + (avatarRect.width - hitW) / 2;
                    hitTop = avatarRect.top + (avatarRect.height - hitH);
                  } else {
                    final media = MediaQuery.of(context).size;
                    final maxW = media.width;
                    final maxH = media.height;
                    const avatarSize = AvatarMapLayoutConstants.homeAvatarSize;
                    final feetY =
                        maxH / 2 + AvatarMapLayoutConstants.homeFeetBelowCenter;
                    final avatarLeft = (maxW - avatarSize) / 2;
                    final avatarTop = feetY - avatarSize;
                    hitW =
                        avatarSize *
                        AvatarMapLayoutConstants.attributesHitWidthFraction;
                    hitH =
                        avatarSize *
                        AvatarMapLayoutConstants.attributesHitHeightFraction;
                    hitLeft = avatarLeft + (avatarSize - hitW) / 2;
                    hitTop = avatarTop + (avatarSize - hitH);
                  }

                  // Attributes tap target while Local Talk-to-Noa chrome is on.
                  return Stack(
                    children: [
                      Positioned(
                        left: hitLeft,
                        top: hitTop,
                        width: hitW,
                        height: hitH,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            final nudge = ref.read(genesisHatchNudgeProvider);
                            if (nudge) {
                              ref
                                  .read(genesisHatchNudgeProvider.notifier)
                                  .hide();
                              unawaited(
                                ref
                                    .read(chatOverlayNotifierProvider.notifier)
                                    .startQueuedGenesisHatchIfReady(),
                              );
                              return;
                            }
                            ref.read(growthHudOpenProvider.notifier).toggle();
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),

            // Growth HUD carousel — top z-order while open (above avatar hit target).
            if (showGrowthHud) const GrowthHudCarouselOverlay(),

            // "+XP" celebration — above every overlay, below the modal portal.
            const XpBurstOverlay(),

            // Location gate must live in this OverlayPortal: Flutter hit-tests
            // Overlay before the main tree, so a main-stack blocker sat under
            // the chat bubble / avatar tap (which opened Attributes).
            if (_shouldShowLocationGate(path)) const LocationBlockerOverlay(),
            const PermissionConsentOverlayHost(),
          ],
        );
      },
      // Child is a zero-size anchor; deep link observers live in root body stack
      child: OverlayPortal(
        key: const Key('modal_overlay_portal'),
        controller: modalController,
        overlayChildBuilder: (context) {
          // Use Consumer to ensure proper Riverpod state tracking in overlay context
          return Consumer(
            builder: (context, ref, _) {
              final modalState = ref.watch(modalLayerProvider);
              _log.fine(
                'ModalOverlay: overlayChildBuilder called, hasActiveModal=${modalState.hasActiveModal}, activeModal=${modalState.activeModal}',
              );
              if (!modalState.hasActiveModal) {
                return const SizedBox.shrink();
              }

              late final Widget modalWidget;
              switch (modalState.activeModal!) {
                case ModalType.bluetooth:
                  modalWidget = const BluetoothStatusModal();
                  break;
                case ModalType.permissions:
                  // Custom permission UI removed — OS dialogs only.
                  modalWidget = const SizedBox.shrink();
                  break;
                case ModalType.error:
                  modalWidget = Center(
                    child: Text(modalState.data['message'] ?? 'Error'),
                  );
                  break;
                case ModalType.loading:
                  modalWidget = const Center(
                    child: CircularProgressIndicator(),
                  );
                  break;
              }

              return SizedBox(
                width: double.infinity,
                height: double.infinity,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: modalState.dismissible
                            ? () => ref.read(modalLayerProvider.notifier).hide()
                            : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          curve: Curves.easeOut,
                          color: modalState.activeModal == ModalType.bluetooth
                              ? Colors.black.withValues(alpha: 0.26)
                              : Colors.black.withValues(alpha: 0.54),
                        ),
                      ),
                    ),
                    modalWidget,
                  ],
                ),
              );
            },
          );
        },
        // Zero-size anchor widget for the modal portal
        child: const SizedBox.shrink(),
      ),
    );
  }
}
