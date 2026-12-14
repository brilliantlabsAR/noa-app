import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/constants/legal_urls.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/billing/utils/noa_billing_messages.dart';
import 'package:noa/features/billing/widgets/noa_current_plan_banner.dart';
import 'package:noa/features/billing/widgets/noa_plan_offers_section.dart';
import 'package:noa/widgets/global/app_background.dart';
import 'package:url_launcher/url_launcher.dart';

/// App Store paywall for Noa Plus and Noa Pro (iOS).
class NoaPlansPage extends ConsumerStatefulWidget {
  const NoaPlansPage({super.key});

  @override
  ConsumerState<NoaPlansPage> createState() => _NoaPlansPageState();
}

class _NoaPlansPageState extends ConsumerState<NoaPlansPage> {
  NoaBillingPeriod _period = NoaBillingPeriod.monthly;
  NoaPlanTier _tier = NoaPlanTier.pro;
  bool _seeded = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    // Open on the plan the account already has.
    ref.listenManual(noaEntitlementNotifierProvider, (previous, next) {
      final current = next.value?.currentProduct;
      if (_seeded || current == null) {
        return;
      }
      _seeded = true;
      setState(() {
        _period = current.period;
        _tier = current.tier;
      });
    }, fireImmediately: true);
  }

  NoaEntitlement? get _entitlement =>
      ref.read(noaEntitlementNotifierProvider).value;

  Future<void> _subscribe(NoaPlanOffer offer, String token) async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await ref
        .read(appStoreBillingServiceProvider)
        .buy(offer.plan.id, appAccountToken: token);
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _message = NoaBillingMessages.afterPurchase(result, _entitlement);
    });
  }

  Future<void> _restore() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    String message;
    try {
      final result = await ref.read(appStoreBillingServiceProvider).restore();
      await ref.read(noaEntitlementNotifierProvider.notifier).refresh();
      message = NoaBillingMessages.afterRestore(result, _entitlement);
    } catch (_) {
      message = 'Could not reach the App Store. Please try again.';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  Future<void> _open(Uri uri) async {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Colors.black.withValues(alpha: 0.87);
    final offersAsync = ref.watch(noaPlanOffersProvider);
    final entitlementAsync = ref.watch(noaEntitlementNotifierProvider);
    final entitlement = entitlementAsync.value;
    final canBuy = !(entitlement?.blocksPurchase ?? false);

    return Scaffold(
      backgroundColor: AppBackground.baseColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => context.pop(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Choose your plan',
                    style: AppTextStyles.title(
                      context,
                      fontSize: 20,
                    ).copyWith(color: textColor),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Noa Standard is free and remembers the last 3 days. '
                    'Upgrade for more usage, the best AI models and longer '
                    'memory.',
                    style: AppTypography.bodySmall(context)
                        .copyWith(color: AppColors.textColorGrey),
                  ),
                  if (entitlement != null &&
                      (entitlement.isPaid || entitlement.billingConflict)) ...[
                    const SizedBox(height: 16),
                    NoaCurrentPlanBanner(entitlement: entitlement),
                  ],
                  if (canBuy) ...[
                    const SizedBox(height: 16),
                    SegmentedButton<NoaBillingPeriod>(
                      segments: const [
                        ButtonSegment(
                          value: NoaBillingPeriod.monthly,
                          label: Text('Monthly'),
                        ),
                        ButtonSegment(
                          value: NoaBillingPeriod.yearly,
                          label: Text('Yearly'),
                        ),
                      ],
                      selected: {_period},
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: AppColors.primary,
                        selectedForegroundColor: AppColors.textOnPrimary,
                        foregroundColor: textColor,
                      ),
                      onSelectionChanged: (s) =>
                          setState(() => _period = s.first),
                    ),
                    const SizedBox(height: 16),
                    offersAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (_, _) => _unavailable(context),
                      data: (offers) => offers.offers.isEmpty
                          ? _unavailable(context)
                          : NoaPlanOffersSection(
                              offers: offers,
                              entitlement: entitlementAsync,
                              tier: _tier,
                              period: _period,
                              busy: _busy,
                              onTierSelected: (tier) =>
                                  setState(() => _tier = tier),
                              onSubscribe: _subscribe,
                              onRetryPlan: () => ref.invalidate(
                                noaEntitlementNotifierProvider,
                              ),
                            ),
                    ),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _message!,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodySmall(context)
                          .copyWith(color: textColor),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _links(context),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _unavailable(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Text(
        'Plans are not available right now. Please try again later.',
        textAlign: TextAlign.center,
        style: AppTypography.bodySmall(context)
            .copyWith(color: AppColors.textColorGrey),
      ),
    );
  }

  Widget _links(BuildContext context) {
    // Same white surface as the plan cards: the page background is blue, so
    // blue text straight on it was unreadable.
    final style = AppTypography.bodySmall(
      context,
    ).copyWith(color: AppColors.primaryColorDark, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          TextButton(
            onPressed: _busy ? null : _restore,
            child: Text('Restore Purchases', style: style),
          ),
          TextButton(
            onPressed: () => ref
                .read(appStoreBillingServiceProvider)
                .showManageSubscriptions(),
            child: Text('Manage Subscription', style: style),
          ),
          TextButton(
            onPressed: () => _open(Uri.parse(LegalUrls.termsOfService)),
            child: Text('Terms of Use', style: style),
          ),
          TextButton(
            onPressed: () => _open(Uri.parse(LegalUrls.privacyPolicy)),
            child: Text('Privacy Policy', style: style),
          ),
        ],
      ),
    );
  }
}
