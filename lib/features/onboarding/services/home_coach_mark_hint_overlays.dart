part of 'package:noa/features/onboarding/services/home_coach_mark_service.dart';

/// Full-screen dim + copy, forwards horizontal drags to the shell [PageController]
/// so the user can change tabs while guidance is visible (unlike tutorial_coach_mark).
class _SwipeHintPassthroughOverlay extends StatelessWidget {
  const _SwipeHintPassthroughOverlay({
    required this.pageController,
    required this.hintCard,
    required this.onSkip,
  });

  final PageController pageController;
  final Widget hintCard;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
            ),
          ),
          Center(
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: hintCard,
              ),
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (details) {
                final c = pageController;
                if (c.hasClients) {
                  c.position.moveTo(c.offset - details.delta.dx, clamp: true);
                }
              },
              onHorizontalDragEnd: (details) {
                final c = pageController;
                if (!c.hasClients || c.page == null) {
                  return;
                }
                final v = details.primaryVelocity ?? 0;
                final cur = c.page!;
                final target = v < -300
                    ? (cur + 1)
                          .floor()
                          .clamp(0, HeaderBrandConstants.miniAppPageIndex)
                          .toInt()
                    : v > 300
                    ? (cur - 1)
                          .ceil()
                          .clamp(0, HeaderBrandConstants.miniAppPageIndex)
                          .toInt()
                    : cur
                          .round()
                          .clamp(0, HeaderBrandConstants.miniAppPageIndex)
                          .toInt();
                c.animateToPage(
                  target,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              },
            ),
          ),
          TourOverlaySkipButton(onPressed: onSkip),
        ],
      ),
    );
  }
}

class _SwipeTrail extends StatefulWidget {
  const _SwipeTrail({required this.direction});

  final AxisDirection direction;

  @override
  State<_SwipeTrail> createState() => _SwipeTrailState();
}

class _SwipeTrailState extends State<_SwipeTrail>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLeft = widget.direction == AxisDirection.left;
    final trailColor = Colors.white.withValues(alpha: 0.85);

    return SizedBox(
      height: 22,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_controller.value);
          final shift = (t - 0.5) * 36;
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Align(
                alignment: Alignment.center,
                child: Container(
                  width: 96,
                  height: 2,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
              Transform.translate(
                offset: Offset(isLeft ? -shift : shift, 0),
                child: Align(
                  alignment: Alignment.center,
                  child: Icon(
                    isLeft ? Icons.chevron_left : Icons.chevron_right,
                    size: 22,
                    color: trailColor,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Dim + copy for map pinch teaching. Map pinches pass through; Skip does not.
class _MapPinchHintPassthroughOverlay extends ConsumerWidget {
  const _MapPinchHintPassthroughOverlay({
    required this.title,
    required this.description,
    required this.hintCard,
    required this.pinchTogether,
  });

  final String title;
  final String description;
  final Widget hintCard;
  final bool pinchTogether;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.70)),
            ),
          ),
          IgnorePointer(
            child: Align(
              alignment: Alignment.topCenter,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 48, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      hintCard,
                      const SizedBox(height: 16),
                      CoachPinchHint(pinchTogether: pinchTogether),
                      const SizedBox(height: 8),
                      Text(
                        pinchTogether
                            ? 'Pinch two fingers together on the map'
                            : 'Spread two fingers apart on the map',
                        textAlign: TextAlign.center,
                        style: OnboardingTheme.coachMarkSkip(context)
                            .copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          TourOverlaySkipButton(
            onPressed: () {
              HomeCoachMarkService.dismissActiveSwipeHint();
              ref.read(onboardingJourneyProvider.notifier).skipCurrentStep();
            },
          ),
        ],
      ),
    );
  }
}

/// Dim + copy for Growth HUD teaching. Gestures reach the sheet below.
///
/// Dim and copy are [IgnorePointer] so HUD swipes / taps work — never absorb
/// the screen. Only the late SKIP takes taps.
class _AttributesHudHintPassthroughOverlay extends StatelessWidget {
  const _AttributesHudHintPassthroughOverlay({
    required this.hintCard,
    required this.shownAt,
    this.swipeDirection,
    this.onSkip,
  });

  final Widget hintCard;
  final AxisDirection? swipeDirection;
  final VoidCallback? onSkip;
  final DateTime shownAt;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 36, 20, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          hintCard,
                          if (swipeDirection != null) ...[
                            const SizedBox(height: 16),
                            CoachSwipeTrail(direction: swipeDirection!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (onSkip != null)
            TourOverlaySkipButton(onPressed: onSkip!, since: shownAt),
        ],
      ),
    );
  }
}
