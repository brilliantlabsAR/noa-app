import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/legal_urls.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:url_launcher/url_launcher.dart';

/// Links under the plans: Restore and Manage Subscription (App Store only,
/// when [onRestore] and [onManage] are given), Terms of Use and Privacy.
class NoaPlanLinks extends StatelessWidget {
  const NoaPlanLinks({super.key, this.onRestore, this.onManage});

  final VoidCallback? onRestore;
  final VoidCallback? onManage;

  static Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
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
          if (onManage != null) ...[
            TextButton(
              onPressed: onRestore,
              child: Text('Restore Purchases', style: style),
            ),
            TextButton(
              onPressed: onManage,
              child: Text('Manage Subscription', style: style),
            ),
          ],
          TextButton(
            onPressed: () => _open(LegalUrls.termsOfService),
            child: Text('Terms of Use', style: style),
          ),
          TextButton(
            onPressed: () => _open(LegalUrls.privacyPolicy),
            child: Text('Privacy Policy', style: style),
          ),
        ],
      ),
    );
  }
}
