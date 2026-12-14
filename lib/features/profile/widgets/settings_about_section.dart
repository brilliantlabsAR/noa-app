import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/legal_urls.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/onboarding/ui/pages/regulatory_page.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/ui/pages/legal_notices_page.dart';
import 'package:noa/services/safety_service.dart';
import 'package:noa/features/profile/widgets/settings_link_row.dart';
import 'package:noa/widgets/collapsible_container.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Collapsible About section (Support, Privacy, Terms, Regulatory, Legal
/// notices).
class SettingsAboutSection extends ConsumerWidget {
  const SettingsAboutSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CollapsibleContainer(
      title: 'ABOUT',
      initiallyExpanded: false,
      body: Column(
        children: [
          SettingsLinkRow(
            title: 'Contact Support',
            trailingIcon: Icons.mail_outline,
            onTap: () => unawaited(_contactSupport(context, ref)),
          ),
          SettingsTheme.sectionDivider(context),
          SettingsLinkRow(
            title: 'Privacy Policy',
            trailingIcon: Icons.open_in_new,
            onTap: () async {
              try {
                await launchUrl(
                  Uri.parse(LegalUrls.privacyPolicy),
                  mode: LaunchMode.externalApplication,
                );
              } catch (_) {}
            },
          ),
          SettingsTheme.sectionDivider(context),
          SettingsLinkRow(
            title: 'Terms & Conditions',
            trailingIcon: Icons.open_in_new,
            onTap: () async {
              try {
                await launchUrl(
                  Uri.parse(LegalUrls.termsOfService),
                  mode: LaunchMode.externalApplication,
                );
              } catch (_) {}
            },
          ),
          SettingsTheme.sectionDivider(context),
          SettingsLinkRow(
            title: 'Regulatory',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => const RegulatoryPage(),
                ),
              );
            },
          ),
          SettingsTheme.sectionDivider(context),
          SettingsLinkRow(
            title: 'Legal Notices',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => const LegalNoticesPage(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Opens a mail to the support address (server value, else the default),
/// with the app version in the subject.
Future<void> _contactSupport(BuildContext context, WidgetRef ref) async {
  final email = await ref.read(safetyServiceProvider).supportEmail();
  var subject = 'Noa support';
  try {
    final info = await PackageInfo.fromPlatform();
    subject = 'Noa support (${info.version}+${info.buildNumber})';
  } catch (_) {}
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    query: 'subject=${Uri.encodeComponent(subject)}',
  );
  try {
    final opened = await launchUrl(uri);
    if (!opened && context.mounted) {
      showToast('Email us at $email', context);
    }
  } catch (_) {
    if (context.mounted) {
      showToast('Email us at $email', context);
    }
  }
}
