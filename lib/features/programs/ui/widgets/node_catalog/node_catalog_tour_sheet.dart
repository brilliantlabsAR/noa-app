import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/node_catalog/node_catalog_detail_sheet.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/global/overlay_sheet_chrome.dart';

/// Tutorial-only "MiniApp building blocks" sheet: every step a MiniApp can
/// use, in the same sections and one-line copy as the Add-Step palette
/// ([NodeDisplayRegistry]), as a grid. Tapping a block opens its details.
/// Read-only — nothing here touches a MiniApp.
Future<void> showNodeCatalogTourSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    // Above in-route chrome (the MiniApps search bar), like the other
    // MiniApps sheets — otherwise it covers the Got it button.
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: ProgramTheme.modalScrim(context),
    builder: (_) => const NodeCatalogTourSheet(),
  );
}

class NodeCatalogTourSheet extends StatelessWidget {
  const NodeCatalogTourSheet({super.key});

  /// Whole sheet at most this share of the screen, so the page header
  /// stays visible above it; the grid scrolls inside.
  static const double maxHeightFraction = 0.82;

  static const String title = 'MiniApp building blocks';
  static const String subtitle =
      'A MiniApp chains these steps together. Tap any block to see what it '
      'does and what it needs.';
  static const String doneLabel = 'Got it';

  /// Same sections, in the same order, as the Add-Step palette.
  static List<NodeCategory> get sections => [
    for (final c in NodeCategory.values)
      if (NodeDisplayRegistry.guidedPaletteCategories.contains(c) &&
          NodeDisplayRegistry.getGuidedPaletteNodesByCategory(c).isNotEmpty)
        c,
  ];

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: OverlaySheetChrome(
        shrinkWrap: true,
        child: Material(
          color: Colors.transparent,
          child: SafeArea(
            top: false,
            // Never taller than the screen: on a small phone the grid
            // shrinks and scrolls instead of pushing the button off.
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: media.size.height * maxHeightFraction,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                    child: Text(
                      title,
                      style: AppTypography.pageTitle(context, fontSize: 20),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                    child: Text(
                      subtitle,
                      style: AppTextStyles.secondary(
                        context,
                        fontSize: 12,
                      ).copyWith(height: 1.35),
                    ),
                  ),
                  Flexible(
                    child: SizedBox(
                      // Grid takes whatever the header + button leave.
                      height: double.infinity,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        children: [
                          for (final section in sections)
                            _NodeSection(category: section),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                    child: BaseButton(
                      text: doneLabel,
                      width: double.infinity,
                      height: 44,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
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

class _NodeSection extends StatelessWidget {
  const _NodeSection({required this.category});

  final NodeCategory category;

  @override
  Widget build(BuildContext context) {
    final nodes = NodeDisplayRegistry.getGuidedPaletteNodesByCategory(category);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Row(
              children: [
                Icon(category.icon, color: category.color, size: 14),
                const SizedBox(width: 8),
                Text(
                  category.displayName.toUpperCase(),
                  style: ProgramTheme.panelCategoryHeader(
                    context,
                    color: category.color,
                  ),
                ),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              // Two columns on phones, three when there is room.
              final columns = constraints.maxWidth >= 520 ? 3 : 2;
              const gap = 8.0;
              final tileW =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (i, info) in nodes.indexed)
                    SizedBox(
                      width: tileW,
                      child: _NodeTile(info: info)
                          .animate()
                          .fadeIn(delay: (i * 30).ms, duration: 200.ms),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({required this.info});

  final NodeDisplayInfo info;

  // Fixed two-line slots so every tile in a row is the same height
  // (text scale is forced to 1.0 in main.dart).
  static const double _nameFontSize = 12;
  static const double _nameLineHeight = 1.25;
  static const double _descFontSize = 10;
  static const double _descLineHeight = 1.3;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.islandSurface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(
          color: AppColors.overlayBubbleBorder,
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showNodeCatalogDetailSheet(context, info),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NodeCatalogIcon(info: info),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: _nameFontSize * _nameLineHeight * 2,
                      child: Text(
                        info.displayName,
                        style:
                            AppTextStyles.emphasis(
                              context,
                              fontSize: _nameFontSize,
                            ).copyWith(
                              height: _nameLineHeight,
                              color: AppColors.islandTextPrimary(context),
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: _descFontSize * _descLineHeight * 2,
                child: Text(
                  info.description,
                  style:
                      AppTextStyles.secondary(
                        context,
                        fontSize: _descFontSize,
                      ).copyWith(
                        height: _descLineHeight,
                        color: AppColors.islandTextSecondary(context),
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Block icon in its accent square — same look as the Add-Step palette.
class NodeCatalogIcon extends StatelessWidget {
  const NodeCatalogIcon({super.key, required this.info, this.size = 32});

  final NodeDisplayInfo info;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: info.accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(info.icon, color: info.accentColor, size: size / 2),
    );
  }
}
