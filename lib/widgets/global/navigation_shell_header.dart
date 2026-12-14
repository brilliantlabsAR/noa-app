part of 'package:noa/widgets/global/navigation_shell.dart';

// The Noa header and the growth HUD slide over it.
extension on _NavigationShellState {
  /// Global rect of the live hero-avatar render box (coach-mark avatarKey),
  /// or null before the avatar lays out — callers fall back to layout math.
  Rect? _avatarKeyGlobalRect(WidgetRef ref) {
    final key = ref.read(coachMarkKeysProvider).avatarKey;
    final ctx = key.currentContext;
    if (ctx == null) {
      return null;
    }
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) {
      return null;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.width < 40 || rect.height < 40) {
      return null;
    }
    return rect;
  }

  Widget _buildNoaHeader({required bool growthHudOpen}) {
    // The full shell lock counts the open HUD itself, so it would always veto
    // the slide; only other flows (encounter/wizard/genesis) keep exit chrome.
    final locked = ref.watch(shellLockExcludingGrowthHudProvider);
    final slideAway = growthHudOpen && !locked;
    // Always wrapped, so the header animates out and back in; state comes
    // straight from the HUD provider, so closing it always restores the header.
    return _growthHudSlide(
      hidden: slideAway,
      child: HeaderSystem.buildHeaderContent(
        context: context,
        children: const [GlobalPageHeader()],
      ),
    );
  }

  /// Slides [child] up and fades it while the Growth HUD is open.
  Widget _growthHudSlide({required bool hidden, required Widget child}) {
    const duration = Duration(milliseconds: 320);
    return IgnorePointer(
      ignoring: hidden,
      child: AnimatedSlide(
        duration: duration,
        curve: hidden ? Curves.easeInCubic : Curves.easeOutCubic,
        offset: hidden ? const Offset(0, -1.2) : Offset.zero,
        child: AnimatedOpacity(
          duration: duration,
          curve: Curves.easeOut,
          opacity: hidden ? 0 : 1,
          child: child,
        ),
      ),
    );
  }

  /// The NOA/LAB header plus the current page's action button.
  ///
  /// Must be drawn in exactly one place: the header carries GlobalKeys
  /// (bounds + coach mark). With overlays on, that place is the root
  /// `OverlayPortal`, directly above the chat — the portal mounts in the
  /// root `Overlay`, so anything left in the shell Stack paints under the
  /// chat transcript however late it appears in that Stack.
  List<Widget> _buildHeaderLayers({
    required bool growthHudOpen,
    required HeaderAction? headerAction,
    required String path,
    bool tapsBlocked = false,
  }) {
    return [
      // Slides away when Growth HUD is open.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          ignoring: tapsBlocked,
          child: _buildNoaHeader(growthHudOpen: growthHudOpen),
        ),
      ),

      // The current page's header action, above the header itself so its
      // taps always land. The page says what the button does; this decides
      // where it sits, which is the same place on every screen.
      // Stays mounted while the HUD is open so it can slide out and back.
      if (headerAction != null && path.startsWith(headerAction.routePrefix))
        Positioned(
          top:
              MediaQuery.viewPaddingOf(context).top +
              HeaderActionButton.topInset,
          right: HeaderActionButton.rightInset,
          child: IgnorePointer(
            ignoring: tapsBlocked,
            child: _growthHudSlide(
              hidden: growthHudOpen,
              child: HeaderActionButton(
                tooltip: headerAction.tooltip,
                fill: headerAction.fill,
                border: headerAction.border,
                onTap: headerAction.onTap,
                child: headerAction.icon,
              ),
            ),
          ),
        ),
    ];
  }
}
