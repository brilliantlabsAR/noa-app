import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/widgets/noa_plan_card.dart';

/// What Noa Plus and Noa Pro include, where the app sells nothing (Android):
/// no prices, no purchase, no link out and no text pointing elsewhere to buy.
class NoaPlanInfoSection extends StatelessWidget {
  const NoaPlanInfoSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final tier in const [NoaPlanTier.plus, NoaPlanTier.pro]) ...[
          NoaPlanCard.info(tier: tier),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// An App Store plan seen on Android, where Apple's subscription settings
/// are not available.
class NoaAppleBilledNote extends StatelessWidget {
  const NoaAppleBilledNote({super.key, required this.entitlement});

  final NoaEntitlement entitlement;

  @override
  Widget build(BuildContext context) {
    if (!entitlement.isAppStore) {
      return const SizedBox.shrink();
    }
    return Text(
      'This plan is billed by Apple. Manage or cancel it on your iPhone in '
      'Settings > Apple Account > Subscriptions.',
      textAlign: TextAlign.center,
      style: AppTypography.bodySmall(context)
          .copyWith(color: AppColors.textColorGrey, height: 1.45),
    );
  }
}
