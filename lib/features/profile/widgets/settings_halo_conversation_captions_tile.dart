import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Halo Options: show my words on Halo while I talk to Noa (on by default).
class SettingsHaloConversationCaptionsTile extends StatefulWidget {
  const SettingsHaloConversationCaptionsTile({super.key});

  @override
  State<SettingsHaloConversationCaptionsTile> createState() =>
      _SettingsHaloConversationCaptionsTileState();
}

class _SettingsHaloConversationCaptionsTileState
    extends State<SettingsHaloConversationCaptionsTile> {
  late bool _on;

  @override
  void initState() {
    super.initState();
    try {
      _on = UserPrefs().haloConversationCaptions;
    } catch (_) {
      _on = false;
    }
  }

  Future<void> _set(bool value) async {
    setState(() => _on = value);
    try {
      await UserPrefs().saveHaloConversationCaptions(value);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return SharedWidgetTheme.listTileSurface(
      child: SwitchListTile.adaptive(
        dense: true,
        contentPadding: EdgeInsets.zero,
        value: _on,
        onChanged: _set,
        title: const Text('Show my words on Halo'),
        subtitle: Text(
          'While you talk to Noa, your words replace "Listening" on the '
          'glasses. Latin letters only.',
          style: SettingsTheme.captionSmall(context)
              .copyWith(color: AppColors.textColorGrey),
        ),
      ),
    );
  }
}
