import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/onboarding/theme/onboarding_theme.dart';
import 'package:noa/features/onboarding/widgets/coach_gesture_hints.dart';
import 'package:noa/features/onboarding/widgets/tour_overlay_skip_button.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';

import '../providers/coach_mark_keys_provider.dart';

part 'home_coach_mark_hint_overlays.dart';

enum _CoachCopyPart { both, titleOnly, bodyOnly }

/// Spotlight coach marks for onboarding: Halo coach steps (settings, scan,
/// enroll), the post-Genesis product tour, and MiniApps walkthrough.
///
/// Users can tap anywhere to skip or advance through the targets.
class HomeCoachMarkService {
  static final _log = Logger('HomeCoachMarkService');
  static OverlayEntry? _swipeHintOverlayEntry;
  static TutorialCoachMark? _activeCoach;

  /// Bumped on every show / dismiss. The package inserts its overlay on a
  /// zero-delay timer, so a coach dismissed or replaced before that would
  /// still land (two stacked dims, two taps). A stale one is removed.
  static int _coachGeneration = 0;

  static const Object _idWorldSearch = 'world_coach_search';
  static const Object _idMiniSearch = 'mini_coach_search';

  /// A spotlight coach or a gesture hint is on screen right now.
  static bool get isAnyCoachShowing =>
      (_activeCoach?.isShowing ?? false) || _swipeHintOverlayEntry != null;

  /// Dismiss any in-flight [TutorialCoachMark] so coaches never stack.
  static void dismissActiveCoach() {
    _coachGeneration++;
    final coach = _activeCoach;
    _activeCoach = null;
    if (coach == null) {
      return;
    }
    try {
      coach.finish();
    } catch (e, st) {
      _log.fine('dismissActiveCoach: $e', e, st);
    }
  }

  /// Prefer the root navigator overlay so coach rects match the full screen
  /// (post-tab host context is a zero-size subtree under [AbsorbPointer]).
  static void _presentCoach(TutorialCoachMark coach, BuildContext context) {
    dismissActiveCoach();
    dismissActiveSwipeHint();
    final generation = ++_coachGeneration;
    _activeCoach = coach;
    final nav = app_router.RouterConfig.rootNavigatorKey.currentState;
    if (nav?.overlay != null) {
      coach.showWithNavigatorStateKey(
        navigatorKey: app_router.RouterConfig.rootNavigatorKey,
        rootOverlay: true,
      );
    } else {
      coach.show(context: context, rootOverlay: true);
    }
    // Runs right after the package's own zero-delay insert timer.
    Future<void>.delayed(Duration.zero, () {
      if (generation != _coachGeneration) {
        _log.fine('superseded coach removed before it showed');
        coach.removeOverlayEntry();
      }
    });
  }

  static void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  /// True while the post-tab “Swipe to …” [OverlayEntry] is inserted.
  static bool get hasActiveSwipeHintOverlay => _swipeHintOverlayEntry != null;

  static void dismissActiveSwipeHint() {
    _swipeHintOverlayEntry?.remove();
    _swipeHintOverlayEntry = null;
  }

  /// Opens settings, scrolls [watchVideoKey] into view, then spotlights it.
  static Future<void> showWatchVideoWhenReady({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onFinish,
  }) async {
    const maxAttempts = 50;
    const step = Duration(milliseconds: 50);

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (_isWatchVideoTargetReady(keys.watchVideoKey)) {
        if (!await _waitForWatchVideoPositionStable(keys.watchVideoKey)) {
          await Future<void>.delayed(step);
          continue;
        }
        if (!context.mounted) {
          onFinish?.call();
          return;
        }
        final visibleContext = keys.watchVideoKey.currentContext;
        if (visibleContext == null ||
            !_isWatchVideoTargetLaidOut(visibleContext)) {
          await Future<void>.delayed(step);
          continue;
        }
        try {
          await Scrollable.ensureVisible(
            visibleContext,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: 0.35,
          );
        } catch (e) {
          _log.fine('ensureVisible watch video: $e');
        }
        await Future<void>.delayed(const Duration(milliseconds: 240));
        await _waitForEndOfFrame(count: 2);
        if (!await _waitForWatchVideoPositionStable(keys.watchVideoKey)) {
          await Future<void>.delayed(step);
          continue;
        }
        if (!context.mounted) {
          onFinish?.call();
          return;
        }
        showTroubleshoot(context: context, keys: keys, onFinish: onFinish);
        return;
      }
      await Future<void>.delayed(step);
    }

    _log.warning(
      'watchVideoKey has no context after ${maxAttempts * step.inMilliseconds}ms — '
      'skipping troubleshoot mark',
    );
    onFinish?.call();
  }

  /// Poll [key] until laid out with stable position (settings sheet settle).
  static Future<bool> waitForTargetLayoutStable(
    GlobalKey key, {
    double minWidth = 40,
    double minHeight = 40,
    int maxAttempts = 50,
    Duration step = const Duration(milliseconds: 50),
  }) async {
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final ctx = key.currentContext;
      if (ctx != null && ctx.mounted) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box != null &&
            box.hasSize &&
            box.size.width >= minWidth &&
            box.size.height >= minHeight) {
          if (await _waitForWatchVideoPositionStable(key)) {
            return true;
          }
        }
      }
      await Future<void>.delayed(step);
    }
    return false;
  }

  static bool _isWatchVideoTargetReady(GlobalKey key) {
    final targetContext = key.currentContext;
    if (targetContext == null) {
      return false;
    }
    return _isWatchVideoTargetLaidOut(targetContext);
  }

  static bool _isWatchVideoTargetLaidOut(BuildContext targetContext) {
    final box = targetContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return false;
    }
    return box.size.height >= 40 && box.size.width >= 120;
  }

  static double? _watchVideoGlobalTop(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) {
      return null;
    }
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return null;
    }
    return box.localToGlobal(Offset.zero).dy;
  }

  /// Coach mark rects are wrong while the sheet is still animating — wait for Y to settle.
  static Future<bool> _waitForWatchVideoPositionStable(GlobalKey key) async {
    double? lastY;
    var stableFrames = 0;
    for (var i = 0; i < 40; i++) {
      await _waitForEndOfFrame();
      final y = _watchVideoGlobalTop(key);
      if (y == null) {
        stableFrames = 0;
        lastY = null;
        continue;
      }
      if (lastY != null && (y - lastY).abs() < 1.5) {
        stableFrames++;
        if (stableFrames >= 6) {
          return true;
        }
      } else {
        stableFrames = 0;
      }
      lastY = y;
    }
    return false;
  }

  static Future<void> _waitForEndOfFrame({int count = 1}) async {
    for (var i = 0; i < count; i++) {
      await Future<void>.delayed(Duration.zero);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// Show a single-target coach mark spotlighting the "Watch Video" row in settings.
  ///
  /// Prefer [showWatchVideoWhenReady] after opening the settings overlay.
  static void showTroubleshoot({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onFinish,
  }) {
    final key = keys.watchVideoKey;
    if (key.currentContext == null) {
      _log.warning('watchVideoKey has no context — skipping troubleshoot mark');
      onFinish?.call();
      return;
    }

    final tutorialCoachMark = TutorialCoachMark(
      targets: [
        TargetFocus(
          identify: 'watch_video',
          keyTarget: key,
          shape: ShapeLightFocus.RRect,
          radius: 12,
          enableOverlayTab: true,
          enableTargetTab: true,
          contents: [
            _fittedContent(
              key: key,
              preferred: ContentAlign.top,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: _buildContent(
                'Troubleshoot here',
                'Tap "Watch Video" to see a step-by-step guide for setting up your Halo.',
              ),
            ),
          ],
        ),
      ],
      colorShadow: Colors.black,
      opacityShadow: 0.85,
      hideSkip: true,
      useSafeArea: true,
      paddingFocus: 12,
      pulseEnable: true,
      onFinish: () {
        _log.info('Troubleshoot coach mark dismissed');
        onFinish?.call();
      },
      onSkip: () {
        onFinish?.call();
        return true;
      },
    );

    _presentCoach(tutorialCoachMark, context);
  }

  /// Halo coach / connectInApp: spotlight the dock's Halo tile, which opens
  /// Settings. [onTargetTap] runs the tile's action: the spotlight eats the
  /// tap, so without it the user has to tap the tile a second time.
  ///
  /// The dock comes up for this step, so it waits for the tile to lay out;
  /// [onUnavailable] runs if it never does (the caller may try again).
  static Future<void> showHaloOpenSettingsCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onDismiss,
    VoidCallback? onTargetTap,
    VoidCallback? onUnavailable,
    String title = 'Open Settings',
    String body =
        'Tap Halo at the bottom to open Settings. We will highlight the '
        'scan button next.',
  }) async {
    final ready = await waitForTargetLayoutStable(
      keys.haloTileKey,
      minWidth: 40,
      minHeight: 40,
    );
    if (!ready || !context.mounted || keys.haloTileKey.currentContext == null) {
      _log.warning('Open Settings coach — Halo tile never laid out');
      onUnavailable?.call();
      return;
    }

    _presentCoach(
      TutorialCoachMark(
        onClickTarget: (_) => onTargetTap?.call(),
        targets: [
          TargetFocus(
            identify: 'halo_open_settings',
            keyTarget: keys.haloTileKey,
            shape: ShapeLightFocus.RRect,
            radius: 16,
            enableOverlayTab: false,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: keys.haloTileKey,
                preferred: ContentAlign.top,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: _buildContent(title, body),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        useSafeArea: true,
        paddingFocus: 12,
        pulseEnable: true,
        onFinish: onDismiss,
      ),
      context,
    );
  }

  /// Halo coach step 3: spotlight the real scan button inside Settings.
  static void showHaloScanCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onScanPressed,
    VoidCallback? onDismiss,
  }) {
    if (keys.scanButtonKey.currentContext == null) {
      onDismiss?.call();
      return;
    }

    _presentCoach(
      TutorialCoachMark(
        onClickTarget: (_) {
          onScanPressed?.call();
          onDismiss?.call();
        },
        targets: [
          TargetFocus(
            identify: 'halo_scan_button',
            keyTarget: keys.scanButtonKey,
            shape: ShapeLightFocus.RRect,
            radius: 14,
            enableOverlayTab: false,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: keys.scanButtonKey,
                preferred: ContentAlign.top,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: _buildContent(
                  'Scan for Halo',
                  'Tap this button to look for your Halo. When it appears in the '
                      'list, tap it to connect.',
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        useSafeArea: true,
        paddingFocus: 12,
        pulseEnable: true,
        onFinish: onDismiss,
      ),
      context,
    );
  }

  /// Spotlight speaker-ID enrollment inside Settings after Halo connects.
  /// A tap on the card itself also presses its Start ([onTargetAction]):
  /// one tap, not two (agreed 10-07).
  static void showHaloSpeakerEnrollCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onTargetAction,
  }) {
    final key = keys.speakerEnrollmentKey;
    if (key.currentContext == null) {
      return;
    }
    var targetTapped = false;
    _presentCoach(
      TutorialCoachMark(
        targets: [
          TargetFocus(
            identify: 'halo_speaker_enroll',
            keyTarget: key,
            shape: ShapeLightFocus.RRect,
            radius: 14,
            // One tap anywhere clears it.
            enableOverlayTab: true,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: key,
                preferred: ContentAlign.top,
                // Tight to the card: with no room above it the bubble sits
                // below, and a gap let the next Settings heading peek out.
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 2,
                ),
                child: _buildContent(
                  'Teach me your voice',
                  'Tap Start and read the phrase out loud. This is how I '
                      'recognize you on Halo.',
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.9,
        hideSkip: true,
        useSafeArea: true,
        paddingFocus: 12,
        pulseEnable: true,
        onClickTarget: (_) => targetTapped = true,
        onFinish: () => _runTargetAction(
          'halo_speaker_enroll',
          targetTapped ? onTargetAction : null,
        ),
      ),
      context,
    );
  }

  /// Phone-track: spotlight Start Voice Session inside Settings. A tap on
  /// the button itself also starts the session ([onTargetAction]).
  static void showPhoneStartSessionCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onTargetAction,
  }) {
    final key = keys.startVoiceSessionKey;
    if (key.currentContext == null) {
      return;
    }
    var targetTapped = false;
    _presentCoach(
      TutorialCoachMark(
        targets: [
          TargetFocus(
            identify: 'phone_start_voice_session',
            keyTarget: key,
            shape: ShapeLightFocus.RRect,
            radius: 14,
            enableOverlayTab: false,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: key,
                preferred: ContentAlign.top,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: _buildContent(
                  'Start Voice Session',
                  'Tap this so I can hear you on this phone. Then swipe '
                      'Settings down to close them.',
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        useSafeArea: true,
        paddingFocus: 12,
        pulseEnable: true,
        onClickTarget: (_) => targetTapped = true,
        onFinish: () => _runTargetAction(
          'phone_start_voice_session',
          targetTapped ? onTargetAction : null,
        ),
      ),
      context,
    );
  }

  /// Ask the user to close Settings after connect + enrollment: spotlight
  /// the sheet's handle. A spotlight blocks drags, so a tap anywhere clears
  /// it and the user then swipes the sheet down; a tap on the handle itself
  /// closes Settings ([onTargetTap]).
  static void showHaloCloseSettingsCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onTargetTap,
    String title = 'Close Settings',
    String description = kTutorialCloseSettingsHowTo,
  }) {
    if (keys.settingsSheetHandleKey.currentContext == null) {
      return;
    }
    _presentCoach(
      TutorialCoachMark(
        onClickTarget: (_) => onTargetTap?.call(),
        targets: [
          TargetFocus(
            identify: 'halo_close_settings',
            keyTarget: keys.settingsSheetHandleKey,
            shape: ShapeLightFocus.RRect,
            radius: 12,
            enableOverlayTab: true,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: keys.settingsSheetHandleKey,
                preferred: ContentAlign.bottom,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: _buildContent(title, description),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        useSafeArea: true,
        paddingFocus: 12,
        pulseEnable: true,
      ),
      context,
    );
  }

  /// Swipe guidance before World post-tab coaching.
  ///
  /// Uses a custom overlay (not [TutorialCoachMark]) so horizontal drags reach
  /// the tab [PageView] via the shared [PageController]; the coach-mark package
  /// paints a full-screen [InkWell] that blocks those gestures.
  static void showWorldSwipeHint({
    required BuildContext context,
    required PageController pageController,
    required VoidCallback onFinish,
  }) {
    _showSwipeHintOverlay(
      context: context,
      pageController: pageController,
      hintCard: _buildSwipeHintContent(
        title: 'Explore the map',
        description:
            'You are already on Home with the live map. Pinch out to see '
            'Local and World views. This walkthrough continues automatically '
            'on the map.',
        direction: AxisDirection.right,
      ),
      onDismiss: onFinish,
    );
  }

  /// Swipe guidance before MiniApps post-tab coaching.
  static void showMiniSwipeHint({
    required BuildContext context,
    required PageController pageController,
    required VoidCallback onFinish,
  }) {
    _showSwipeHintOverlay(
      context: context,
      pageController: pageController,
      hintCard: _buildSwipeHintContent(
        title: 'Swipe to MiniApps',
        description:
            'Place your finger on the middle of the screen and swipe left '
            'to MiniApps. The walkthrough continues when you land there.',
        direction: AxisDirection.left,
      ),
      onDismiss: onFinish,
    );
  }

  static void _showSwipeHintOverlay({
    required BuildContext context,
    required PageController pageController,
    required Widget hintCard,
    required VoidCallback onDismiss,
  }) {
    dismissActiveSwipeHint();

    void insert() {
      final overlay =
          app_router.RouterConfig.rootNavigatorKey.currentState?.overlay;
      if (overlay == null) {
        return;
      }
      late OverlayEntry entry;
      entry = OverlayEntry(
        builder: (ctx) => _SwipeHintPassthroughOverlay(
          pageController: pageController,
          hintCard: hintCard,
          onSkip: () {
            if (_swipeHintOverlayEntry == entry) {
              _swipeHintOverlayEntry = null;
            }
            entry.remove();
            onDismiss();
          },
        ),
      );
      _swipeHintOverlayEntry = entry;
      overlay.insert(entry);
    }

    final overlay =
        app_router.RouterConfig.rootNavigatorKey.currentState?.overlay;
    if (overlay == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          insert();
        }
      });
    } else {
      insert();
    }
  }

  /// [TargetContent] whose copy card always lands on screen: [preferred]
  /// side if it has room, else the other side, else over the top of a
  /// near-screen-sized target (a card below a full-screen target is
  /// invisible and the step looks dead until a blind tap).
  static TargetContent _fittedContent({
    required GlobalKey key,
    required ContentAlign preferred,
    required EdgeInsets padding,
    required Widget child,
  }) {
    final ctx = key.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    final mq = ctx == null ? null : MediaQuery.maybeOf(ctx);
    if (box == null || !box.hasSize || mq == null) {
      return TargetContent(align: preferred, padding: padding, child: child);
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screenH = mq.size.height;
    final need = (screenH * 0.24).clamp(150.0, 280.0);
    final spaceAbove = rect.top - mq.padding.top;
    final spaceBelow = screenH - mq.padding.bottom - rect.bottom;
    final fitsAbove = spaceAbove >= need;
    final fitsBelow = spaceBelow >= need;
    ContentAlign? align;
    if (preferred == ContentAlign.top && fitsAbove) {
      align = ContentAlign.top;
    } else if (preferred == ContentAlign.bottom && fitsBelow) {
      align = ContentAlign.bottom;
    } else if (fitsAbove) {
      align = ContentAlign.top;
    } else if (fitsBelow) {
      align = ContentAlign.bottom;
    }
    if (align != null) {
      return TargetContent(align: align, padding: padding, child: child);
    }
    return TargetContent(
      align: ContentAlign.custom,
      padding: padding,
      customPosition: CustomTargetContentPosition(
        left: 0,
        right: 0,
        top: mq.padding.top + 56,
      ),
      child: child,
    );
  }

  /// Runs a spotlight target's action once the overlay is gone (the package
  /// removes it right after onFinish; see [_presentTapCoach]).
  static void _runTargetAction(String id, VoidCallback? action) {
    if (action == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _log.info('[TOUR] $id target action');
      action();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// One tap-to-continue spotlight. [onContinue] runs only when the user
  /// taps (target or dim); if something else closes it first,
  /// [onInterrupted] runs so the caller can show the same step again.
  /// Each callback fires at most once.
  ///
  /// [onTargetAction] runs only when the highlighted target itself was
  /// tapped, after the overlay is gone (the package removes it right after
  /// onFinish; a sheet or Settings opened inside onClickTarget would sit
  /// under the dim). It runs just before [onContinue].
  static void _presentTapCoach({
    required BuildContext context,
    required String id,
    required GlobalKey targetKey,
    required String title,
    required String description,
    required VoidCallback onContinue,
    VoidCallback? onInterrupted,
    VoidCallback? onTargetTapped,
    VoidCallback? onTargetAction,
    ShapeLightFocus shape = ShapeLightFocus.RRect,
    ContentAlign align = ContentAlign.bottom,
    double radius = 12,
    double? maxHeightFraction,
    String? tapHint = kTutorialTapAnywhereContinuePhrase,
  }) {
    var tapped = false;
    var targetTapped = false;
    var done = false;
    _log.info('[TOUR] $id shown');
    _presentCoach(
      TutorialCoachMark(
        targets: [
          TargetFocus(
            identify: id,
            keyTarget: targetKey,
            shape: shape,
            alignSkip: Alignment.topRight,
            radius: radius,
            enableOverlayTab: true,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: targetKey,
                preferred: align,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: _buildContent(
                  title,
                  tapHint == null ? description : '$description\n\n$tapHint',
                  maxHeightFraction: maxHeightFraction,
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        alignSkip: Alignment.topRight,
        textSkip: 'SKIP',
        useSafeArea: true,
        textStyleSkip: OnboardingTheme.coachMarkSkip(context),
        paddingFocus: 12,
        pulseEnable: true,
        onClickTarget: (_) {
          tapped = true;
          targetTapped = true;
          onTargetTapped?.call();
        },
        onClickOverlay: (_) {
          tapped = true;
        },
        onFinish: () {
          if (done) {
            return;
          }
          done = true;
          _dismissKeyboard();
          _log.info('[TOUR] $id ${tapped ? 'tapped' : 'closed without a tap'}');
          final action = targetTapped ? onTargetAction : null;
          if (tapped && action != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _log.info('[TOUR] $id target action');
              action();
              onContinue();
            });
            WidgetsBinding.instance.scheduleFrame();
          } else if (tapped) {
            onContinue();
          } else {
            onInterrupted?.call();
          }
        },
        onSkip: () {
          // hideSkip is on, so this fires only from the package itself, from
          // inside its build, when the target is gone. A provider write here
          // asserts; defer it, and the step comes back (the user never saw
          // it) where the caller can retry.
          if (!done) {
            done = true;
            _log.info('[TOUR] $id target gone — skipped by the package');
            final interrupted = onInterrupted;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (interrupted != null) {
                interrupted();
              } else {
                onContinue();
              }
            });
            WidgetsBinding.instance.scheduleFrame();
          }
          return true;
        },
      ),
      context,
    );
  }

  /// Waits for the Home map to lay out. False if it never does.
  static Future<bool> _waitForMap(HomeCoachMarkKeys keys) {
    return waitForTargetLayoutStable(
      keys.worldMapKey,
      minWidth: 120,
      minHeight: 120,
    );
  }

  /// Map target for a tap step: the centre spotlight hole, never the
  /// screen-sized map — its copy card would sit off-screen and the step
  /// looks like nothing happened until a blind tap. Null if no map laid out.
  static Future<GlobalKey?> _mapSpotlightTarget(HomeCoachMarkKeys keys) async {
    if (await waitForTargetLayoutStable(
      keys.worldMapSpotlightKey,
      minWidth: 80,
      minHeight: 80,
    )) {
      return keys.worldMapSpotlightKey;
    }
    return await _waitForMap(keys) ? keys.worldMapKey : null;
  }

  /// Page tour step 1: "This is Home" on the map.
  static Future<void> showWelcomeHomeCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onContinue,
    required VoidCallback onInterrupted,
  }) async {
    final target = await _mapSpotlightTarget(keys);
    if (target == null || !context.mounted) {
      _log.warning('Welcome coach — map never laid out, skip');
      onContinue();
      return;
    }
    _presentTapCoach(
      context: context,
      id: 'tour_welcome_home',
      targetKey: target,
      align: ContentAlign.top,
      title: 'Welcome Home',
      description: 'This is Home — your map and your avatar live here.',
      onContinue: onContinue,
      onInterrupted: onInterrupted,
    );
  }

  /// Page tour step 2: the dock's Halo tile opens Settings, and the
  /// on-device models downloading behind it (privacy). A tap on the tile
  /// itself runs [onOpenSettings] (opens Settings + the Privacy coach); a tap
  /// on the dim just moves on. Either way the tour goes on — the host shows
  /// the next step once Settings closes.
  static Future<void> showSettingsIntroCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onContinue,
    required VoidCallback onInterrupted,
    VoidCallback? onOpenSettings,
  }) async {
    final ready = await waitForTargetLayoutStable(
      keys.haloTileKey,
      minWidth: 40,
      minHeight: 20,
    );
    if (!ready || !context.mounted) {
      _log.warning('Settings coach — Halo tile never laid out, skip');
      onContinue();
      return;
    }
    _presentTapCoach(
      context: context,
      id: 'tour_settings',
      targetKey: keys.haloTileKey,
      align: ContentAlign.top,
      title: 'Settings',
      description:
          'Tap Halo at the bottom anytime to open Settings — connect Halo, '
          "change Noa's voice and more. Swipe down to close them.\n\n"
          'Noa is downloading its listening and vision models to this phone. '
          'Wake word and speech detection run on your device; only what you '
          'say to Noa is sent to answer you. Settings shows their progress.',
      onContinue: onContinue,
      onInterrupted: onInterrupted,
      onTargetAction: onOpenSettings,
    );
  }

  /// Tour Privacy coach inside Settings, once, on the AI model download
  /// section ([HomeCoachMarkKeys.aiModelsSectionKey]). Call after Settings
  /// is open and laid out. Skips (logged) when the section is not there —
  /// e.g. every model is already on the phone.
  static Future<void> showSettingsPrivacyCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    VoidCallback? onDone,
  }) async {
    final key = keys.aiModelsSectionKey;
    final sectionContext = key.currentContext;
    if (sectionContext != null && sectionContext.mounted) {
      try {
        await Scrollable.ensureVisible(
          sectionContext,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: 0.3,
        ).timeout(const Duration(seconds: 1));
      } catch (e) {
        _log.fine('ensureVisible AI models section: $e');
      }
    }
    final ready = await waitForTargetLayoutStable(
      key,
      minWidth: 40,
      minHeight: 40,
    );
    if (!ready || !context.mounted || key.currentContext == null) {
      _log.info('[TOUR] tour_settings_privacy skipped — no AI models section');
      onDone?.call();
      return;
    }
    _presentTapCoach(
      context: context,
      id: 'tour_settings_privacy',
      targetKey: key,
      align: ContentAlign.top,
      title: 'Privacy',
      description:
          "Privacy is essential. These are Noa's AI models downloading to "
          'this phone. Listening for "Hey Noa", speech to text, Noa\'s voice '
          'and describing what Halo sees run right here on your device. Only '
          'what you say to Noa and the photo you ask about are sent, to '
          'answer you. That keeps the rest private and makes Noa faster.',
      onContinue: () => onDone?.call(),
      onInterrupted: () => onDone?.call(),
    );
  }

  /// First-run wait in Settings: one tap-to-continue spotlight on the Halo
  /// model download list saying what the models are and to wait here.
  /// [visionWait]: voice is enrolled, only the vision models are left.
  /// Skips (logged) when the list is not on screen, then calls [onSkipped].
  static Future<void> showModelDownloadWaitCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    bool visionWait = false,
    VoidCallback? onSkipped,
  }) async {
    final key = keys.modelDownloadListKey;
    final ready = await waitForTargetLayoutStable(
      key,
      minWidth: 40,
      minHeight: 40,
    );
    if (!ready || !context.mounted || key.currentContext == null) {
      _log.info('[TOUR] model_download_wait skipped — no download list');
      onSkipped?.call();
      return;
    }
    _presentTapCoach(
      context: context,
      id: 'model_download_wait',
      targetKey: key,
      align: ContentAlign.top,
      title: "Downloading Noa's AI models",
      description: visionWait
          ? 'Your voice is saved. The models still downloading let me see '
                'what Halo sees, right on this phone. They download once and '
                'take a few minutes. Stay and watch, or swipe Settings down '
                "to close them — I'll carry on as soon as they're done."
          : 'These run right on this phone: listening for "Hey Noa", '
                "understanding what you say, Noa's voice and seeing what "
                'Halo sees. They download once and take a few minutes. Keep '
                "the app open — when the voice models are ready, I'll ask "
                'you to teach me your voice right here.',
      onContinue: () {},
    );
  }

  /// One-time "+" coach after the hatch (before Characters): the Play hub.
  static Future<void> showPlayCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onContinue,
    required VoidCallback onInterrupted,
    VoidCallback? onOpenPlayHub,
  }) async {
    final ready = await waitForTargetLayoutStable(
      keys.playButtonKey,
      minWidth: 20,
      minHeight: 20,
    );
    if (!ready || !context.mounted) {
      onInterrupted();
      return;
    }
    _presentTapCoach(
      context: context,
      id: 'tour_play_button',
      targetKey: keys.playButtonKey,
      shape: ShapeLightFocus.Circle,
      // 👥 sits in the capsule above the bottom bar: explain above it.
      align: ContentAlign.top,
      title: 'People',
      description:
          'Tap 👥 for your people: challenge and chat with friends, find '
          'friends to add, or see your connections.',
      onContinue: onContinue,
      onInterrupted: onInterrupted,
      onTargetAction: onOpenPlayHub,
    );
  }

  /// Right before Genesis Q1: what is about to happen. [resuming] when some
  /// answers are already in. Tapping starts (or resumes) Genesis.
  static Future<void> showGenesisIntroCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required bool resuming,
    required VoidCallback onContinue,
    required VoidCallback onInterrupted,
  }) async {
    final embryoReady = await waitForTargetLayoutStable(
      keys.avatarKey,
      minWidth: 40,
      minHeight: 40,
      maxAttempts: 60,
    );
    if (!context.mounted) {
      onInterrupted();
      return;
    }
    final GlobalKey target;
    if (embryoReady) {
      target = keys.avatarKey;
    } else if (await _mapSpotlightTarget(keys) case final GlobalKey mapKey
        when context.mounted) {
      target = mapKey;
    } else {
      _log.warning('Genesis intro — no target laid out, starting Genesis');
      onContinue();
      return;
    }
    _presentTapCoach(
      context: context,
      id: 'genesis_intro',
      targetKey: target,
      shape: embryoReady ? ShapeLightFocus.Circle : ShapeLightFocus.RRect,
      title: resuming ? 'Back to your embryo' : "Let's hatch your avatar",
      description: resuming
          ? "Let's pick up where we left off."
          : 'Answer 4 quick questions so I can get to know you — about 2 '
                'minutes, and your answers shape who your avatar becomes.',
      onContinue: onContinue,
      onInterrupted: onInterrupted,
    );
  }

  /// After pinch-to-Global: explain the world map before friend search.
  static Future<void> showGlobalMapCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onFinish,
  }) async {
    var spotlightReady = await waitForTargetLayoutStable(
      keys.worldMapSpotlightKey,
      minWidth: 80,
      minHeight: 80,
    );
    if (!spotlightReady) {
      spotlightReady = await waitForTargetLayoutStable(
        keys.worldMapKey,
        minWidth: 120,
        minHeight: 120,
      );
    }
    if (!spotlightReady || !context.mounted) {
      _log.warning('Global map coach — map never laid out, skip');
      onFinish();
      return;
    }
    final targetKey = keys.worldMapSpotlightKey.currentContext != null
        ? keys.worldMapSpotlightKey
        : keys.worldMapKey;

    _presentCoach(
      TutorialCoachMark(
        targets: [
          TargetFocus(
            identify: 'post_genesis_global_map',
            keyTarget: targetKey,
            shape: ShapeLightFocus.RRect,
            alignSkip: Alignment.topRight,
            radius: 16,
            enableOverlayTab: true,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: targetKey,
                preferred: ContentAlign.top,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: _buildContent(
                  'Global map',
                  'This is the world view. People, countries, and clusters '
                      'far from you show up here — friends on the other side '
                      'of the globe included.\n\n'
                      '$kTutorialTapHighlightedMapPhrase',
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        alignSkip: Alignment.topRight,
        textSkip: 'SKIP',
        useSafeArea: true,
        textStyleSkip: OnboardingTheme.coachMarkSkip(context),
        paddingFocus: 12,
        pulseEnable: true,
        onFinish: () {
          _dismissKeyboard();
          onFinish();
        },
        onSkip: () {
          _dismissKeyboard();
          onFinish();
          return true;
        },
      ),
      context,
    );
  }

  /// Product tour step 3: spotlight friend search once the map reaches Global.
  ///
  /// Anchors ONLY to the real Global search field: waits for
  /// [HomeCoachMarkKeys.friendSearchFieldKey] to lay out and skips gracefully
  /// if it never does. Never falls back to the home text input — that
  /// spotlights the wrong chrome.
  static Future<void> showGlobalSearchCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onFinish,
    VoidCallback? onRequestSearchFocusBump,
  }) async {
    final searchFieldReady = await waitForTargetLayoutStable(
      keys.friendSearchFieldKey,
      minWidth: 80,
      minHeight: 28,
    );
    if (!searchFieldReady || !context.mounted) {
      _log.warning('Global search coach — search field never laid out, skip');
      onFinish();
      return;
    }

    _presentCoach(
      TutorialCoachMark(
        targets: [
          TargetFocus(
            identify: _idWorldSearch,
            keyTarget: keys.friendSearchFieldKey,
            shape: ShapeLightFocus.RRect,
            alignSkip: Alignment.topRight,
            radius: 16,
            enableOverlayTab: true,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: keys.friendSearchFieldKey,
                preferred: ContentAlign.top,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: _buildContent(
                  'Search friends on Global',
                  'Use this search bar to find friends. Fresh accounts start '
                      'empty — type a name here.\n\n'
                      '$kTutorialTapAnywhereContinuePhrase',
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        alignSkip: Alignment.topRight,
        textSkip: 'SKIP',
        useSafeArea: true,
        textStyleSkip: OnboardingTheme.coachMarkSkip(context),
        paddingFocus: 12,
        pulseEnable: true,
        beforeFocus: (target) async {
          if (target.identify == _idWorldSearch) {
            onRequestSearchFocusBump?.call();
            return;
          }
          _dismissKeyboard();
        },
        onFinish: onFinish,
        onSkip: () {
          onFinish();
          return true;
        },
      ),
      context,
    );
  }

  /// Spotlight "tap your avatar / embryo" for the Attributes tour. The
  /// spotlight swallows the tap, so a tap on the target calls
  /// [onAvatarTapped] (open Attributes) — one tap, not two. A tap on the dim
  /// calls [onDismissed] so the caller can keep a hint on screen.
  static Future<void> showTapAvatarForAttributesCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required bool hatched,
    required VoidCallback onAvatarTapped,
    required VoidCallback onDismissed,
    GlobalKey? targetKey,
  }) async {
    // Hero avatar layer, or the box over the map's native self pin after
    // the hatch (the hero is hidden then).
    final target = targetKey ?? keys.avatarKey;
    final avatarReady = await waitForTargetLayoutStable(
      target,
      minWidth: 20,
      minHeight: 20,
      maxAttempts: 20,
    );
    if (!avatarReady || !context.mounted) {
      return;
    }

    _presentTapCoach(
      context: context,
      id: 'attributes_tap_avatar',
      targetKey: target,
      shape: ShapeLightFocus.Circle,
      title: 'Open Attributes',
      description: attributesTapAvatarCopy(hatched: hatched),
      tapHint: null,
      onTargetTapped: onAvatarTapped,
      onContinue: onDismissed,
      onInterrupted: onDismissed,
    );
  }

  /// Copy for the "open Attributes" step (spotlight and fallback hint).
  static String attributesTapAvatarCopy({required bool hatched}) {
    return hatched
        ? 'Tap your avatar to open Attributes — your level and growth.'
        : 'Tap your embryo to open Attributes — your level and growth.';
  }

  /// Post-hatch: spotlight open Attributes card (HUD already visible).
  static void showAttributesHudIntroCoach({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onFinish,
  }) {
    if (keys.growthHudCardKey.currentContext == null) {
      _log.warning('Attributes HUD intro - no card key, finishing');
      onFinish();
      return;
    }

    _presentCoach(
      TutorialCoachMark(
        targets: [
          TargetFocus(
            identify: 'attributes_hud_intro',
            keyTarget: keys.growthHudCardKey,
            shape: ShapeLightFocus.RRect,
            alignSkip: Alignment.topRight,
            radius: 16,
            enableOverlayTab: true,
            enableTargetTab: true,
            contents: [
              _fittedContent(
                key: keys.growthHudCardKey,
                preferred: ContentAlign.top,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: _buildContent(
                  'Your Attributes',
                  "This card is your avatar's Attributes — level, growth, "
                      'and strengths.\n\n'
                      '$kTutorialTapAnywhereContinuePhrase',
                  maxHeightFraction: 0.32,
                ),
              ),
            ],
          ),
        ],
        colorShadow: Colors.black,
        opacityShadow: 0.8,
        hideSkip: true,
        alignSkip: Alignment.topRight,
        textSkip: 'SKIP',
        useSafeArea: true,
        textStyleSkip: OnboardingTheme.coachMarkSkip(context),
        paddingFocus: 10,
        pulseEnable: true,
        onFinish: onFinish,
        onSkip: () {
          onFinish();
          return true;
        },
      ),
      context,
    );
  }

  /// Passthrough dim + copy while the user scrolls / swipes / closes Growth HUD.
  ///
  /// [onSkip] adds the tour SKIP, shown after
  /// [OnboardingStuckPolicy.dwellFail] on this hint.
  static void showAttributesHudActionHint({
    required BuildContext context,
    required String title,
    required String description,
    AxisDirection? swipeDirection,
    VoidCallback? onSkip,
  }) {
    _showAttributesHudHintOverlay(
      context: context,
      title: title,
      description: description,
      swipeDirection: swipeDirection,
      onSkip: onSkip,
    );
  }

  static void _showAttributesHudHintOverlay({
    required BuildContext context,
    required String title,
    required String description,
    AxisDirection? swipeDirection,
    VoidCallback? onSkip,
  }) {
    dismissActiveSwipeHint();
    final shownAt = DateTime.now();

    void insert() {
      final overlay =
          app_router.RouterConfig.rootNavigatorKey.currentState?.overlay;
      if (overlay == null) {
        return;
      }
      late OverlayEntry entry;
      entry = OverlayEntry(
        builder: (ctx) => _AttributesHudHintPassthroughOverlay(
          hintCard: _buildContent(title, description, maxHeightFraction: 0.28),
          swipeDirection: swipeDirection,
          onSkip: onSkip,
          shownAt: shownAt,
        ),
      );
      _swipeHintOverlayEntry = entry;
      overlay.insert(entry);
    }

    final overlay =
        app_router.RouterConfig.rootNavigatorKey.currentState?.overlay;
    if (overlay == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          insert();
        }
      });
    } else {
      insert();
    }
  }

  /// Passthrough overlay: pinch in (zoom out) to Global. Map must receive gestures.
  static void showWorldPinchGlobalHint({required BuildContext context}) {
    _showMapPinchHintOverlay(
      context: context,
      title: 'Pinch to Global',
      description:
          'Place two fingers on the map and pinch them together (zoom out). '
          'Keep pinching until you reach Global and see countries and clusters. '
          'If pinch does not work, a SKIP button appears at the top right.',
      pinchTogether: true,
    );
  }

  /// Passthrough overlay: pinch out (zoom in) to Local.
  static void showWorldPinchLocalHint({required BuildContext context}) {
    _showMapPinchHintOverlay(
      context: context,
      title: 'Pinch back to Local',
      description:
          'Place two fingers on the map and spread them apart (zoom in) until '
          'you return to Local around you.',
      pinchTogether: false,
    );
  }

  /// Tap the map to unfocus friend search.
  static void showSearchDismissHint({required BuildContext context}) {
    _showMapPinchHintOverlay(
      context: context,
      title: 'Close search',
      description:
          'Tap the map (anywhere outside the search field) to dismiss the '
          'keyboard and close search.',
      pinchTogether: true,
    );
  }

  /// Product tour step 5b: teach the user to swipe back from MiniApps to Home.
  static void showReturnHomeSwipeHint({
    required BuildContext context,
    required PageController pageController,
    required VoidCallback onFinish,
  }) {
    _showSwipeHintOverlay(
      context: context,
      pageController: pageController,
      hintCard: _buildSwipeHintContent(
        title: 'Swipe back Home',
        description: 'Nice. Swipe back to Home anytime to return to your live map and avatar.',
        direction: AxisDirection.right,
      ),
      onDismiss: onFinish,
    );
  }

  static void _showMapPinchHintOverlay({
    required BuildContext context,
    required String title,
    required String description,
    required bool pinchTogether,
  }) {
    dismissActiveSwipeHint();

    void insert() {
      final overlay =
          app_router.RouterConfig.rootNavigatorKey.currentState?.overlay;
      if (overlay == null) {
        return;
      }
      late OverlayEntry entry;
      entry = OverlayEntry(
        builder: (ctx) => _MapPinchHintPassthroughOverlay(
          title: title,
          description: description,
          pinchTogether: pinchTogether,
          hintCard: _buildContent(title, description, maxHeightFraction: 0.36),
        ),
      );
      _swipeHintOverlayEntry = entry;
      overlay.insert(entry);
    }

    final overlay =
        app_router.RouterConfig.rootNavigatorKey.currentState?.overlay;
    if (overlay == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          insert();
        }
      });
    } else {
      insert();
    }
  }

  /// Post-tutorial MiniApps (Tools) tab spotlight (`/tools` root).
  static void showMiniAppsWalkthrough({
    required BuildContext context,
    required HomeCoachMarkKeys keys,
    required VoidCallback onFinish,
    VoidCallback? onRequestSearchFocusBump,
  }) {
    final targets = <TargetFocus>[];

    if (keys.miniAppsTabsRowKey.currentContext != null) {
      targets.add(
        TargetFocus(
          identify: 'mini_apps_tabs',
          keyTarget: keys.miniAppsTabsRowKey,
          shape: ShapeLightFocus.RRect,
          alignSkip: Alignment.topRight,
          radius: 12,
          enableOverlayTab: true,
          enableTargetTab: true,
          contents: [
            _fittedContent(
              key: keys.miniAppsTabsRowKey,
              preferred: ContentAlign.bottom,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: _buildContent(
                'Tabs',
                'Library: your installs. Store: browse & install. + starts a '
                    'new MiniApp — it can call your own server, repo or AI agent '
                    'through an API, and a webhook can start it from anywhere.',
                maxHeightFraction: 0.42,
              ),
            ),
          ],
        ),
      );
    }

    if (keys.textInputKey.currentContext != null) {
      targets.add(
        TargetFocus(
          identify: _idMiniSearch,
          keyTarget: keys.textInputKey,
          shape: ShapeLightFocus.RRect,
          alignSkip: Alignment.topRight,
          radius: 16,
          enableOverlayTab: true,
          enableTargetTab: true,
          contents: [
            _fittedContent(
              key: keys.textInputKey,
              preferred: ContentAlign.top,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: _buildContent(
                'Search',
                'Tap to focus—search filters Library or Store, whichever tab is open.',
              ),
            ),
          ],
        ),
      );
    }

    if (keys.miniAppsLibraryAreaKey.currentContext != null) {
      // [ContentAlign.top] height is derived from focal Y; a high grid → a thin strip
      // hugging the status bar — extra [Padding] cannot move copy down. Use [custom]
      // insets so the copy fills the strip between the status bar and the grid.
      final mqLib = MediaQuery.of(context);
      final screenH = mqLib.size.height;
      final libTop = mqLib.padding.top + 40;
      // Derive the lower edge from the real library-grid render box so the
      // copy always sits just above the spotlight; screen-inset fallback only
      // when the grid has not laid out yet.
      var libBottom = mqLib.padding.bottom + 132;
      final libBox =
          keys.miniAppsLibraryAreaKey.currentContext?.findRenderObject()
              as RenderBox?;
      if (libBox != null && libBox.hasSize) {
        final gridTop = libBox.localToGlobal(Offset.zero).dy;
        final minCardStrip = libTop + 180;
        libBottom = (screenH - gridTop + 12).clamp(
          mqLib.padding.bottom + 24,
          (screenH - minCardStrip).clamp(mqLib.padding.bottom + 24, screenH),
        );
      }
      targets.add(
        TargetFocus(
          identify: 'mini_apps_library_grid',
          keyTarget: keys.miniAppsLibraryAreaKey,
          shape: ShapeLightFocus.RRect,
          alignSkip: Alignment.bottomRight,
          radius: 12,
          enableOverlayTab: true,
          enableTargetTab: true,
          contents: [
            TargetContent(
              align: ContentAlign.custom,
              padding: EdgeInsets.zero,
              customPosition: CustomTargetContentPosition(
                left: 12,
                right: 12,
                top: libTop,
                bottom: libBottom,
              ),
              child: _buildContent(
                'Library & Store grid',
                'Library: open a card to run or manage. Store: browse and install new ones.',
                maxHeightFraction: 0.92,
              ),
            ),
          ],
        ),
      );
    }

    if (targets.isEmpty) {
      _log.warning('MiniApps coach — no targets, finishing');
      onFinish();
      return;
    }

    final miniCoach = TutorialCoachMark(
      targets: targets,
      colorShadow: Colors.black,
      opacityShadow: 0.8,
      hideSkip: true,
      alignSkip: Alignment.topRight,
      textSkip: 'SKIP',
      useSafeArea: true,
      textStyleSkip: OnboardingTheme.coachMarkSkip(context),
      paddingFocus: 12,
      pulseEnable: true,
      beforeFocus: (t) async {
        if (t.identify == _idMiniSearch) {
          onRequestSearchFocusBump?.call();
          return;
        }
        _dismissKeyboard();
      },
      onFinish: () {
        _dismissKeyboard();
        onFinish();
      },
      onSkip: () {
        _dismissKeyboard();
        onFinish();
        return true;
      },
    );
    _presentCoach(miniCoach, context);
  }

  /// Build styled content for [TutorialCoachMark] targets.
  ///
  /// Dark card + single scroll column — never full-screen custom layout
  /// (that caused overlapping title/body on the Home map step).
  static Widget _buildContent(
    String title,
    String description, {

    /// Cap bubble height as a fraction of keyboard-aware body height.
    double? maxHeightFraction,
    _CoachCopyPart part = _CoachCopyPart.both,
  }) {
    return Builder(
      builder: (context) {
        final mq = MediaQuery.of(context);
        final screenW = mq.size.width;
        final screenH = mq.size.height;
        final pad = mq.padding;
        final viewInsets = mq.viewInsets;

        const skipStripReserve = 44.0;
        final bottomReserve =
            pad.bottom + viewInsets.bottom + 12.0 + skipStripReserve;
        final bodyH = (screenH - pad.top - bottomReserve).clamp(200.0, screenH);
        final frac =
            (maxHeightFraction ??
                    (screenH >= 800
                        ? 0.34
                        : screenH >= 700
                        ? 0.32
                        : 0.30))
                .clamp(0.22, 0.6);
        final maxH = (bodyH * frac).clamp(96.0, bodyH * 0.6);
        final maxW = (screenW - pad.horizontal - 24).clamp(200.0, 420.0);

        final widthScale = (screenW / 390).clamp(0.82, 1.08);
        final titlePx = (17 * widthScale).clamp(15.0, 20.0);
        final bodyPx = (13 * widthScale).clamp(12.0, 15.0);

        final titleStyle = OnboardingTheme.coachMarkTitle(
          context,
          fontSize: titlePx,
        );
        final descStyle = OnboardingTheme.coachMarkDescription(
          context,
          fontSize: bodyPx,
        );

        final children = <Widget>[];
        if (part != _CoachCopyPart.bodyOnly) {
          children.add(Text(title, style: titleStyle));
        }
        if (part == _CoachCopyPart.both) {
          children.add(const SizedBox(height: 8));
        }
        if (part != _CoachCopyPart.titleOnly) {
          children.add(Text(description, style: descStyle));
        }

        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
            child: Material(
              // Opaque with a thin edge: whatever sits under the bubble
              // (Settings rows, map labels) must never show through the copy.
              color: AppColors.surfaceCardLight,
              elevation: 6,
              shadowColor: Colors.black54,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: AppColors.textPrimaryLight.withValues(alpha: 0.12),
                ),
              ),
              // Padding outside the scroll view so the bottom inset never
              // scrolls away and the last line never looks cut.
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildSwipeHintContent({
    required String title,
    required String description,
    required AxisDirection direction,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildContent(title, description),
        const SizedBox(height: 12),
        _SwipeTrail(direction: direction),
      ],
    );
  }
}
