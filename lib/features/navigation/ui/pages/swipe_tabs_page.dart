import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/utils/shell_tab_navigation.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/home/ui/pages/retro_home_page.dart';
import 'package:noa/features/navigation/play_media_listener.dart';
import 'package:noa/features/navigation/providers/shell_interaction_lock_provider.dart';
import 'package:noa/features/programs/ui/pages/program_page.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';

final _log = Logger('SwipeTabsPage');

/// Swipeable shell: Home | MiniApps.
///
/// Shared map lives in [NavigationShell] under Home. MiniApps fades in as
/// the map fades out.
class SwipeTabsPage extends ConsumerStatefulWidget {
  const SwipeTabsPage({super.key});

  static const List<String> tabPaths = [
    RouteConstants.avatar,
    RouteConstants.tools,
  ];

  static int indexForLocation(String location) {
    if (location.startsWith(RouteConstants.tools)) {
      return HeaderBrandConstants.miniAppPageIndex;
    }
    // Home, avatar, legacy /world, and /home all land on Home.
    return HeaderBrandConstants.homePageIndex;
  }

  @override
  ConsumerState<SwipeTabsPage> createState() => _SwipeTabsPageState();
}

class _SwipeTabsPageState extends ConsumerState<SwipeTabsPage>
    with AutomaticKeepAliveClientMixin {
  int _currentIndex = HeaderBrandConstants.homePageIndex;
  bool _updatingFromRoute = false;
  bool _queriedProgram = false;
  late final PageController _controller;
  String? _previousLocation;
  int? _mapZone;

  /// True while Flutter is still building/layouting this frame.
  ///
  /// Riverpod forbids provider writes in that window (e.g. from
  /// [didChangeDependencies] → route tab sync). Defer with a post-frame
  /// callback instead.
  bool get _isInBuildPhase {
    final phase = SchedulerBinding.instance.schedulerPhase;
    return phase == SchedulerPhase.transientCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks ||
        phase == SchedulerPhase.persistentCallbacks;
  }

  void _runAfterBuild(VoidCallback action) {
    if (!_isInBuildPhase) {
      action();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      action();
    });
  }

  /// Home hosts the map at any zoom; Lab does not change zoom.
  /// Returning to Home resets framing to Home chrome when coming from Lab.
  void _syncMapForTab(int index, {bool settle = false}) {
    if (_isInBuildPhase) {
      _runAfterBuild(() => _syncMapForTab(index, settle: settle));
      return;
    }

    if (_mapZone == index) {
      return;
    }
    final wasLab = _mapZone == HeaderBrandConstants.miniAppPageIndex;
    _mapZone = index;
    if (index == HeaderBrandConstants.homePageIndex && (settle || wasLab)) {
      ref.read(mapZoomLevelNotifierProvider.notifier).enterHomeTab();
    }
  }

  void _goTabRoute(int index) {
    final targetPath = SwipeTabsPage.tabPaths[index];
    if (!GoRouterState.of(context).uri.toString().startsWith(targetPath)) {
      context.go(targetPath);
    }
  }

  void _collapseChatIfLeavingHome(int from, int to) {
    if (from != HeaderBrandConstants.homePageIndex ||
        to == HeaderBrandConstants.homePageIndex) {
      return;
    }
    final overlayState = ref.read(chatOverlayUiStateProvider);
    if (overlayState == ChatOverlayState.expanded ||
        overlayState == ChatOverlayState.transitioning) {
      ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();
    }
  }

  void _onDragPage(double page) {
    if (_updatingFromRoute) {
      return;
    }
    final zone = HeaderBrandConstants.mapZoneForPage(page);
    if (zone == HeaderBrandConstants.miniAppPageIndex) {
      return;
    }
    _syncMapForTab(zone);
  }

  /// Sets [_currentIndex]; rebuilds only when Home is entered or left, since
  /// the World-level swipe lock applies on Home alone.
  void _setCurrentIndex(int index) {
    final homeChanged =
        (_currentIndex == HeaderBrandConstants.homePageIndex) !=
        (index == HeaderBrandConstants.homePageIndex);
    _currentIndex = index;
    if (homeChanged && mounted) {
      setState(() {});
    }
  }

  void _onPageSettled(int index) {
    _collapseChatIfLeavingHome(_currentIndex, index);
    _setCurrentIndex(index);
    _syncMapForTab(index, settle: true);
    if (!_updatingFromRoute) {
      _goTabRoute(index);
    }
    _keepOverlayOnHome(ref.read(activeOverlayKindProvider));
  }

  /// Encounters, NPC talk (connections, circles, chapters, advice, shadows),
  /// the challenge wizard, evolution and Genesis are drawn over the map.
  /// One that opens while MiniApps is up (a read that finished after a
  /// swipe, a push), or MiniApps reached while one is open, would sit over
  /// the app grid with the tab swipe locked under it: go back to the map.
  void _keepOverlayOnHome(ActiveOverlayKind kind) {
    final drawnOnMap = switch (kind) {
      ActiveOverlayKind.none || ActiveOverlayKind.program => false,
      _ => true,
    };
    if (!drawnOnMap || _currentIndex == HeaderBrandConstants.homePageIndex) {
      return;
    }
    _runAfterBuild(() {
      // MiniApps itself only: an editor pushed over it keeps its screen
      // (the overlay is not drawn there).
      if (!isShellTabShown(ref.read, ShellTab.miniApps)) {
        return;
      }
      _log.info('$kind opened over MiniApps: back to the map');
      unawaited(ensureShellTab(ref.read, ShellTab.home));
    });
  }

  void _jumpToRouteTab(int index) {
    _syncMapForTab(index);
    if (index == _currentIndex || !_controller.hasClients) {
      return;
    }
    _updatingFromRoute = true;
    _setCurrentIndex(index);
    _controller.jumpToPage(index);
    _updatingFromRoute = false;
  }

  void _animateToRouteTab(int index) {
    _syncMapForTab(index);
    if (index == _currentIndex || !_controller.hasClients) {
      return;
    }
    setState(() {
      _updatingFromRoute = true;
      _currentIndex = index;
    });
    _controller
        .animateToPage(
          index,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        )
        .whenComplete(() {
          if (mounted) {
            setState(() => _updatingFromRoute = false);
          }
        });
  }

  @override
  void initState() {
    super.initState();
    _controller = ref.read(pageControllerProvider);
    _controller.addListener(_handlePageTick);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final idx = SwipeTabsPage.indexForLocation(
        GoRouterState.of(context).uri.toString(),
      );
      _jumpToRouteTab(idx);
    });
  }

  void _handlePageTick() {
    if (!_controller.hasClients) {
      return;
    }
    // Reading .page during layout asserts debugNeedsLayout / crashes release.
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handlePageTick();
        }
      });
      return;
    }
    final page = _controller.page;
    if (page == null) {
      return;
    }
    _onDragPage(page);
  }

  @override
  void dispose() {
    _controller.removeListener(_handlePageTick);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final uri = GoRouterState.of(context).uri;
    final programId = uri.queryParameters['programId'];
    final onTools = uri.path.startsWith(RouteConstants.tools);
    if (!_queriedProgram &&
        onTools &&
        programId != null &&
        programId.isNotEmpty) {
      _queriedProgram = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        context.push(RouteConstants.getProgramEditorRoute(programId));
      });
    }

    final currentLocation = uri.toString();
    if (_previousLocation != null &&
        _previousLocation != currentLocation &&
        !_updatingFromRoute) {
      // Always defer — didChangeDependencies can run while Riverpod still
      // considers the tree "building" even when schedulerPhase looks idle
      // (e.g. LayoutBuilder rebuild). Sync _runAfterBuild is not safe here.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _updatingFromRoute) {
          return;
        }
        final latest = GoRouterState.of(context).uri.toString();
        _animateToRouteTab(SwipeTabsPage.indexForLocation(latest));
        // Back on MiniApps from an editor with an overlay opened meanwhile
        // (skipped while the editor was up): bring the map back now.
        _keepOverlayOnHome(ref.read(activeOverlayKindProvider));
      });
    }
    _previousLocation = currentLocation;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    listenForPlayMediaResults(
      context: context,
      ref: ref,
      mounted: mounted,
      shellListener: true,
    );

    ref.listen<ActiveOverlayKind>(
      activeOverlayKindProvider,
      (_, kind) => _keepOverlayOnHome(kind),
    );

    final isChatExpanded = ref.watch(chatOverlayIsExpandedProvider);
    // Encounter / Genesis / wizard / non-swipe product-tour phases all lock
    // tab swiping (swipe-teaching tour phases keep it enabled).
    final isInteractionLocked = ref.watch(shellTabSwipeLockProvider);

    final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;
    final hasKeyboard = viewInsetsBottom > 0.0;
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    final isTextInputActive = hasKeyboard || focusedWidget is EditableText;

    // World view: one finger drags the map, so the tab swipe must not compete
    // for it. Settings is still reachable, so Halo can be connected from here.
    // Home only — the zoom level outlives leaving Home (LAB logo tap), and
    // Mini Apps must still swipe back.
    final zoomAtWorld =
        ref.watch(mapZoomLevelNotifierProvider) == MapZoomLevel.global;
    final atWorldLevel =
        _currentIndex == HeaderBrandConstants.homePageIndex && zoomAtWorld;

    final allowSwipe =
        !isInteractionLocked &&
        !isChatExpanded &&
        !isTextInputActive &&
        !atWorldLevel;

    return ColoredBox(
      color: Colors.transparent,
      child: PageView(
        controller: _controller,
        onPageChanged: _onPageSettled,
        physics: allowSwipe
            ? const PageScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        children: [
          const RepaintBoundary(
            child: IgnorePointer(
              child: RetroHomePage(key: ValueKey('avatar_home_page')),
            ),
          ),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final page = HeaderBrandConstants.pageValue(_controller);
              final labReveal = (page - HeaderBrandConstants.homePageIndex)
                  .clamp(0.0, 1.0);
              return Opacity(opacity: 0.35 + (0.65 * labReveal), child: child);
            },
            child: const RepaintBoundary(
              child: ProgramPage(key: ValueKey('tools_page')),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}
