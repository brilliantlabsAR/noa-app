import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/navigation/providers/bottom_nav_bounds_provider.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/features/home/widgets/collapsed_bubble.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/profile/ui/pages/settings_page.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/widgets/global/header_system.dart';
import 'package:noa/widgets/global/overlay_sheet_chrome.dart';
import 'package:noa/widgets/global/tile_origin_transition.dart';

class SettingsOverlayInTree extends ConsumerStatefulWidget {
  const SettingsOverlayInTree({super.key});

  @override
  ConsumerState<SettingsOverlayInTree> createState() =>
      _SettingsOverlayInTreeState();
}

class _SettingsOverlayInTreeState extends ConsumerState<SettingsOverlayInTree>
    with SingleTickerProviderStateMixin {
  // Extents & thresholds
  // Minimum visible sliver when closed (fraction of available height)
  static const double _uiMinExtent = 0.10;
  static const double _maxExtent = 0.95;
  static const double _exitExtent = 0.20;

  /// A pull this far below where the sheet opened closes it (was: down to
  /// 20% of the screen, a long drag from 95%).
  static const double _closePullExtent = 0.10;

  /// One drag step this large (downward) counts as a flick and closes.
  static const double _flickDelta = 0.04;

  final DraggableScrollableController _sheet = DraggableScrollableController();
  double? _lastExtent;
  bool _isAnimatingClose = false;
  late final SettingsOverlayOpen settingsNotifier;
  bool _didAnimateOpen = false;

  /// Extent the sheet opened to; closing is measured from here.
  double _openedExtent = _maxExtent;

  /// Grows the sheet out of the dock's Halo tile as it opens, back into it
  /// as it closes ([TileOriginTransition]).
  late final AnimationController _origin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  Future<void> _animateOpen({
    required double availableHeight,
    required double targetPx,
  }) async {
    final target = (targetPx / availableHeight).clamp(_uiMinExtent, _maxExtent);
    _openedExtent = target;
    // Grows from the tile on the first open only: re-targeting a sheet that
    // is already up (the tutorial does) must not make it blink.
    if (_origin.value < 1) {
      _origin.forward();
    }
    try {
      await _sheet.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    } catch (_) {
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      settingsNotifier.completeOpenReady();
    }
  }

  Future<void> _runOpenAnimation(double availableHeight) async {
    final targetPx =
        settingsNotifier.takeOpenTargetPx() ?? (availableHeight * _maxExtent);
    await _animateOpen(availableHeight: availableHeight, targetPx: targetPx);
  }

  Future<void> _animateCloseOnly() async {
    if (_isAnimatingClose) return;
    _isAnimatingClose = true;
    _origin.animateBack(0, duration: const Duration(milliseconds: 180));
    try {
      // A drag during the animation stops it, and Flutter's animateTo future
      // then never completes — without the timeout the flag stuck true and
      // the sheet could never close again.
      await _sheet
          .animateTo(
            _exitExtent,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeIn,
          )
          .timeout(const Duration(milliseconds: 400));
    } catch (_) {
    } finally {
      _isAnimatingClose = false;
    }
  }

  Future<void> _closeAnimated() async {
    // Ask provider to run the registered animation and then set state=false
    await settingsNotifier.close();
  }

  @override
  void initState() {
    super.initState();
    // Register our close animation with the provider so external callers (nav buttons)
    // can request an animated close.
    settingsNotifier = ref.read(settingsOverlayOpenProvider.notifier);
    settingsNotifier.registerAnimateClose(_animateCloseOnly);
    // Opening animation will be triggered on first build when constraints are known
  }

  @override
  void dispose() {
    // Unregister the close animation
    settingsNotifier.registerAnimateClose(null);
    _origin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // No gap: the sheet runs to the bottom edge (no nav circles or iOS bar
    // band left there).
    const extraGap = 0.0;

    // During the tutorial (before first connection), position the overlay
    // below the speech bubble area so Noa's guidance stays visible.
    final isTutorialActive = ref.watch(
      noaTutorialProvider.select((s) => s.isActive),
    );

    // Normal: sheet top sits just under the NOA logo band.
    final bounds = ref.watch(pageBoundsProvider);
    final normalTopInset =
        (bounds.headerRect?.bottom ??
            HeaderSystem.calculateTotalHeaderHeight(context)) -
        28.0;

    // Halo / phone setup: always the full sheet under the Noa logo — Settings
    // itself shows the connect / enroll state, and a bubble inset made the
    // sheet open halfway after "Do you have Halo?", then jump on Scan.
    // A connect-failure branch shows its choices (Scan again / Continue with
    // phone) in the bubble — only then the sheet stays below it.
    final haloFullSheet = ref.watch(
      noaTutorialProvider.select(
        (s) => s.isHaloCoachBlocking && !s.isNegativeMode,
      ),
    );

    final topInset = (isTutorialActive && !haloFullSheet)
        ? normalTopInset + CollapsedBubble.collapsedStackMaxHeight(context)
        : normalTopInset;

    return LayoutBuilder(
      builder: (context, constraints) {
        final navBounds = ref.watch(bottomNavRectProvider);
        // The overlay portal sits inside the Scaffold body which already
        // excludes the bottomNavigationBar. Only keep a small visual gap.
        double bottomInset = extraGap;
        if (navBounds != null) {
          final overlayHeight = constraints.maxHeight;
          // Use the minimum top of the visible circles
          final tops = [
            navBounds.leftCircle?.top ?? navBounds.left?.top,
            navBounds.rightCircle?.top ?? navBounds.right?.top,
          ].whereType<double>().toList();
          final topToUse = tops.isNotEmpty
              ? tops.reduce((a, b) => a < b ? a : b)
              : navBounds.row.top;
          final bandFromBottom = overlayHeight - topToUse;
          if (bandFromBottom > 0) bottomInset = bandFromBottom + extraGap;
        }
        final availableHeight = constraints.maxHeight - topInset - bottomInset;

        if (availableHeight > 0) {
          if (!_didAnimateOpen) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (!mounted) {
                return;
              }
              _didAnimateOpen = true;
              await _runOpenAnimation(availableHeight);
            });
          } else if (settingsNotifier.takeAnimateOpenWhileAlreadyVisible()) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (!mounted) {
                return;
              }
              await _runOpenAnimation(availableHeight);
            });
          }
        }

        return Stack(
          children: [
            // Barrier excluding the nav band (if measured) plus a visual gap; tap to close
            Positioned.fill(
              top: topInset,
              bottom: bottomInset,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeAnimated,
                child: const SizedBox.expand(),
              ),
            ),
            // Draggable sheet area
            Positioned.fill(
              top: topInset,
              bottom: bottomInset,
              child: PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) async {
                  if (!didPop) await _closeAnimated();
                },
                child: NotificationListener<DraggableScrollableNotification>(
                  onNotification: (n) {
                    // Ignore the very first notification to avoid closing during open animation
                    if (_lastExtent == null) {
                      _lastExtent = n.extent;
                      return false;
                    }
                    final previousExtent = _lastExtent!;
                    final decreasing = n.extent < previousExtent;
                    final delta = previousExtent - n.extent;
                    _lastExtent = n.extent;

                    // Close after a short pull down from where it opened, or
                    // on a quick flick down.
                    final bool fastSwipeDown =
                        decreasing && delta > _flickDelta;
                    final bool pulledDown =
                        decreasing &&
                        n.extent <= _openedExtent - _closePullExtent;
                    if (!_isAnimatingClose && (pulledDown || fastSwipeDown)) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _closeAnimated();
                      });
                    }
                    return false;
                  },
                  child: DraggableScrollableSheet(
                    controller: _sheet,
                    expand: false,
                    snap: true,
                    initialChildSize: _uiMinExtent,
                    minChildSize: _uiMinExtent,
                    maxChildSize: _maxExtent,
                    builder: (_, scrollController) {
                      return TileOriginTransition(
                        animation: _origin,
                        originKey: ref.watch(coachMarkKeysProvider).haloTileKey,
                        child: OverlaySheetChrome(
                          // "Swipe down to close" coach points here.
                          handleKey: ref
                              .watch(coachMarkKeysProvider)
                              .settingsSheetHandleKey,
                          // Pulling the handle closes, as dragging the list does.
                          onHandleDragDown: () => unawaited(_closeAnimated()),
                          child: SettingsPage(
                            externalController: scrollController,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
