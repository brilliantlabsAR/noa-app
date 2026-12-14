import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';

/// Consistent tappable row for About / legal links.
class SettingsLinkRow extends StatelessWidget {
  const SettingsLinkRow({
    super.key,
    required this.title,
    required this.onTap,
    this.trailingIcon = Icons.chevron_right,
  });

  final String title;
  final VoidCallback onTap;
  final IconData trailingIcon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(title, style: SettingsTheme.linkTitle(context)),
              ),
              if (trailingIcon == Icons.open_in_new)
                Icon(
                  trailingIcon,
                  size: 18,
                  color: SettingsTheme.muted(context),
                )
              else
                SvgPicture.asset(
                  'assets/icons/chevron-right.svg',
                  width: 8,
                  height: 12,
                  colorFilter: ColorFilter.mode(
                    SettingsTheme.muted(context),
                    BlendMode.srcIn,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
