import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Small "Game off" tag on what the player still opens with game features
/// off (profile `gameMode`): their Attributes, a friend's card. Nothing
/// while game features are on.
class GameOffBadge extends ConsumerWidget {
  const GameOffBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gameOn = ref.watch(appStateManagerProvider.select((s) => s.gameMode));
    if (gameOn) {
      return const SizedBox.shrink();
    }
    final color = AppColors.textSecondary(context);
    return Semantics(
      label: 'Game features are off',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videogame_asset_off_outlined, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              AppTypography.structuralLabel('Game off'),
              style: AppTypography.caption(context)
                  .copyWith(fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
