import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/features/onboarding/journey/onboarding_stuck_policy.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/onboarding/theme/onboarding_theme.dart';

/// Top-right overlay Skip. Place as a direct [Stack] child.
///
/// Tours are not skippable up front — Skip fades in once the user has sat on
/// the step for [OnboardingStuckPolicy.dwellFail], so a gesture that will not
/// register can never strand them. Timed from when the journey entered the
/// step, not from this overlay: a re-shown hint (wrong-way pinch) must not
/// restart the wait. Hints outside the journey steps (Attributes tour) pass
/// their own [since].
class TourOverlaySkipButton extends ConsumerStatefulWidget {
  const TourOverlaySkipButton({super.key, required this.onPressed, this.since});

  final VoidCallback onPressed;

  /// When the wait started. Defaults to the journey step's entry time.
  final DateTime? since;

  @override
  ConsumerState<TourOverlaySkipButton> createState() =>
      _TourOverlaySkipButtonState();
}

class _TourOverlaySkipButtonState extends ConsumerState<TourOverlaySkipButton> {
  Timer? _revealTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    final enteredAt =
        widget.since ?? ref.read(onboardingJourneyProvider).stepEnteredAt;
    final waited = enteredAt == null
        ? Duration.zero
        : DateTime.now().difference(enteredAt);
    final remaining = OnboardingStuckPolicy.dwellFail - waited;
    if (remaining <= Duration.zero) {
      _visible = true;
      return;
    }
    _revealTimer = Timer(remaining, () {
      if (mounted) {
        setState(() => _visible = true);
      }
    });
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_visible,
        child: AnimatedOpacity(
          opacity: _visible ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: TextButton(
                onPressed: widget.onPressed,
                child: Text(
                  kTourOverlaySkipLabel,
                  style: OnboardingTheme.coachMarkSkip(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
