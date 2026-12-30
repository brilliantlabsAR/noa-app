import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';

/// The account's current paid plan on the paywall, or a note that it is
/// billed outside the App Store.
class NoaCurrentPlanBanner extends StatelessWidget {
  const NoaCurrentPlanBanner({super.key, required this.entitlement});

  final NoaEntitlement entitlement;

  @override
  Widget build(BuildContext context) {
    final textColor = Colors.black.withValues(alpha: 0.87);
    final problem =
        entitlement.hasPaymentProblem || entitlement.billingConflict;
    final accent = problem ? AppColors.accentColor : AppColors.primary;
    final detail = entitlement.billingConflict
        ? 'Your account has more than one active subscription. Please contact '
              'support so you are not charged twice.'
        : entitlement.canBuyInApp
        ? NoaPlanLabels.statusLine(entitlement)
        : isNoaPlansViewOnly
        ? 'Your plan is billed outside the app.'
        : 'Your plan is billed outside the App Store. Manage it where you '
              'subscribed.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent, width: 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            problem ? Icons.error_outline : Icons.verified_outlined,
            color: accent,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your plan: ${NoaPlanLabels.planName(entitlement)}',
                  style: AppTextStyles.title(
                    context,
                    fontSize: 13,
                  ).copyWith(color: textColor),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    detail,
                    style: AppTypography.bodySmall(context)
                        .copyWith(color: AppColors.textColorGrey, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
