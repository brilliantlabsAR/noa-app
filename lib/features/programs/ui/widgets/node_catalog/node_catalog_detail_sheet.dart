import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/node_config_classes.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/catalog/node_capability_catalog.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/node_catalog/node_catalog_tour_sheet.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/global/overlay_sheet_chrome.dart';

/// One building block in the tutorial catalog: what it does, what it can do,
/// what it needs, and where it fits. Read-only.
Future<void> showNodeCatalogDetailSheet(
  BuildContext context,
  NodeDisplayInfo info,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: ProgramTheme.modalScrim(context),
    builder: (_) => NodeCatalogDetailSheet(info: info),
  );
}

class NodeCatalogDetailSheet extends StatelessWidget {
  const NodeCatalogDetailSheet({super.key, required this.info});

  final NodeDisplayInfo info;

  static const String canDoTitle = 'WHAT IT CAN DO';
  static const String needsTitle = 'WHAT IT NEEDS';
  static const String settingsPrefix = 'You fill in: ';
  static const String bestAfterTitle = 'WORKS BEST';
  static const String backLabel = 'Back';

  /// Readable names for the settings a person types in. Wiring fields (which
  /// earlier step feeds this one, where the result is saved) are left out —
  /// the editor fills those in.
  static const Map<String, String> settingLabels = {
    'url': 'URL',
    'token': 'Access token',
    'method': 'Request method (GET, POST…)',
    'targetLang': 'Target language',
    'fileName': 'File name',
    'webhookUrl': 'Webhook URL',
    'category': 'What to control',
  };

  static const Set<String> _wiringFields = {'saveAs'};

  /// Required settings a person sets themselves, as readable labels.
  static List<String> userSettingsFor(String idName) {
    final canonical = NodeCapabilityCatalog.canonicalType(idName);
    final config = NodeConfigRegistry.getConfig(canonical);
    if (config == null) {
      return const [];
    }
    final wiring = {
      ..._wiringFields,
      ...NodeCapabilityCatalog.slotFieldsFor(canonical),
    };
    return [
      for (final field in config.requiredFields)
        if (!wiring.contains(field)) settingLabels[field] ?? _humanize(field),
    ];
  }

  static String _humanize(String field) {
    final spaced = field.replaceAllMapped(
      RegExp('([a-z])([A-Z])'),
      (m) => '${m[1]} ${m[2]!.toLowerCase()}',
    );
    return spaced.isEmpty
        ? field
        : '${spaced[0].toUpperCase()}${spaced.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final settings = userSettingsFor(info.idName);
    final maxBody = MediaQuery.sizeOf(context).height * 0.6;
    return Align(
      alignment: Alignment.bottomCenter,
      child: OverlaySheetChrome(
        shrinkWrap: true,
        child: Material(
          color: Colors.transparent,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      NodeCatalogIcon(info: info, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              info.displayName,
                              style: AppTypography.pageTitle(
                                context,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              info.category.displayName,
                              style: AppTextStyles.secondary(
                                context,
                                fontSize: 11,
                              ).copyWith(color: info.category.color),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxBody),
                    child: SingleChildScrollView(
                      child: _DetailIsland(info: info, settings: settings),
                    ),
                  ),
                  const SizedBox(height: 12),
                  BaseButton(
                    text: backLabel,
                    width: double.infinity,
                    height: 44,
                    variant: ButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailIsland extends StatelessWidget {
  const _DetailIsland({required this.info, required this.settings});

  final NodeDisplayInfo info;
  final List<String> settings;

  @override
  Widget build(BuildContext context) {
    final body = AppTextStyles.secondary(
      context,
      fontSize: 12,
    ).copyWith(height: 1.4, color: AppColors.islandTextPrimary(context));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.islandSurface(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.overlayBubbleBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(info.description, style: body),
          if (info.tags.isNotEmpty) ...[
            const _SectionLabel(NodeCatalogDetailSheet.canDoTitle),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in info.tags) _TagPill(label: tag, info: info),
              ],
            ),
          ],
          const _SectionLabel(NodeCatalogDetailSheet.needsTitle),
          _NeedRow(
            icon: info.hardwareReq.icon,
            color: info.hardwareReq.color,
            label: info.hardwareReq.label,
          ),
          if (settings.isNotEmpty)
            _NeedRow(
              icon: Icons.tune_rounded,
              color: AppColors.primary,
              label:
                  '${NodeCatalogDetailSheet.settingsPrefix}'
                  '${settings.join(', ')}',
            ),
          if (info.bestPlacedAfter.isNotEmpty) ...[
            const _SectionLabel(NodeCatalogDetailSheet.bestAfterTitle),
            Text(info.bestPlacedAfter, style: body),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text,
        style: AppTypography.statLabel(
          context,
          fontSize: 10,
          color: AppColors.islandTextSecondary(context),
        ).copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.info});

  final String label;
  final NodeDisplayInfo info;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: info.accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppTextStyles.secondary(
          context,
          fontSize: 10,
        ).copyWith(color: info.accentColor, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.secondary(context, fontSize: 12).copyWith(
                height: 1.35,
                color: AppColors.islandTextPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
