import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';
import 'package:permission_handler/permission_handler.dart';

/// Android-only, user-initiated battery-optimization exemption.
///
/// Improves lock-screen reliability of the Halo foreground service on OEMs
/// with aggressive battery managers. Off by default; the system dialog only
/// appears when the user taps the switch (Play-policy-compliant for
/// companion-device apps).
class SettingsBatteryExemptionTile extends StatefulWidget {
  const SettingsBatteryExemptionTile({super.key});

  @override
  State<SettingsBatteryExemptionTile> createState() =>
      _SettingsBatteryExemptionTileState();
}

class _SettingsBatteryExemptionTileState
    extends State<SettingsBatteryExemptionTile> {
  bool _exempt = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    final status = await Permission.ignoreBatteryOptimizations.status;
    if (!mounted) {
      return;
    }
    setState(() {
      _exempt = status.isGranted;
    });
  }

  Future<void> _onChanged(bool enable) async {
    if (enable) {
      // Fires the system ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS dialog.
      await Permission.ignoreBatteryOptimizations.request();
    } else {
      // Exemption cannot be revoked programmatically — send the user to the
      // app's battery settings.
      await openAppSettings();
    }
    await _refreshStatus();
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return const SizedBox.shrink();
    }

    return SharedWidgetTheme.listTileSurface(
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        leading: const Icon(Icons.battery_saver_outlined, size: 20),
        title: const Text('Unrestricted battery use'),
        subtitle: Text(
          'Keeps Halo conversations reliable while your phone is locked',
          style: SettingsTheme.captionSmall(context)
              .copyWith(color: AppColors.textColorGrey),
        ),
        onTap: () => _onChanged(!_exempt),
        trailing: Switch.adaptive(
          value: _exempt,
          onChanged: _onChanged,
          activeThumbColor: AppColors.primaryColor,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}
