import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/firmware_versions.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Dev Tools: skip Halo firmware mismatch → forced OTA.
///
/// Default OFF — production connect behavior unchanged. When ON, experimental
/// or mismatched FW can connect; Lua script upload still runs. Honored in any
/// build while Developer Mode is unlocked
/// ([DeviceFirmwareVersions.isHaloFirmwareCheckBypassed]).
class HaloFirmwareCheckBypassSwitch extends StatefulWidget {
  const HaloFirmwareCheckBypassSwitch({super.key});

  @override
  State<HaloFirmwareCheckBypassSwitch> createState() =>
      _HaloFirmwareCheckBypassSwitchState();
}

class _HaloFirmwareCheckBypassSwitchState
    extends State<HaloFirmwareCheckBypassSwitch> {
  late bool _bypassOn;

  @override
  void initState() {
    super.initState();
    _bypassOn = UserPrefs().haloFirmwareCheckBypass;
  }

  Future<void> _apply(bool enabled) async {
    if (enabled == _bypassOn) {
      return;
    }
    await UserPrefs().saveHaloFirmwareCheckBypass(enabled);
    setState(() {
      _bypassOn = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Skip Halo firmware check',
                    style: TextStyle(
                      fontFamily: AppFonts.pixel,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textColorBlack,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _bypassOn
                        ? 'ON — connect will not force OTA. Device FW may differ '
                              'from bundled ${DeviceFirmwareVersions.haloFirmwareVersion}. '
                              'Engineering only. Off while Developer Mode is off.'
                        : 'OFF (default) — mismatch still forces OTA to bundled '
                              '${DeviceFirmwareVersions.haloFirmwareVersion}.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textColorGrey,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: _bypassOn,
              onChanged: _apply,
              activeThumbColor: const Color(0xFF00E676),
              activeTrackColor: const Color(0xFF00E676).withValues(alpha: 0.3),
              inactiveThumbColor: Colors.grey,
              inactiveTrackColor: Colors.grey.withValues(alpha: 0.3),
            ),
          ],
        ),
      ],
    );
  }
}
