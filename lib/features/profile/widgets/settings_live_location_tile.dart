import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/profile/widgets/settings_list_tile.dart';

/// Account Settings row for friend live-location visibility (`locationEnabled`).
///
/// On by default. Location still uploads; when off, friends cannot see you.
class SettingsLiveLocationTile extends ConsumerWidget {
  const SettingsLiveLocationTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      appStateManagerProvider.select((s) => s.locationEnabled),
    );

    final statusLabel = enabled ? 'On' : 'Off';
    final friendsLabel = enabled
        ? 'Friends can see your location'
        : "Friends can't see your location";

    return SettingsListTile(
      title: 'Update for real-time sharing',
      subtitle: 'Live location: $statusLabel · $friendsLabel',
      onTap: () {
        ref.read(appStateManagerProvider.notifier).setLocationEnabled(!enabled);
      },
      showChevron: false,
      suffix: Switch.adaptive(
        value: enabled,
        onChanged: (value) {
          ref.read(appStateManagerProvider.notifier).setLocationEnabled(value);
        },
        activeThumbColor: AppColors.primaryColor,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
