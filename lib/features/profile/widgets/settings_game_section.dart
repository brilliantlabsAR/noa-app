import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/notifications/providers/friend_activity_setting_provider.dart';
import 'package:noa/features/notifications/providers/halo_daily_post_setting_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_list_tile.dart';
import 'package:noa/widgets/collapsible_container.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Collapsible Game section: the game features switch (profile `gameMode`),
/// friend activity alerts and the daily post on Halo.
class SettingsGameSection extends ConsumerWidget {
  const SettingsGameSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gameMode = ref.watch(
      appStateManagerProvider.select((s) => s.gameMode),
    );
    return CollapsibleContainer(
      title: 'GAME',
      initiallyExpanded: false,
      body: Column(
        children: [
          SettingsListTile(
            title: 'Game features',
            subtitle: gameMode ? 'On' : 'Off',
            showChevron: false,
            onTap: () {
              ref.read(appStateManagerProvider.notifier).setGameMode(!gameMode);
            },
            suffix: Switch.adaptive(
              value: gameMode,
              onChanged: (value) {
                ref.read(appStateManagerProvider.notifier).setGameMode(value);
              },
              activeThumbColor: AppColors.primaryColor,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          SettingsTheme.sectionDivider(context),
          const _FriendActivityTile(),
          SettingsTheme.sectionDivider(context),
          const _HaloDailyPostTile(),
        ],
      ),
    );
  }
}

/// Friend activity alerts (level-ups, PvP results) on or off.
/// The value lives on the server; it is read when Settings shows it.
class _FriendActivityTile extends ConsumerWidget {
  const _FriendActivityTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ServerSwitchTile(
      title: 'Friend activity',
      setting: ref.watch(friendActivitySettingProvider),
      retry: () => ref.invalidate(friendActivitySettingProvider),
      save: (v) => ref.read(friendActivitySettingProvider.notifier).set(v),
    );
  }
}

/// One public post a day on Halo (Posts & Chat). Replies and DMs to you
/// always show; this is only the daily community post.
class _HaloDailyPostTile extends ConsumerWidget {
  const _HaloDailyPostTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ServerSwitchTile(
      title: 'Daily post on Halo',
      setting: ref.watch(haloDailyPostSettingProvider),
      retry: () => ref.invalidate(haloDailyPostSettingProvider),
      save: (v) => ref.read(haloDailyPostSettingProvider.notifier).set(v),
    );
  }
}

/// A switch whose value lives on the server: On / Off, "Loading…", or
/// "Couldn't load. Tap to retry."; a failed save says so.
class _ServerSwitchTile extends StatelessWidget {
  const _ServerSwitchTile({
    required this.title,
    required this.setting,
    required this.retry,
    required this.save,
  });

  final String title;
  final AsyncValue<bool> setting;
  final VoidCallback retry;
  final Future<void> Function(bool enabled) save;

  @override
  Widget build(BuildContext context) {
    final value = setting.value;
    final String subtitle;
    if (value != null) {
      subtitle = value ? 'On' : 'Off';
    } else if (setting.hasError) {
      subtitle = "Couldn't load. Tap to retry.";
    } else {
      subtitle = 'Loading…';
    }
    return SettingsListTile(
      title: title,
      subtitle: subtitle,
      showChevron: false,
      onTap: () {
        if (value == null) {
          if (setting.hasError) {
            retry();
          }
          return;
        }
        _save(!value);
      },
      suffix: Switch.adaptive(
        value: value ?? false,
        onChanged: value == null ? null : _save,
        activeThumbColor: AppColors.primaryColor,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Future<void> _save(bool enabled) async {
    try {
      await save(enabled);
    } catch (_) {
      LocalNotification.showError("Couldn't save. Try again.");
    }
  }
}
