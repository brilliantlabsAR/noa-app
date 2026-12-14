import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/profile/widgets/settings_list_tile.dart';

/// Account Settings row for automatic Halo photos (profile `photoCapture`),
/// worded as what it gives the user: periodic photos become Noa's memory of
/// the day.
///
/// On by default. Off stops the periodic photos only; a photo the user asks
/// about (`request_photo`) is still taken.
class SettingsAutoPhotosTile extends ConsumerWidget {
  const SettingsAutoPhotosTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      liveKitControllerProvider.select((s) => s.photosEnabled),
    );

    void set(bool value) {
      ref
          .read(liveKitControllerProvider.notifier)
          .updatePhotoSettings(enabled: value);
    }

    return SettingsListTile(
      title: 'Remember my day',
      subtitle: enabled
          ? 'On · Noa remembers moments from your day'
          : 'Off · Noa only looks when you ask',
      onTap: () => set(!enabled),
      showChevron: false,
      suffix: Switch.adaptive(
        value: enabled,
        onChanged: set,
        activeThumbColor: AppColors.primaryColor,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
