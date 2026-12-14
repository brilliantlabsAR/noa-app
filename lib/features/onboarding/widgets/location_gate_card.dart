import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/onboarding/constants/location_permission_copy.dart';

/// Full-screen location rationale card (when-in-use gate).
class LocationGateCard extends StatelessWidget {
  const LocationGateCard({
    super.key,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.requesting,
    required this.onPrimaryPressed,
    required this.onCheckAgain,
    required this.onNotNow,
  });

  final String title;
  final String message;
  final String buttonLabel;
  final bool requesting;
  final VoidCallback onPrimaryPressed;
  final VoidCallback onCheckAgain;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.72),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCardLight,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          color: AppColors.primary,
                          size: 56,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.title(
                            context,
                            fontSize: 20,
                          ).copyWith(color: AppColors.textPrimaryLight),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.primary(context, fontSize: 14)
                              .copyWith(
                                color: AppColors.textPrimaryLight.withValues(
                                  alpha: 0.8,
                                ),
                                height: 1.45,
                              ),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.textOnPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: requesting ? null : onPrimaryPressed,
                            child: requesting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: AppColors.textOnPrimary,
                                    ),
                                  )
                                : Text(buttonLabel),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: onCheckAgain,
                          child: Text(
                            LocationPermissionCopy.checkAgain,
                            style: AppTextStyles.secondary(
                              context,
                              fontSize: 13,
                            ).copyWith(color: AppColors.primary),
                          ),
                        ),
                        TextButton(
                          onPressed: requesting ? null : onNotNow,
                          child: Text(
                            LocationPermissionCopy.notNow,
                            style:
                                AppTextStyles.secondary(
                                  context,
                                  fontSize: 13,
                                ).copyWith(
                                  color: AppColors.textPrimaryLight.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
