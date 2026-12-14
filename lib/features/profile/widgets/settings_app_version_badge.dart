import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/features/library/ui/pages/developer_tools_page.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// App version label below logout; tap copies to clipboard.
/// 5 quick taps unlocks/toggles Developer Mode, only in debug and `dev`-flavour
/// builds ([developerModeAllowed]); store builds just copy the version.
class SettingsAppVersionBadge extends ConsumerStatefulWidget {
  const SettingsAppVersionBadge({super.key});

  @override
  ConsumerState<SettingsAppVersionBadge> createState() =>
      _SettingsAppVersionBadgeState();
}

class _SettingsAppVersionBadgeState
    extends ConsumerState<SettingsAppVersionBadge> {
  int _tapCount = 0;
  DateTime? _lastTapTime;

  void _handleTap(String versionLabel) {
    final now = DateTime.now();
    if (_lastTapTime != null &&
        now.difference(_lastTapTime!) > const Duration(seconds: 2)) {
      _tapCount = 0;
    }
    _lastTapTime = now;
    _tapCount++;

    if (_tapCount < 3 || !developerModeAllowed) {
      Clipboard.setData(ClipboardData(text: versionLabel));
      if (_tapCount == 1) {
        LocalNotification.showSuccess(
          'Version copied: $versionLabel',
          duration: const Duration(seconds: 2),
        );
      }
    } else if (_tapCount < 5) {
      HapticFeedback.lightImpact();
      final remaining = 5 - _tapCount;
      LocalNotification.showSuccess(
        'Tap $remaining more time${remaining > 1 ? 's' : ''} for Developer Mode',
        duration: const Duration(milliseconds: 1500),
      );
    } else {
      // 5th tap: toggle developer mode
      HapticFeedback.heavyImpact();
      _tapCount = 0;
      final current = ref.read(developerModeUnlockedProvider);
      final next = !current;
      ref.read(developerModeUnlockedProvider.notifier).setUnlocked(next);
      LocalNotification.showSuccess(
        next ? '🛠 Developer Mode Unlocked!' : 'Developer Mode Disabled',
        duration: const Duration(seconds: 3),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final devUnlocked = ref.watch(developerModeUnlockedProvider);

    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox.shrink();
        }
        final info = snapshot.data!;
        final versionLabel = 'v${info.version} (${info.buildNumber})';
        final mutedColor = Colors.black.withValues(alpha: 0.28);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleTap(versionLabel),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    versionLabel,
                    style: SettingsTheme.versionBadge(
                      context,
                      color: mutedColor,
                    ),
                  ),
                ),
              ),
            ),
            if (devUnlocked) ...[
              const SizedBox(height: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                      builder: (_) => const DeveloperToolsPage(),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.islandSurface(context),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.build_circle_outlined,
                        size: 14,
                        color: Colors.black87,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'OPEN DEVELOPER TOOLS',
                        style:
                            SettingsTheme.versionBadge(
                              context,
                              color: Colors.black87,
                            ).copyWith(
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                              fontSize: 11,
                            ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right,
                        size: 14,
                        color: Colors.black54,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
