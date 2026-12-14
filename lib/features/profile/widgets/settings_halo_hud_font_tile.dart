import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/halo_hud_font.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/display_pan/theme/display_pan_theme.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Halo Options: on-glass HUD text size (8–16, default 8).
class SettingsHaloHudFontTile extends ConsumerStatefulWidget {
  const SettingsHaloHudFontTile({super.key});

  @override
  ConsumerState<SettingsHaloHudFontTile> createState() =>
      _SettingsHaloHudFontTileState();
}

class _SettingsHaloHudFontTileState
    extends ConsumerState<SettingsHaloHudFontTile> {
  late int _size;

  @override
  void initState() {
    super.initState();
    try {
      _size = UserPrefs().haloHudFontSize;
    } catch (_) {
      _size = HaloHudFont.defaultSize;
    }
  }

  Future<void> _apply(int next) async {
    final clamped = HaloHudFont.clamp(next);
    if (clamped == _size) {
      return;
    }
    setState(() {
      _size = clamped;
    });
    try {
      await UserPrefs().saveHaloHudFontSize(clamped);
    } catch (_) {}
    if (!mounted) {
      return;
    }
    ref
        .read(deviceControllerProvider.notifier)
        .scheduleHaloHudFontSize(clamped);
  }

  @override
  Widget build(BuildContext context) {
    const titleColor = AppColors.textColorBlack;
    const subtitleColor = AppColors.textColorGrey;

    return SharedWidgetTheme.listTileSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'HUD TEXT SIZE',
            style: DisplayPanTheme.sectionLabel(context)
                .copyWith(fontSize: 11, color: titleColor, letterSpacing: 1),
          ),
          const SizedBox(height: 4),
          Text(
            'On-glass text · 8–16 · default ${HaloHudFont.defaultSize}',
            style: SettingsTheme.captionSmall(context)
                .copyWith(color: subtitleColor),
          ),
          Row(
            children: [
              SizedBox(
                width: 14,
                child: Text(
                  '${HaloHudFont.minSize}',
                  style: DisplayPanTheme.axisLabel(context).copyWith(
                    color: AppColors.primaryColorDark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: AppColors.primaryColorDark,
                    inactiveTrackColor: AppColors.primaryColorDark.withValues(
                      alpha: 0.2,
                    ),
                    thumbColor: AppColors.primaryColorDark,
                    overlayColor: AppColors.primaryColorDark.withValues(
                      alpha: 0.15,
                    ),
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                    showValueIndicator: ShowValueIndicator.never,
                  ),
                  child: Slider(
                    min: HaloHudFont.minSize.toDouble(),
                    max: HaloHudFont.maxSize.toDouble(),
                    value: _size.toDouble(),
                    // No divisions — same as display pan (avoids overlay crash).
                    onChanged: (v) {
                      _apply(v.round());
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 34,
                child: Text(
                  '$_size',
                  textAlign: TextAlign.right,
                  style: DisplayPanTheme.axisLabel(context).copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textColorBlack,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
