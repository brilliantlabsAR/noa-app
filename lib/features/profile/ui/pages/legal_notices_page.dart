import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/legal_attribution_constants.dart';
import 'package:noa/core/constants/map_style_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_link_row.dart';
import 'package:noa/widgets/top_title_bar.dart';
import 'package:url_launcher/url_launcher.dart';

/// In-app legal / third-party notices (Settings → About).
///
/// Layout matches [RegulatoryPage]. Includes MaxMind GeoLite attribution for
/// LiveKit geo-routing and the world map's OpenStreetMap credit (the
/// map itself also shows it, see MapCreditChip).
class LegalNoticesPage extends StatelessWidget {
  const LegalNoticesPage({super.key});

  Future<void> _openUrl(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final subHeadingStyle = AppTypography.sectionTitle(
      context,
      fontSize: 14,
    ).copyWith(color: AppColors.textSecondary(context));

    return Scaffold(
      backgroundColor: AppColors.surfaceCardLight,
      appBar: topTitleBar(context, 'LEGAL NOTICES'),
      body: Padding(
        padding: const EdgeInsets.only(left: 42, right: 42),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppTypography.structuralLabel('Third-party data'),
                style: subHeadingStyle,
              ),
              const SizedBox(height: 16),
              Text(
                'MaxMind GeoLite',
                style: AppTypography.body(context, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'We use GeoLite data by MaxMind to map IP addresses to '
                'locations so LiveKit can route you to a nearby site.',
                style: AppTypography.body(context),
              ),
              const SizedBox(height: 16),
              // Exact EULA §3 attribution wording.
              Text(
                LegalAttributionConstants.maxMindGeoLiteAttribution,
                style: AppTypography.body(context),
              ),
              const SizedBox(height: 24),
              SettingsTheme.sectionDivider(context),
              SettingsLinkRow(
                title: 'MaxMind',
                trailingIcon: Icons.open_in_new,
                onTap: () => _openUrl(LegalAttributionConstants.maxMindUrl),
              ),
              SettingsTheme.sectionDivider(context),
              SettingsLinkRow(
                title: 'GeoLite End User License Agreement',
                trailingIcon: Icons.open_in_new,
                onTap: () =>
                    _openUrl(LegalAttributionConstants.maxMindGeoLiteEulaUrl),
              ),
              const SizedBox(height: 32),
              Text(
                'OpenStreetMap',
                style: AppTypography.body(context, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'The world map uses map data from OpenStreetMap, available '
                'under the Open Database License, in the OpenMapTiles format.',
                style: AppTypography.body(context),
              ),
              const SizedBox(height: 16),
              Text(
                MapStyleConstants.creditText,
                style: AppTypography.body(context),
              ),
              const SizedBox(height: 24),
              SettingsTheme.sectionDivider(context),
              SettingsLinkRow(
                title: 'OpenStreetMap copyright and license',
                trailingIcon: Icons.open_in_new,
                onTap: () => _openUrl(MapStyleConstants.creditUrl),
              ),
              SettingsTheme.sectionDivider(context),
              SettingsLinkRow(
                title: 'OpenMapTiles',
                trailingIcon: Icons.open_in_new,
                onTap: () =>
                    _openUrl(LegalAttributionConstants.openMapTilesUrl),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
