import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/cloud_ai_consent_copy.dart';
import 'package:noa/core/constants/legal_urls.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/cloud_ai_consent/providers/cloud_ai_consent_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_list_tile.dart';
import 'package:noa/widgets/cloud_ai_consent_sections.dart';
import 'package:url_launcher/url_launcher.dart';

/// Account settings row "Data sharing": the same three sections as the
/// consent sheet, the Privacy Policy, and "Withdraw and sign out"
/// (App Review 5.1.1(ii): an easy way to withdraw consent).
///
/// A normal Log out never touches consent; only this button clears it.
class CloudAiConsentSettingsTile extends ConsumerWidget {
  const CloudAiConsentSettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SettingsListTile(
      title: CloudAiConsentCopy.settingsTitle,
      subtitle: CloudAiConsentCopy.settingsSubtitle,
      onTap: () => _showDetails(context, ref),
      showChevron: true,
    );
  }

  Future<void> _showDetails(BuildContext context, WidgetRef ref) async {
    final withdraw = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => const _DataSharingSheet(),
    );
    if (withdraw != true || !context.mounted) {
      return;
    }
    final confirmed = await _confirmWithdraw(context);
    if (confirmed != true) {
      return;
    }
    await ref.read(cloudAiConsentProvider.notifier).withdraw();
    await ref.read(appStateManagerProvider.notifier).logout();
  }

  Future<bool?> _confirmWithdraw(BuildContext context) {
    const textColor = AppColors.textColorBlack;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          CloudAiConsentCopy.withdrawConfirmTitle,
          style: SettingsTheme.dialogTitle(dialogContext).copyWith(
            color: textColor,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          CloudAiConsentCopy.withdrawConfirmBody,
          style: SettingsTheme.dialogBody(dialogContext)
              .copyWith(color: textColor, fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              CloudAiConsentCopy.cancelLabel,
              style: SettingsTheme.dialogCancel(dialogContext)
                  .copyWith(color: textColor),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              CloudAiConsentCopy.withdrawConfirmAction,
              style: SettingsTheme.dialogTitle(dialogContext).copyWith(
                color: Colors.red,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DataSharingSheet extends StatelessWidget {
  const _DataSharingSheet();

  Future<void> _openPolicy() async {
    final uri = Uri.parse(LegalUrls.privacyPolicy);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    const textColor = AppColors.textColorBlack;
    final media = MediaQuery.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            20,
            24,
            16 + media.viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                CloudAiConsentCopy.settingsTitle,
                style: SettingsTheme.dialogTitle(context).copyWith(
                  color: textColor,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                CloudAiConsentCopy.intro,
                style: SettingsTheme.dialogBody(context)
                    .copyWith(color: textColor, fontSize: 12.5, height: 1.5),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CloudAiConsentSections(
                        textColor: textColor,
                        compact: true,
                      ),
                      RichText(
                        text: TextSpan(
                          text: CloudAiConsentCopy.privacyPolicyLink,
                          style: SettingsTheme.dialogBody(context).copyWith(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 12,
                            decoration: TextDecoration.underline,
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = _openPolicy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(
                      CloudAiConsentCopy.closeLabel,
                      style: SettingsTheme.dialogCancel(context)
                          .copyWith(color: textColor),
                    ),
                  ),
                  Flexible(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(
                        CloudAiConsentCopy.withdrawLabel,
                        textAlign: TextAlign.end,
                        style: SettingsTheme.dialogTitle(context).copyWith(
                          color: Colors.red,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
