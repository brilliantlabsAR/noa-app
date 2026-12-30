import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/core/utils/quota_display.dart';
import 'package:noa/core/utils/subscription_access.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// Deduped "Daily limit reached" prompt. Never links to web payment (App
/// Store 3.1.1, Play payments); upgrades go through the in-app paywall only.
class SubscriptionLimitPrompt {
  SubscriptionLimitPrompt._();

  static bool _shownWhileBlocked = false;

  /// Call when the client is no longer blocked so the dialog can show again.
  static void notifyAccessUnblocked() {
    _shownWhileBlocked = false;
  }

  /// Shows the limit dialog once per blocked stretch (unless [force]).
  ///
  /// Pass [ref.read] from a [Ref] or [WidgetRef] (same pattern as TimezoneService).
  static Future<void> showIfNeeded(
    T Function<T>(ProviderListenable<T>) read, {
    bool force = false,
  }) async {
    final quota = read(quotaNotifierProvider);

    if (!force && !isClientQuotaBlocked(quota: quota)) {
      notifyAccessUnblocked();
      return;
    }

    if (!force && _shownWhileBlocked) {
      return;
    }
    _shownWhileBlocked = true;

    await showSubscriptionLimitDialog();
  }
}

/// AlertDialog: today's allowance is used, when it resets. Actions: Dismiss,
/// Open Settings (quota gauge), and See plans when the server sells plans.
Future<void> showSubscriptionLimitDialog() {
  final resetPhrase = quotaResetCaption();
  final resetLower = resetPhrase[0].toLowerCase() + resetPhrase.substring(1);
  return _showLimitDialog(
    title: 'Daily limit reached',
    body: "You have used today's allowance. It $resetLower.",
    paidPlansAdd: 'more usage',
    openSettings: true,
  );
}

/// A note ended because the free plan limits its length.
Future<void> showFreeNoteLimitDialog({required Duration maxLength}) {
  return _showLimitDialog(
    title: 'Your note ended',
    body:
        'Notes on the free plan can be up to ${maxLength.inMinutes} minutes. '
        'Noa is saving this one.',
    paidPlansAdd: 'longer notes and more usage',
    openSettings: false,
  );
}

/// What a paid plan adds, for an account known to be free. A purchase is only
/// asked for where this build sells plans to this account.
String? _paidPlansLine(NoaEntitlement? plan, String add) {
  if (plan == null || !plan.isFree) {
    return null;
  }
  return isNoaPaywallEnabled && !plan.blocksPurchase
      ? 'Subscribe for $add.'
      : 'Noa Plus and Noa Pro include $add.';
}

Future<void> _showLimitDialog({
  required String title,
  required String body,
  required String paidPlansAdd,
  required bool openSettings,
}) async {
  final context = app_router.RouterConfig.rootNavigatorKey.currentContext;
  if (context == null || !context.mounted) {
    return;
  }

  const bgColor = Colors.white;
  const textColor = AppColors.textColorBlack;

  // Plans only where the server has them on (view-only on Android).
  final container = ProviderScope.containerOf(context, listen: false);
  final canSeePlans = container.read(noaPlanSummaryProvider) != null;
  final paidPlans = _paidPlansLine(
    container.read(noaEntitlementNotifierProvider).value,
    paidPlansAdd,
  );

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: bgColor,
      titleTextStyle: SettingsTheme.dialogTitle(
        dialogContext,
      ).copyWith(color: textColor, fontSize: 18, fontWeight: FontWeight.w600),
      contentTextStyle: SettingsTheme.dialogBody(dialogContext)
          .copyWith(color: textColor.withValues(alpha: 0.8), fontSize: 14),
      title: Text(title, style: SettingsTheme.dialogTitle(dialogContext)),
      content: Text(
        paidPlans == null ? body : '$body $paidPlans',
        style: SettingsTheme.dialogBody(dialogContext)
            .copyWith(fontSize: 12, letterSpacing: 1, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(
            'Dismiss',
            style: SettingsTheme.dialogCancel(dialogContext)
                .copyWith(color: textColor),
          ),
        ),
        if (openSettings)
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              container.read(settingsOverlayOpenProvider.notifier).open();
            },
            child: Text(
              'Open Settings',
              style: SettingsTheme.dialogCancel(dialogContext)
                  .copyWith(color: textColor),
            ),
          ),
        if (canSeePlans)
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              context.push(RouteConstants.plans);
            },
            child: Text(
              'See plans',
              style: SettingsTheme.dialogCancel(dialogContext)
                  .copyWith(color: AppColors.primary),
            ),
          ),
      ],
    ),
  );
}
