import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/game/providers/play_hub_pending_provider.dart';
import 'package:noa/core/theme/app_typography.dart';

/// People hub sections: friends, chats with them, and connections (the
/// circle sits at the top of Connections).
enum PlayHubTab { friends, chats, connections }

extension PlayHubTabLabel on PlayHubTab {
  String get label => switch (this) {
    PlayHubTab.friends => 'Friends',
    PlayHubTab.chats => 'Chats',
    PlayHubTab.connections => 'Connections',
  };
}

class PlayHubTabs extends ConsumerWidget {
  const PlayHubTabs({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final PlayHubTab selected;
  final ValueChanged<PlayHubTab> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dots = {
      PlayHubTab.friends: ref.watch(playHubFriendsPendingProvider),
      PlayHubTab.chats: ref.watch(playHubChatsPendingProvider),
      PlayHubTab.connections: ref.watch(playHubConnectionsPendingProvider),
    };
    // Each tab is as wide as its word, all in one size: three equal slots
    // cut "Connections" short or shrank it beside the others. On a narrow
    // phone the whole row scales down together, never one word alone.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tab in PlayHubTab.values) ...[
            if (tab != PlayHubTab.values.first) const SizedBox(width: 8),
            _TabChip(
              label: tab.label,
              selected: tab == selected,
              dot: dots[tab] ?? false,
              onTap: () {
                if (tab == selected) {
                  return;
                }
                HapticFeedback.selectionClick();
                onSelected(tab);
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// One tab: a filled chip when selected (the Challenge button's look), a
/// quiet outlined one otherwise, with the red dot of the People tile before its word
/// when the tab has something new.
class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.dot,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected
        ? AppColors.textOnPrimary
        : AppColors.textPrimary(context);
    return Semantics(
      button: true,
      selected: selected,
      label: dot ? '$label, new' : label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary
                : AppColors.islandSurface(context),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : AppColors.overlayBubbleBorder.withValues(alpha: 0.18),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot) ...[const _Dot(), const SizedBox(width: 6)],
              Text(
                label,
                maxLines: 1,
                style: AppTypography.body(
                  context,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The same red dot as the People tile, before the name of a tab that has something
/// new. Tabs are words only: three icons beside three words crowded the bar
/// and cut "Connections" short.
class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
    );
  }
}
