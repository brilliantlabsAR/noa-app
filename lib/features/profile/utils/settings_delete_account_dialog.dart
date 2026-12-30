import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/api_user_message.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

void showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
  const bgColor = Colors.white;
  const textColor = AppColors.textColorBlack;
  // Deleting the Noa account does not cancel an App Store subscription.
  final appStorePlan = ref.read(noaPlanSummaryProvider);
  final warnAppStore = appStorePlan?.renewsWithAppStore ?? false;
  // Plan could not be loaded (offline, server error): say it in general
  // terms. A server with subscriptions off answers with no plan, not an error.
  final planUnknown = ref.read(noaEntitlementNotifierProvider).hasError;

  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: bgColor,
      titleTextStyle: SettingsTheme.dialogTitle(
        dialogContext,
      ).copyWith(color: textColor, fontSize: 18, fontWeight: FontWeight.w600),
      contentTextStyle: SettingsTheme.dialogBody(dialogContext)
          .copyWith(color: textColor.withValues(alpha: 0.8), fontSize: 14),
      title: Text(
        'Delete Account',
        style: SettingsTheme.dialogTitle(dialogContext),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Are you sure you want to delete your account? This action cannot be undone.',
            style: SettingsTheme.dialogBody(dialogContext)
                .copyWith(fontSize: 12, letterSpacing: 1, height: 1.5),
          ),
          if (warnAppStore || planUnknown) ...[
            const SizedBox(height: 12),
            Text(
              (warnAppStore
                      ? 'Your ${appStorePlan!.title} subscription is billed '
                            'by Apple and keeps renewing after you delete '
                            'your account. '
                      : 'If you subscribed through the App Store, it keeps '
                            'renewing after you delete your account. ') +
                  (isNoaPaywallEnabled
                      ? 'Cancel it first in Manage Subscription.'
                      : 'Cancel it first on your iPhone in Apple '
                            'subscriptions.'),
              style: SettingsTheme.dialogBody(dialogContext).copyWith(
                fontSize: 12,
                letterSpacing: 1,
                height: 1.5,
                color: AppColors.accentColor,
              ),
            ),
          ],
        ],
      ),
      actions: [
        // Apple's subscription sheet exists only on iOS.
        if ((warnAppStore || planUnknown) && isNoaPaywallEnabled)
          TextButton(
            onPressed: () => ref
                .read(appStoreBillingServiceProvider)
                .showManageSubscriptions(),
            child: Text(
              'Manage Subscription',
              style: SettingsTheme.dialogCancel(dialogContext)
                  .copyWith(color: AppColors.primary),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(
            'Cancel',
            style: SettingsTheme.dialogCancel(dialogContext)
                .copyWith(color: textColor),
          ),
        ),
        TextButton(
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await ref.read(appStateManagerProvider.notifier).deleteAccount();
            } catch (e) {
              if (context.mounted) {
                // Server reasons (active subscription, cancellation not
                // confirmed, email failed) are written for the user.
                LocalNotification.showError(
                  userFacingApiMessage(
                    e,
                    options: const ApiUserMessageOptions(
                      fallback: 'Could not delete your account. Try again.',
                    ),
                  ),
                );
              }
            }
          },
          child: Text(
            'Delete Account',
            style: SettingsTheme.destructiveAction(dialogContext),
          ),
        ),
      ],
    ),
  );
}
