import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';

/// Top-right run control on a step screen: play, or while the mini app is
/// running a turning ring with a stop square, so the run is visible and can
/// be stopped instead of the button just refusing.
///
/// Always [size] square, so the ring never clips on short title rows.
class StepRunButton extends StatelessWidget {
  const StepRunButton({
    super.key,
    required this.isRunning,
    required this.onRun,
    required this.onStop,
  });

  final bool isRunning;
  final VoidCallback onRun;
  final VoidCallback onStop;

  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: isRunning
            ? Tooltip(
                key: const ValueKey('stop'),
                message: GuidedUiStrings.stopRunTooltip,
                child: InkResponse(
                  radius: size / 2,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onStop();
                  },
                  child: const Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      ),
                      Icon(
                        Icons.stop_rounded,
                        size: 14,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              )
            : IconButton(
                key: const ValueKey('run'),
                onPressed: onRun,
                icon: const Icon(Icons.play_circle_outline_rounded, size: 24),
                color: AppColors.primary,
                padding: EdgeInsets.zero,
                tooltip: GuidedUiStrings.testRunTooltip,
              ),
      ),
    );
  }
}
