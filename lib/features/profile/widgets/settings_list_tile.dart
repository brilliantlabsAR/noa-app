import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';

/// Settings row tile (tappable list style).
///
/// Sizes to content so title/subtitle are not clipped (pixel fonts need room).
class SettingsListTile extends StatelessWidget {
  const SettingsListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.suffix,
    required this.onTap,
    this.titleColor,
    this.height,
    this.showChevron = true,
  });

  final String title;
  final String? subtitle;
  final Widget? suffix;
  final VoidCallback onTap;
  final Color? titleColor;

  /// Optional minimum row height. Content may grow taller when subtitle wraps.
  final double? height;
  final bool showChevron;

  static const _textHeightBehavior = TextHeightBehavior(
    applyHeightToFirstAscent: true,
    applyHeightToLastDescent: true,
  );

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.only(right: 16, top: 12, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  softWrap: true,
                  textHeightBehavior: _textHeightBehavior,
                  style: SettingsTheme.listTileTitle(
                    context,
                    color: titleColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    softWrap: true,
                    textHeightBehavior: _textHeightBehavior,
                    style: SettingsTheme.listTileSubtitle(context),
                  ),
                ],
              ],
            ),
          ),
          if (suffix != null)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: suffix!,
            ),
          if (showChevron && suffix == null)
            const Padding(
              padding: EdgeInsets.only(left: 8, top: 2),
              child: _SettingsChevron(),
            ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: height == null
            ? row
            : ConstrainedBox(
                constraints: BoxConstraints(minHeight: height!),
                child: row,
              ),
      ),
    );
  }
}

class _SettingsChevron extends StatelessWidget {
  const _SettingsChevron();

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/chevron-right.svg',
      width: 8,
      height: 12,
    );
  }
}
