import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';

/// Selectable plan on the paywall, priced as the App Store sells it, or a
/// plain description of the plan where nothing is sold ([NoaPlanCard.info]).
class NoaPlanCard extends StatelessWidget {
  NoaPlanCard({
    super.key,
    required NoaPlanOffer offer,
    required this.selected,
    required this.onTap,
    this.badge,
  }) : tier = offer.plan.tier,
       period = offer.plan.period,
       price = offer.product.displayPrice;

  /// What the plan includes, with no price and nothing to select (Android).
  const NoaPlanCard.info({super.key, required this.tier})
    : period = NoaBillingPeriod.monthly,
      price = null,
      selected = false,
      onTap = null,
      badge = null;

  final NoaPlanTier tier;
  final NoaBillingPeriod period;

  /// Store price, e.g. `$11.99`; null hides the price row.
  final String? price;
  final bool selected;

  /// Null for a card that cannot be selected; it shows no radio.
  final VoidCallback? onTap;

  /// Short tag next to the name, e.g. `Current plan`.
  final String? badge;

  static String titleFor(NoaPlanTier tier) => NoaPlanLabels.tierName(tier);

  static String periodSuffix(NoaBillingPeriod period) {
    return switch (period) {
      NoaBillingPeriod.monthly => '/ month',
      NoaBillingPeriod.yearly => '/ year',
    };
  }

  static String _description(NoaPlanTier tier) {
    return switch (tier) {
      NoaPlanTier.plus =>
        'The best AI models with realtime voice and deep personalization. '
            'Remembers the last month.',
      NoaPlanTier.pro =>
        'Everything in Noa Plus with 5x the usage and unlimited memory.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Colors.black.withValues(alpha: 0.87);
    const muted = AppColors.textColorGrey;
    final price = this.price;

    return Material(
      color: AppColors.surfaceCardLight,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : AppColors.textColorLightGray,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    titleFor(tier),
                    maxLines: 1,
                    style: AppTextStyles.title(
                      context,
                      fontSize: 15,
                    ).copyWith(color: textColor),
                  ),
                  const SizedBox(width: 8),
                  // The plan name keeps one line; a long badge gives way.
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: badge == null
                          ? const SizedBox.shrink()
                          : _Badge(text: badge!),
                    ),
                  ),
                  if (onTap != null)
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textColorLightGray,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _description(tier),
                style: AppTypography.bodySmall(context)
                    .copyWith(color: muted, height: 1.4),
              ),
              if (price != null) ...[
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.textColorLightGray),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    const Spacer(),
                    Text(
                      price,
                      style: AppTypography.bodySmall(context).copyWith(
                        color: textColor,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      periodSuffix(period),
                      style: AppTypography.bodySmall(
                        context,
                      ).copyWith(color: textColor, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.bodySmall(context).copyWith(
          color: AppColors.primary,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
