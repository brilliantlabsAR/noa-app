import 'package:material_ui/material_ui.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';

/// Label + optional helper inside a multi-part settings collapsible.
class SettingsSubsectionHeader extends StatelessWidget {
  const SettingsSubsectionHeader({
    super.key,
    required this.title,
    this.subtitle,
  });

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: SettingsTheme.pickerSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: SettingsTheme.subsectionTitle(context)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: SettingsTheme.caption(context)),
          ],
        ],
      ),
    );
  }
}
