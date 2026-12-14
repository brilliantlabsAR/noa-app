import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/widgets/candy/candy.dart';

/// The app's centred prompt card: icon, title, message, a full-width primary
/// button and an optional quiet secondary one. Used by the update gate and
/// the Low Power Mode prompt; the caller owns the dimmed barrier around it.
class NoaPromptCard extends StatelessWidget {
  const NoaPromptCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final secondary = secondaryLabel;
    return ConstrainedBox(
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
                Icon(icon, color: AppColors.primary, size: 56),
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
                  style: AppTextStyles.primary(context, fontSize: 14).copyWith(
                    color: AppColors.textPrimaryLight.withValues(alpha: 0.8),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 28),
                // The candy button used across the app.
                SizedBox(
                  width: double.infinity,
                  child: CandyButton(
                    color: AppColors.primary,
                    semanticLabel: primaryLabel,
                    onTap: onPrimary,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        primaryLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title(
                          context,
                          fontSize: 15,
                        ).copyWith(color: AppColors.textOnPrimary),
                      ),
                    ),
                  ),
                ),
                if (secondary != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: onSecondary,
                    child: Text(
                      secondary,
                      style: AppTextStyles.secondary(
                        context,
                        fontSize: 13,
                      ).copyWith(color: AppColors.primary),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
