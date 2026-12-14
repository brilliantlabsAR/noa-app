import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_choice.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/billing/widgets/noa_plan_card.dart';

/// Plan cards, the Subscribe button and the renewal terms for one billing
/// period.
class NoaPlanOffersSection extends StatelessWidget {
  const NoaPlanOffersSection({
    super.key,
    required this.offers,
    required this.entitlement,
    required this.tier,
    required this.period,
    required this.busy,
    required this.onTierSelected,
    required this.onSubscribe,
    required this.onRetryPlan,
  });

  final NoaPlanOffers offers;
  final AsyncValue<NoaEntitlement?> entitlement;
  final NoaPlanTier tier;
  final NoaBillingPeriod period;
  final bool busy;
  final ValueChanged<NoaPlanTier> onTierSelected;
  final void Function(NoaPlanOffer offer, String appAccountToken) onSubscribe;
  final VoidCallback onRetryPlan;

  @override
  Widget build(BuildContext context) {
    final account = entitlement.value;
    final selected = offers.find(tier, period);
    final suffix = NoaPlanCard.periodSuffix(period);
    final every = period == NoaBillingPeriod.monthly ? 'month' : 'year';
    final choice = NoaPlanChoice(
      selected: selected?.plan,
      entitlement: account,
      priceLabel: '${selected?.product.displayPrice ?? ''} $suffix',
      busy: busy,
    );
    final loadingPlan = entitlement.isLoading && account == null;
    final token = account?.appAccountToken;
    final muted = AppTypography.bodySmall(context)
        .copyWith(color: AppColors.textColorGrey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in const [NoaPlanTier.plus, NoaPlanTier.pro])
          if (offers.find(t, period) case final offer?) ...[
            NoaPlanCard(
              offer: offer,
              selected: t == tier,
              badge: NoaPlanChoice.badgeFor(offer.plan, account),
              onTap: () => onTierSelected(t),
            ),
            const SizedBox(height: 12),
          ],
        if (entitlement.hasError && account == null) ...[
          Text(
            'Could not load your current plan.',
            textAlign: TextAlign.center,
            style: muted,
          ),
          TextButton(onPressed: onRetryPlan, child: const Text('Try again')),
          const SizedBox(height: 4),
        ],
        SizedBox(
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textOnPrimary,
              disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
              disabledForegroundColor: AppColors.textOnPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: choice.canSubscribe && selected != null && token != null
                ? () => onSubscribe(selected, token)
                : null,
            child: busy || loadingPlan
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.textOnPrimary,
                    ),
                  )
                : Text(choice.buttonLabel, textAlign: TextAlign.center),
          ),
        ),
        if (selected != null && !choice.isCurrent && !choice.isScheduled) ...[
          const SizedBox(height: 10),
          Text(
            'Billed ${selected.product.displayPrice} every $every to your '
            'Apple Account. Renews automatically unless cancelled at least '
            '24 hours before the end of the current period. Manage or cancel '
            'any time in Settings > Apple Account > Subscriptions.',
            textAlign: TextAlign.center,
            style: muted.copyWith(fontSize: 11, height: 1.45),
          ),
        ],
      ],
    );
  }
}
