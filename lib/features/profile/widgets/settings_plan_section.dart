import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_link_row.dart';
import 'package:noa/widgets/collapsible_container.dart';

/// Collapsible Plan section: the current plan, the paywall and subscription
/// management (Apple's, iOS only). Shown only once the server returned a
/// plan, so it is absent wherever the server has subscriptions off.
class SettingsPlanSection extends ConsumerWidget {
  const SettingsPlanSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(noaPlanSummaryProvider);
    if (summary == null) {
      return const SizedBox.shrink();
    }

    return CollapsibleContainer(
      title: 'PLAN',
      initiallyExpanded: false,
      subtitleWhenCollapsed: Text(summary.title),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary.title, style: SettingsTheme.linkTitle(context)),
                  if (summary.detail != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      summary.detail!,
                      style: SettingsTheme.statusLine(
                        context,
                        color: summary.hasPaymentProblem
                            ? AppColors.accentColor
                            : SettingsTheme.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SettingsTheme.sectionDivider(context),
          ],
          SettingsLinkRow(
            title: 'See Plans',
            onTap: () => context.push(RouteConstants.plans),
          ),
          if (summary.isAppStore && isNoaPaywallEnabled) ...[
            SettingsTheme.sectionDivider(context),
            SettingsLinkRow(
              title: 'Manage Subscription',
              trailingIcon: Icons.open_in_new,
              onTap: () => unawaited(
                ref
                    .read(appStoreBillingServiceProvider)
                    .showManageSubscriptions(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
