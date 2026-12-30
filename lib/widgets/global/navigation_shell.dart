import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/avatar/post_fight_stat_provider.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/features/avatar/widgets/avatar_event_callout_layer.dart';
import 'package:noa/features/avatar/widgets/growth_hud_carousel_overlay.dart';
import 'package:noa/features/avatar/widgets/persistent_avatar_layer.dart';
import 'package:noa/features/avatar/widgets/xp_burst_overlay.dart';
import 'package:noa/features/bluetooth/bluetooth_status_modal.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/chat/overlay/global_chat_overlay.dart';
// Settings overlay now presented as a root-level route; no direct import here.
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/game_open_state_sync.dart';
import 'package:noa/features/game/providers/pvp_realtime_bridge.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/features/home/widgets/home_chat_input.dart';
import 'package:noa/features/messaging/providers/messaging_session_host.dart';
import 'package:noa/features/navigation/providers/bottom_nav_bounds_provider.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/features/navigation/providers/shell_interaction_lock_provider.dart';
import 'package:noa/features/notifications/providers/notifications_session_host.dart';
import 'package:noa/features/notifications/services/fcm_service.dart';
import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/gates/onboarding_overlay_policy.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/coach_target_action_request_provider.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/genesis_hatch_nudge_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/services/home_coach_mark_service.dart';
import 'package:noa/features/onboarding/widgets/characters_coach_host.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/onboarding/widgets/location_blocker_overlay.dart';
import 'package:noa/features/onboarding/widgets/tab_walkthrough_host.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/modal_layer_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/overlay/providers/overlay_controllers_provider.dart';
import 'package:noa/features/overlay/providers/overlay_layer_provider.dart';
import 'package:noa/features/overlay/widgets/shared/interactive_avatar_display.dart';
import 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/permissions/widgets/permission_consent_overlay_host.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/tune/overlay/settings_overlay_in_tree.dart';
// No need for RouterConfig import here.
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/utils/overlay_map_marker_gate.dart';
import 'package:noa/features/world/widgets/friend_profile_shell_host.dart';
import 'package:noa/features/world/ui/pages/world_page.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/location_update_coordinator.dart';
import 'package:noa/widgets/global/app_background.dart';
import 'package:noa/widgets/global/header_action_button.dart';
import 'package:noa/widgets/global/header_action_slot.dart';
import 'package:noa/widgets/global/home_dock.dart';
import 'package:noa/widgets/global/home_halo_tile.dart';
import 'package:noa/widgets/global/header_system.dart';
import 'package:noa/widgets/global/overlay_queue_layer.dart';
import 'package:noa/widgets/global_page_header.dart';
import 'package:noa/widgets/layout/page_layout_builder.dart';

part 'navigation_shell_genesis.dart';
part 'navigation_shell_coach.dart';
part 'navigation_shell_startup.dart';
part 'navigation_shell_header.dart';
part 'navigation_shell_overlays.dart';
part 'navigation_shell_layout.dart';

final _log = Logger('NavigationShell');

/// A shell widget that provides consistent navigation context across the app.
///
/// App shell: Home (map Local/Global) | MiniApps swipe tabs, headers, and overlays.
///
/// Key features:
/// - Wraps page content while preserving navigation context
/// - No bottom tab bar — horizontal PageView + header brand
/// - Map stays under Home; overlays (chat, combat, Genesis, settings) stack above
class NavigationShell extends ConsumerStatefulWidget {
  /// The main content to display in the body of the shell
  final Widget child;

  /// Whether to show the bottom navigation bar
  /// If null, will be determined automatically based on app state
  final bool? showBottomNavigation;

  /// Whether to show the global headers (status and page headers)
  /// If null, will be determined automatically based on app state
  final bool? showHeaders;

  /// Whether to show the background
  /// If null, will be determined automatically based on app state
  final bool? showBackground;

  /// Custom bottom navigation widget to use instead of the default
  final Widget? customBottomNavigation;

  /// Whether to wrap the child in a SafeArea
  final bool useSafeArea;

  /// Custom background widget to use instead of the default
  final Widget? customBackground;

  /// Optional handler when the current navigation item is tapped again
  final ValueChanged<int>? onCurrentIndexTap;

  /// Whether this shell should use the global overlay system
  /// Set to false for minimal shells to avoid controller conflicts
  final bool useOverlays;

  const NavigationShell({
    required this.child,
    this.showBottomNavigation,
    this.showHeaders,
    this.showBackground,
    this.customBottomNavigation,
    this.useSafeArea = true,
    this.customBackground,
    this.onCurrentIndexTap,
    this.useOverlays = true,
    super.key,
  });

  /// Creates a navigation shell with no bottom navigation
  static NavigationShell withoutNavigation({
    required Widget child,
    bool? showHeaders,
    bool? showBackground,
    bool useSafeArea = true,
    Widget? customBackground,
    ValueChanged<int>? onCurrentIndexTap,
  }) {
    return NavigationShell(
      showBottomNavigation: false,
      showHeaders: showHeaders,
      showBackground: showBackground,
      useSafeArea: useSafeArea,
      customBackground: customBackground,
      onCurrentIndexTap: onCurrentIndexTap,
      child: child,
    );
  }

  /// Creates a navigation shell with custom navigation
  static NavigationShell withCustomNavigation({
    required Widget child,
    required Widget customBottomNavigation,
    bool? showHeaders,
    bool? showBackground,
    bool useSafeArea = true,
    Widget? customBackground,
    ValueChanged<int>? onCurrentIndexTap,
  }) {
    return NavigationShell(
      customBottomNavigation: customBottomNavigation,
      showHeaders: showHeaders,
      showBackground: showBackground,
      useSafeArea: useSafeArea,
      customBackground: customBackground,
      onCurrentIndexTap: onCurrentIndexTap,
      child: child,
    );
  }

  /// Creates a minimal navigation shell (no headers, background, or navigation)
  static NavigationShell minimal({
    required Widget child,
    bool useSafeArea = true,
    ValueChanged<int>? onCurrentIndexTap,
  }) {
    return NavigationShell(
      showBottomNavigation: false,
      showHeaders: false,
      showBackground: false,
      useSafeArea: useSafeArea,
      onCurrentIndexTap: onCurrentIndexTap,
      useOverlays: false, // Don't use overlays in minimal shell
      child: child,
    );
  }

  @override
  ConsumerState<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends ConsumerState<NavigationShell> {
  // Guard so the foreground service is only started once per widget lifetime,
  // not on every build() call.
  bool _foregroundServiceStarted = false;

  /// The one [UniversalInteractionOverlay] instance.
  final GlobalKey _universalOverlayKey = GlobalKey();
  bool _genesisAutostartInFlight = false;
  bool _hatchAutostartInFlight = false;
  Timer? _hatchRetryTimer;
  NoaTutorialStep? _lastHaloCoachStepShown;
  bool _haloScanCoachShown = false;
  bool _haloEnrollCoachShown = false;
  bool _haloCloseCoachShown = false;
  bool _phoneStartCoachShown = false;
  bool _downloadCloseHintShown = false;
  bool _modelDownloadWaitCoachShown = false;
  bool _visionDownloadWaitCoachShown = false;
  bool _visionDownloadWaitCoachSkipped = false;
  bool _connectInAppLogoCoachShown = false;
  int _haloScanCoachAttempts = 0;

  /// Permission consent sheet: evaluate once per login session until completed.
  String? _permissionConsentEvaluatedForUid;
  @override
  void initState() {
    super.initState();
    // Defer session hosts until after home first paint (2 frames).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref.read(notificationsSessionHostProvider);
        ref.read(messagingSessionHostProvider);
        // Reacts to inbox + FCM challenge notifications for in-combat PvP.
        ref.read(pvpRealtimeBridgeProvider);
        // What is open (PvP, friend requests) on login / reconnect / resume.
        ref.read(gameOpenStateSyncProvider);
      });
    });

    // Hydration can finish before the first frame; subscribe immediately and also
    // prime once post-frame so we never skip activate().
    ref.listenManual(noaTutorialProvider, (previous, next) {
      _tryActivateNoaTutorialIfNeeded();
      _maybeStartAndroidForegroundService();
      _schedulePermissionConsentSheetIfEligible();
    });

    ref.listenManual(appStateManagerProvider, (previous, next) {
      final uid = next.userId;
      if (!next.isLoggedIn || uid == null || uid.isEmpty) {
        _permissionConsentEvaluatedForUid = null;
      }
      _maybeStartAndroidForegroundService();
      _schedulePermissionConsentSheetIfEligible();
    });

    ref.listenManual(permissionConsentNotifierProvider, (previous, next) {
      _tryActivateNoaTutorialIfNeeded();
      _maybeStartQueuedGenesisHatchIfReady();
      _maybeStartPostGenesisTourIfReady();
      _maybeStartAttributesTourIfReady();
      if (previous?.sheetCompleted != true && next.sheetCompleted) {
        _maybeSyncNotificationPermissionIfEligible();
      }
    });

    // Last Genesis question answered: the notification prompt can show now.
    ref.listenManual<bool>(
      chatOverlayNotifierProvider.select(
        (c) =>
            c.v3State == GenesisV3State.readyToHatch ||
            c.v3State == GenesisV3State.hatched ||
            c.v3CurrentStep >= GenesisV3Steps.lastStoryStep,
      ),
      (previous, next) {
        if (next && previous != true) {
          _maybeSyncNotificationPermissionIfEligible();
        }
      },
    );

    // After location unlock, retry deferred FGS (no post-login OS permission rain).
    ref.listenManual(locationGateProvider, (previous, next) {
      if (next.status != LocationGateStatus.granted) {
        return;
      }
      _maybeStartAndroidForegroundService();
    });

    ref.listenManual(bluetoothControllerProvider, (previous, next) {
      final wasConnected =
          previous?.connectionState == BluetoothConnectionState.connected;
      final isConnected =
          next.connectionState == BluetoothConnectionState.connected &&
          next.connectedDevice != null;
      if (wasConnected && !isConnected) {
        _foregroundServiceStarted = false;
      }
      if (isConnected) {
        _maybeStartAndroidForegroundService();
      }
    });

    ref.listenManual(profileProvider, (previous, next) {
      if (next.hasValue && next.value != null) {
        _tryActivateNoaTutorialIfNeeded();
        _maybeStartQueuedGenesisHatchIfReady();
        _maybeStartPostGenesisTourIfReady();
        _maybeStartAttributesTourIfReady();
        _maybeSyncNotificationPermissionIfEligible();
      }
    });

    ref.listenManual(
      chatOverlayNotifierProvider.select(
        (s) =>
            '${s.showingQuestionnaire}:${s.pendingGenesisCheck}:'
            '${s.v3State.name}:${s.genesisHatchRevealPending}:'
            '${s.v3CurrentStep}:${s.genesisHatchMeetPrompt ?? ''}:'
            '${s.cinematicText ?? ''}',
      ),
      (previous, next) {
        _tryActivateNoaTutorialIfNeeded();
        _maybeStartQueuedGenesisHatchIfReady();
        _maybeStartPostGenesisTourIfReady();
        _maybeStartAttributesTourIfReady();
      },
    );

    // The close-Settings spotlight also needs the journey on closeSettings.
    // After enroll the tutorial step can move first; show it once the journey
    // catches up, or the user is never told how to close Settings.
    ref.listenManual(onboardingJourneyProvider.select((j) => j.step), (
      previous,
      next,
    ) {
      if (next == OnboardingJourneyStep.closeSettings) {
        _handleHaloCoachStep(ref.read(noaTutorialProvider));
      }
    });

    // Start Voice tapped on a fresh install: the room sits in preparing while
    // the models download. Say how to close Settings so the tester does not
    // wait in there for minutes.
    ref.listenManual(liveKitRoomStatusProvider, (previous, next) {
      if (next == RoomConnectionStatus.preparing ||
          next == RoomConnectionStatus.connecting) {
        _maybeShowDownloadCloseHint();
      }
    });

    ref.listenManual(noaTutorialProvider, (previous, next) {
      if (previous?.currentStep != next.currentStep) {
        _lastHaloCoachStepShown = null;
        _haloScanCoachShown = false;
        _haloEnrollCoachShown = false;
        _haloCloseCoachShown = false;
        _phoneStartCoachShown = false;
        _haloScanCoachAttempts = 0;
      }
      _handleHaloCoachStep(next);
      _maybeShowConnectInAppLogoCoach(next);
      _maybeStartPostGenesisTourIfReady();
      _maybeStartAttributesTourIfReady();
      if (previous?.isActive == true && !next.isActive) {
        _maybeStartQueuedGenesisHatchIfReady();
        _maybeStartPostGenesisTourIfReady();
      }
    });

    ref.listenManual(settingsOverlayOpenProvider, (previous, next) {
      if (!next) {
        HomeCoachMarkService.dismissActiveCoach();
        _haloScanCoachShown = false;
        _haloEnrollCoachShown = false;
        _haloCloseCoachShown = false;
        _phoneStartCoachShown = false;
        _downloadCloseHintShown = false;
        ref.read(noaTutorialProvider.notifier).onHaloSettingsClosed();
        // Setup's last lesson closes Settings — Genesis starts right after.
        _maybeAutostartGenesisQuestionnaire();
        _maybeStartPostGenesisTourIfReady();
        _maybeStartAttributesTourIfReady();
        _maybeStartQueuedGenesisHatchIfReady();
        return;
      }
      // Drop any logo/bubble coach before the sheet animates so focus cannot
      // stick to a stale rect while the Scan button moves.
      HomeCoachMarkService.dismissActiveCoach();
      _maybeShowHaloScanCoach();
      // Same shown-flags as [_handleHaloCoachStep] — both paths can fire in
      // one frame and stack two spotlights (two taps to clear).
      if (ref.read(noaTutorialProvider).currentStep ==
              NoaTutorialStep.phoneStartSession &&
          !_phoneStartCoachShown) {
        _phoneStartCoachShown = true;
        unawaited(_showPhoneStartSessionCoach());
      }
      if (ref.read(noaTutorialProvider).currentStep ==
              NoaTutorialStep.haloSpeakerEnroll &&
          !_haloEnrollCoachShown) {
        _haloEnrollCoachShown = true;
        unawaited(_showHaloSpeakerEnrollCoach());
      }
    });

    // First-run guide owns the home bubble while the avatar hatches; hatch +
    // naming wait for it, and the page tour follows naming.
    ref.listenManual(firstRunGuideProvider.select((g) => g.step), (
      previous,
      next,
    ) {
      _maybeStartQueuedGenesisHatchIfReady();
      _maybeStartPostGenesisTourIfReady();
      // Attributes follows naming (guide → meetNpc).
      _maybeStartAttributesTourIfReady();
    });

    ref.listenManual(speakerEnrollmentSettledProvider, (previous, next) {
      if (next) {
        ref.read(noaTutorialProvider.notifier).onSpeakerEnrollmentSettled();
      }
    });

    ref.listenManual(bluetoothStatusProvider.select((s) => s.displayState), (
      previous,
      next,
    ) {
      if (next == ModalDisplayState.speakerEnrollment) {
        _handleHaloCoachStep(ref.read(noaTutorialProvider));
      }
    });

    ref.listenManual(postTabWalkthroughProvider, (previous, next) {
      if (previous?.isProductTourDone != true && next.isProductTourDone) {
        _maybeStartQueuedGenesisHatchIfReady();
      }
      // Page tour done — the Genesis intro is next (Halo / phone setup
      // follows Q4). Attributes waits for the named avatar.
      if (previous?.isPreHatchTourComplete != true &&
          next.isPreHatchTourComplete) {
        Future<void>.delayed(kTourUiSettle, _tryActivateNoaTutorialIfNeeded);
      }
      _maybeStartPostGenesisTourIfReady();
      _maybeStartAttributesTourIfReady();
    });

    ref.listenManual(mapHomeSurfaceActiveProvider, (previous, next) {
      if (next) {
        _maybeStartPostGenesisTourIfReady();
        _maybeStartAttributesTourIfReady();
      }
    });

    ref.listenManual(locationGateProvider, (previous, next) {
      if (previous?.isGranted != true && next.isGranted) {
        _maybeStartPostGenesisTourIfReady();
        _maybeStartQueuedGenesisHatchIfReady();
      } else if (previous?.isAnswered != true && next.isAnswered) {
        // "Not now": the tour no longer waits on location.
        _maybeStartPostGenesisTourIfReady();
      }
    });

    // If Genesis has actually started, finish the tutorial step automatically.
    // This prevents post-tab walkthrough invites from getting stuck waiting for
    // a manual bubble tap after the flow already entered Genesis.
    ref.listenManual(
      chatOverlayNotifierProvider.select((d) => d.showingQuestionnaire),
      (previous, next) {
        if (!mounted || previous == next || !next) {
          return;
        }
        final tutorial = ref.read(noaTutorialProvider);
        if (tutorial.isActive &&
            tutorial.currentStep == NoaTutorialStep.genesis) {
          ref.read(noaTutorialProvider.notifier).forceAdvance();
        }
      },
    );

    // We used to render a bottom nav and track its bounds. Since we want the
    // bottom area to stay clean (so the NOA input can sit flush), clear any
    // previously-measured nav bounds once on boot.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(bottomNavRectProvider.notifier).clear();
      ref.read(pageBoundsProvider.notifier).setNavBounds(null);

      // Location coordinator after an extra frame so first home paint stays light.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref.read(locationUpdateCoordinatorProvider);
      });

      _tryActivateNoaTutorialIfNeeded();
      _maybeStartAndroidForegroundService();
      _schedulePermissionConsentSheetIfEligible();
      _maybeSyncNotificationPermissionIfEligible();

      // ── BLE listener for tutorial auto-advance ──────────────────────────
      // Deferred so FlutterBluePlus is not touched during the first frame.
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        if (!mounted) {
          return;
        }
        ref.listenManual(bluetoothControllerProvider, (previous, next) {
          final tutorialState = ref.read(noaTutorialProvider);
          if (!tutorialState.isActive) {
            return;
          }
          final step = tutorialState.currentStep;
          if (step != NoaTutorialStep.scanConnect &&
              step != NoaTutorialStep.connectionCheck &&
              step != NoaTutorialStep.haloSpeakerEnroll) {
            return;
          }

          final prevConn = previous?.connectionState;
          final connectionState = next.connectionState;
          final connTransitioned =
              previous == null || prevConn != connectionState;

          final tutorialNotifier = ref.read(noaTutorialProvider.notifier);

          // Mid-enroll BLE drop: rewind to Scan (never a silent stall).
          if (step == NoaTutorialStep.haloSpeakerEnroll) {
            final dropped =
                connectionState == BluetoothConnectionState.disconnected ||
                connectionState == BluetoothConnectionState.offline ||
                connectionState == BluetoothConnectionState.error ||
                connectionState == BluetoothConnectionState.deviceReset;
            if (connTransitioned && dropped) {
              tutorialNotifier.onEnrollDisconnected();
            }
            return;
          }

          switch (connectionState) {
            case BluetoothConnectionState.offline:
              if (!connTransitioned) {
                break;
              }
              final adapterOn =
                  fbp.FlutterBluePlus.adapterStateNow ==
                  fbp.BluetoothAdapterState.on;
              tutorialNotifier.updateBleMessage(
                adapterOn
                    ? 'Bluetooth is on. Wake your Halo (tap the side button), keep it close, then tap Scan for Devices.'
                    : "Turn on Bluetooth in your phone's settings first.",
              );
            case BluetoothConnectionState.scanning:
              if (!connTransitioned) {
                break;
              }
              tutorialNotifier.updateBleMessage('Looking for your Halo…');
            case BluetoothConnectionState.connecting:
            case BluetoothConnectionState.checking:
              final enteringSetup =
                  connTransitioned &&
                  !(prevConn == BluetoothConnectionState.connecting &&
                      connectionState == BluetoothConnectionState.checking);
              if (!enteringSetup) {
                break;
              }
              tutorialNotifier.updateBleMessage('Found it! Connecting now…');
            case BluetoothConnectionState.uploading:
              if (!connTransitioned) {
                break;
              }
              tutorialNotifier.updateBleMessage(
                'Transferring software to your Halo… keep this screen open. '
                'This usually takes less than a minute.',
              );
            case BluetoothConnectionState.connected:
              if (next.uploadProgress > 0 && next.uploadProgress < 1.0) {
                break;
              }
              if (!connTransitioned) {
                break;
              }
              tutorialNotifier.onConnectionSucceeded();
            case BluetoothConnectionState.error:
            case BluetoothConnectionState.deviceReset:
              if (!connTransitioned) {
                break;
              }
              tutorialNotifier.onConnectionFailed(
                branch: TutorialBranchKind.connectionPairingFailed,
              );
            case BluetoothConnectionState.disconnected:
              if (!connTransitioned) {
                break;
              }
              if (prevConn == BluetoothConnectionState.scanning &&
                  next.discoveredDevices.isEmpty) {
                tutorialNotifier.onConnectionFailed(
                  branch: TutorialBranchKind.connectionNotFound,
                );
                break;
              }
              tutorialNotifier.updateBleMessage(
                'Now tap Connect or Scan for Devices',
              );
            default:
              break;
          }
        });
      });
    });
  }

  @override
  void dispose() {
    _hatchRetryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(growthHudOpenProvider, (previous, next) {
      if (previous == true && next == false) {
        void restoreBounds() {
          if (!mounted) {
            return;
          }
          ref
              .read(pageBoundsProvider.notifier)
              .restoreDefaultHeaderRect(context);
        }

        WidgetsBinding.instance.addPostFrameCallback((_) => restoreBounds());
        Future<void>.delayed(const Duration(milliseconds: 360), restoreBounds);
      }
    });

    final path = GoRouterState.of(context).uri.path;

    // Determine visibility based on app state
    final shouldShowHeaders = _shouldShowHeaders();
    final headerAction = ref.watch(headerActionSlotProvider);
    final encounterStatus = ref.watch(
      encounterControllerProvider.select((s) => s.status),
    );
    final settingsOpen = ref.watch(settingsOverlayOpenProvider);
    final encounterActive = encounterStatus != EncounterStatus.idle;
    final shouldShowAvatarLayer = _shouldShowAvatar(path);
    final shouldShowEncounterVisuals = _shouldShowEncounterVisuals(path);
    final showEncounterLayer =
        shouldShowEncounterVisuals &&
        encounterStatus != EncounterStatus.idle &&
        encounterStatus != EncounterStatus.introPrompt;

    // Logic for chat input visibility
    final onAvatarHome =
        (path == RouteConstants.avatar || path.startsWith(RouteConstants.home));
    final onPrograms =
        path.startsWith(RouteConstants.tools) &&
        !path.startsWith(RouteConstants.programEditorPrefix);
    final showChatInput =
        (onAvatarHome || onPrograms) && !encounterActive && !settingsOpen;

    // Encounter full-screen mode: hide nav + notification stack UI and ensure
    // no layout continues reserving space for the last-measured bottom nav bounds.
    if (encounterActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        // Guard each write: skip when already in desired state to avoid
        if (ref.read(bottomNavRectProvider) != null) {
          ref.read(bottomNavRectProvider.notifier).clear();
        }
        final bounds = ref.read(pageBoundsProvider);
        if (bounds.navBounds != null) {
          ref.read(pageBoundsProvider.notifier).setNavBounds(null);
        }
      });
    }

    // Encounter on MiniApps → return to Home (`/avatar`) so overlays sit on the map.
    if (encounterStatus != EncounterStatus.idle &&
        !_shouldShowEncounterVisuals(path) &&
        !_isAuthOrOnboardingRoute(path)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = GoRouterState.of(context).uri.path;
        if (_shouldShowEncounterVisuals(current) ||
            _isAuthOrOnboardingRoute(current)) {
          return;
        }
        context.go(RouteConstants.avatar);
      });
    }

    // Root stack layering (bottom -> top):
    // 1) Background
    // 2) Avatar background (click-through)
    // 3) Bounded page content
    // 4) Avatar foreground (interactive)
    // 4) Global overlays (chat, settings, modals) — an OverlayPortal, so they
    //    paint in the root Overlay above this whole Stack, not at this index
    // 5) Header (NOA logo) — drawn inside that portal, right above the chat
    //
    // Note: while swiping between tabs, GoRouter's path doesn't update until the
    // PageView settles. We use the PageController's live `page` value so the
    // avatar can immediately shift from foreground → background, avoiding a
    // brief "avatar in front" flash on Tools.
    final tabPageController = ref.read(pageControllerProvider);
    final growthHudOpen = ref.watch(growthHudOpenProvider);
    // Side-effect: close Attributes when encounter/wizard/genesis locks the shell.
    ref.watch(growthHudCloseOnShellLockProvider);
    // Attributes is drawn on Home only (or with a post-fight card). Still
    // "open" on Mini Apps, it hides the header and locks the tab swipe with
    // nothing on screen to close it — so landing there closes it.
    if (growthHudOpen &&
        path.startsWith(RouteConstants.tools) &&
        ref.watch(postFightStatProvider) == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(growthHudOpenProvider.notifier).close();
        }
      });
    }
    final isNoaTutorialActive = ref.watch(
      noaTutorialProvider.select((s) => s.isActive),
    );
    final shellInteractionLocked = ref.watch(shellInteractionLockProvider);
    final Widget bodyWidget = Stack(
      fit: StackFit.expand,
      children: [
        // 1) Global background
        Positioned.fill(child: _buildBackground()),

        // 3) Bounded page content
        PageLayoutBuilder(
          builder: (context, layout, overlayHeight) {
            return _buildContentStackWithLayout(
              shouldShowHeaders,
              layout,
              overlayHeight,
              showChatInput,
            );
          },
        ),

        // Shared full-bleed map above page content (World/Home gestures),
        // fades out over MiniApps; chat/header stay above this layer.
        // Positioned.fill must be a direct Stack child (not inside AnimatedBuilder)
        // or MapLibre gets 0x0 constraints and never creates.
        if (_shouldShowSharedMap(path))
          Positioned.fill(
            child: AnimatedBuilder(
              animation: tabPageController,
              builder: (context, child) {
                final page = HeaderBrandConstants.pageValue(tabPageController);
                final mapOpacity = HeaderBrandConstants.sharedMapOpacity(page);
                // Drive Local compass gate from the same opacity used for map
                // visibility — WorldPage alone could miss the first tick.
                final surfaceActive = mapOpacity > 0.5;
                final compassSurface = ref.read(mapHomeSurfaceActiveProvider);
                if (compassSurface != surfaceActive) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!context.mounted) {
                      return;
                    }
                    ref
                        .read(mapHomeSurfaceActiveProvider.notifier)
                        .setActive(surfaceActive);
                  });
                }
                // Keep a STABLE wrapper tree always (Opacity → Offstage → map).
                // Swapping Opacity in/out remounts MapLibre (destroy + recreate).
                //
                // IgnorePointer only once MiniApp is nearly settled. Cutting
                // pointers at 1.45 aborted Home→LAB swipes because the map
                // Listener (not PageView) owns the finger for tab drags.
                final fadeOpacity = mapOpacity <= 0.01
                    ? 0.0
                    : (mapOpacity >= 0.999 ? 1.0 : mapOpacity);
                return IgnorePointer(
                  ignoring: shellInteractionLocked || page >= 1.95,
                  child: Opacity(
                    opacity: fadeOpacity,
                    child: Offstage(offstage: mapOpacity <= 0.01, child: child),
                  ),
                );
              },
              child: const WorldPage(key: ValueKey('shared_world_map')),
            ),
          ),

        // 2) Avatar — single persistent instance on Home | MiniApp.
        // Never unmounted so it never rebuilds on swipe. IgnorePointer
        // is toggled via AnimatedBuilder but the widget tree stays alive.
        if (shouldShowAvatarLayer)
          AnimatedBuilder(
            animation: tabPageController,
            builder: (context, child) {
              if (showEncounterLayer) {
                return const InteractiveAvatarDisplay();
              }

              final page = HeaderBrandConstants.pageValue(tabPageController);
              // Zoom watches scoped to this Consumer — must not rebuild the
              // whole shell on every pinch. Chrome is not used for avatar layout.
              return Consumer(
                child: child,
                builder: (context, ref, child) {
                  // Friend profile card owns the screen — hide hero/self sprite
                  // so it does not sit on top of another user's detail card.
                  final friendProfileOpen = ref.watch(
                    mapMarkerUiProvider.select((s) => s.openProfile != null),
                  );
                  // Hide PersistentAvatar when native self pin is painted
                  // (Local + Global feet-on-GPS SymbolLayer).
                  final globalSelfPinReady = ref.watch(
                    globalSelfPinReadyProvider,
                  );
                  final pinSelfOnMap = ref.watch(mapPinSelfOnMapProvider);
                  final exposeHatched = ref.watch(
                    exposeHatchedAvatarBytesProvider,
                  );
                  final zoom = ref.watch(mapZoomLevelNotifierProvider);
                  final heroVisible = ref.watch(heroAvatarLayerVisibleProvider);
                  final hatchingLocksHero = ref
                      .watch(hatchingStateProvider)
                      .locksHeroLayout;
                  final nativeOwnsSelf =
                      (exposeHatched && (pinSelfOnMap || globalSelfPinReady)) ||
                      zoom == MapZoomLevel.global;
                  var avatarOpacity = HeaderBrandConstants.sharedMapOpacity(
                    page,
                  );
                  // Hatch blast lives on PersistentAvatarLayer — never hide it
                  // behind a native self pin or Global pin swap.
                  if (!hatchingLocksHero && (nativeOwnsSelf || !heroVisible)) {
                    avatarOpacity = 0.0;
                  }
                  if (friendProfileOpen) {
                    avatarOpacity = 0.0;
                  }
                  // An NPC interaction is the two of them and nothing else.
                  // The map stays, every other pin is already gone
                  // (OverlayMapMarkerGate), and the encounter draws both
                  // avatars itself — so the hero layer goes too.
                  if (ref.watch(appOverlayManagerProvider) &&
                      OverlayMapMarkerGate.hideSelfFor(
                        ref.watch(activeOverlayKindProvider),
                        talkHasPortrait: ref.watch(npcTalkHasPortraitProvider),
                      )) {
                    avatarOpacity = 0.0;
                  }
                  final isOnAvatarTab =
                      avatarOpacity > 0.9 &&
                      (page - HeaderBrandConstants.homePageIndex).abs() < 0.02;
                  // Click-through when native self pin owns the taps.
                  final ignoreAvatarPointer =
                      !isOnAvatarTab ||
                      isNoaTutorialActive ||
                      nativeOwnsSelf ||
                      !heroVisible ||
                      tourFlowBlocksMapMarkerTaps(
                        ref.read(postTabWalkthroughProvider).flow,
                      );

                  return Positioned.fill(
                    child: Visibility(
                      visible: avatarOpacity > 0.01,
                      maintainState: true,
                      maintainAnimation: true,
                      child: Opacity(
                        opacity: avatarOpacity,
                        child: IgnorePointer(
                          ignoring: ignoreAvatarPointer,
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
            child: const PersistentAvatarLayer(),
          ),

        // Callout over the hero avatar: evolution, … (one event opens
        // directly, two or more open the centre picker).
        if (_shouldShowSharedMap(path)) const AvatarEventCalloutLayer(),

        // Pending overlay deep link: open settings once for matching path
        Consumer(
          builder: (context, ref, _) {
            final path = GoRouterState.of(context).uri.path;
            final pending = ref.watch(pendingOverlaySignalProvider);
            final open = ref.watch(settingsOverlayOpenProvider);
            if (pending != null && pending.path == path && !open) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) {
                  return;
                }
                ref.read(pendingOverlaySignalProvider.notifier).clear();
                ref.read(settingsOverlayOpenProvider.notifier).open();
              });
            }
            return const SizedBox.shrink();
          },
        ),

        // 4) Global overlays as separate root-level portals (above content)
        if (widget.useOverlays) _buildRootOverlays(),

        // 5) Header — only without the root portal. With it, the header is
        // drawn inside the portal (see `_buildHeaderLayers`), because the
        // portal paints above this whole Stack no matter where it sits here.
        if (shouldShowHeaders && !widget.useOverlays)
          ..._buildHeaderLayers(
            growthHudOpen: growthHudOpen,
            headerAction: headerAction,
            path: path,
          ),
      ],
    );
    final isCoachMarkActive = ref.watch(
      noaTutorialProvider.select((s) => s.isCoachMarkStep),
    );
    final tabWalkthroughAbsorb = ref.watch(
      postTabWalkthroughProvider.select((s) => s.isTabCoachActive),
    );
    return GestureDetector(
      // onTapDown fires on pointer-DOWN before gesture arena resolution, so it
      // always fires even when a child widget (bubble, avatar, map) wins the tap.
      behavior: HitTestBehavior.translucent,
      onTapDown: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      // Block all taps on the page during the coach mark walkthrough.
      // The coach mark overlay lives in the Overlay stack above this,
      // so its own taps (advance / skip) still work.
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        resizeToAvoidBottomInset: false,
        body: AbsorbPointer(
          absorbing: isCoachMarkActive || tabWalkthroughAbsorb,
          child: Stack(
            fit: StackFit.expand,
            children: [
              bodyWidget,
              const TabWalkthroughHost(),
              const CharactersCoachHost(),
            ],
          ),
        ),
        // Intentionally no bottomNavigationBar: the global chat input should be
        // able to sit at the very bottom without any reserved space or visuals.
        bottomNavigationBar: null,
      ),
    );
  }

  // Bottom inset now computed by PageLayout.overlayBottom
}

// Note: global status header removed from top-level; status/connection UI is
// now inline on Settings via BluetoothInlinePanel.
