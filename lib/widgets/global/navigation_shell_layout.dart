part of 'package:noa/widgets/global/navigation_shell.dart';

// Content layout and which shared layers each route shows.
extension on _NavigationShellState {
  /// Builds the main content stack bounded by PageLayout
  Widget _buildContentStackWithLayout(
    bool shouldShowHeaders,
    PageLayout layout,
    double overlayHeight,
    bool showChatInput,
  ) {
    // Full-bleed tabs: World/Home/MiniApp paint to the bottom of the screen.
    // Chat input floats above as a shell overlay (does not shrink page content).
    const double contentBottom = 0;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Main content and notifications
        Stack(
          children: [
            // Full bleed: the page owns the whole screen and pads itself
            // clear of the floating header, so content scrolls *under* the
            // header and the status bar instead of being clipped at them.
            // (`layout.headerHeight` still bounds the overlays above.)
            Positioned.fill(
              top: 0,
              bottom: contentBottom,
              child: _buildMainContent(bounded: true),
            ),

            // (Notifications moved to modal; no global pairing reminder here)
          ],
        ),

        // Headers moved to root-level for correct z-ordering above overlays
      ],
    );
  }

  /// Home | MiniApp swipe shell routes (map + avatar layer hosts).
  ///
  /// Legacy `/world` is kept so deep links still match before redirect.
  bool _isSwipeShellRoute(String path) {
    return path.startsWith(RouteConstants.avatar) ||
        path.startsWith(RouteConstants.home) ||
        path.startsWith(RouteConstants.world) ||
        path.startsWith(RouteConstants.tools);
  }

  bool _shouldShowAvatar(String path) {
    return !_isAuthOrOnboardingRoute(path) && _isSwipeShellRoute(path);
  }

  bool _shouldShowSharedMap(String path) {
    if (!MapViewportConstants.sharedMapLibreEnabled) {
      return false;
    }
    if (_isAuthOrOnboardingRoute(path) ||
        path.startsWith(RouteConstants.programEditorPrefix)) {
      return false;
    }
    return _isSwipeShellRoute(path);
  }

  bool _shouldShowEncounterVisuals(String path) {
    return path.startsWith(RouteConstants.avatar) ||
        path.startsWith(RouteConstants.home);
  }

  bool _isAuthOrOnboardingRoute(String path) {
    return path.startsWith(RouteConstants.login) ||
        path.startsWith('/onboarding') ||
        path.startsWith('/signup');
  }

  /// Location gate: logged-in main routes only; never under consent or Halo tutorial.
  bool _shouldShowLocationGate(String path) {
    return OnboardingOverlayPolicy.shouldShowLocationGate(
      isAuthOrOnboardingRoute: _isAuthOrOnboardingRoute(path),
      isLoggedIn: ref.watch(
        appStateManagerProvider.select((s) => s.isLoggedIn),
      ),
      tutorialActive: ref.watch(noaTutorialProvider.select((s) => s.isActive)),
      consent: ref.watch(permissionConsentNotifierProvider),
    );
  }

  /// Determines whether to show headers based on app state
  bool _shouldShowHeaders() {
    // If explicitly set via constructor, use that value
    if (widget.showHeaders != null) {
      return widget.showHeaders!;
    }

    // Otherwise, show headers for authenticated, non-onboarding flows.
    final isLoggedIn = ref.watch(
      appStateManagerProvider.select((s) => s.isLoggedIn),
    );
    if (!isLoggedIn) {
      return false;
    }

    // Keep the full-height editor screens clean.
    final path = GoRouterState.of(context).uri.path;
    if (path.startsWith(RouteConstants.programEditorPrefix)) {
      return false;
    }

    return true;
  }

  /// Builds the background widget
  Widget _buildBackground() {
    return widget.customBackground ?? const AppBackground();
  }

  /// Builds the main content area
  Widget _buildMainContent({bool bounded = false}) {
    Widget content = widget.child;

    if (widget.useSafeArea && !bounded) {
      content = SafeArea(child: content);
    }

    return content;
  }
}
