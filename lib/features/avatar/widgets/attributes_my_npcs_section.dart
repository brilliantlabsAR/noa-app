import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/api_user_message.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/features/avatar/widgets/my_npc_card.dart';
import 'package:noa/features/avatar/widgets/my_npc_grid_tile.dart';
import 'package:noa/features/shadow/providers/shadow_npc_provider.dart';
import 'package:noa/models/game/player_npc_summary.dart';

/// Attributes “My NPCs” — the NPCs this player created, as a centred
/// collection: one tile sits in the middle, two side by side, three per row
/// after that (same cells as the old Victories grid).
class AttributesMyNpcsSection extends ConsumerWidget {
  const AttributesMyNpcsSection({super.key});

  static const int _maxColumns = 3;
  static const double _crossAxisSpacing = 8;
  static const double _mainAxisSpacing = 10;
  static const double _childAspectRatio = 0.78;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPlayerNpcsProvider);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppTypography.structuralLabel(StatCardConstants.myNpcsHeading),
            textAlign: TextAlign.left,
            style: GrowthHudTheme.summaryHeading(
              context,
              fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
            ),
          ),
          const SizedBox(height: 10),
          async.when(
            data: (rows) {
              // An answered shadow whose name is still owed comes first, as
              // its own row: the "??" tile (its picture once drawn).
              final leading = [
                for (final row in rows)
                  if (row.isAwaitingName)
                    WaitingShadowGridTile(
                      key: ValueKey('shadow-${row.shadowId}'),
                      assetPath: waitingShadowAssetPath(row.shadowId!),
                      imageUrl: row.isReady ? row.imageUrl : null,
                      cacheKey: row.npcId.isEmpty ? null : row.npcId,
                      onTap: () => unawaited(
                        ref.read(shadowNpcProvider.notifier).openFromTap(),
                      ),
                    ),
              ];
              final npcs = [
                for (final row in rows)
                  if (!row.isAwaitingName && row.npcId.isNotEmpty) row,
              ];
              if (npcs.isEmpty && leading.isEmpty) {
                return const _EmptyBody();
              }
              return PlayerNpcGrid(
                npcs: npcs,
                leading: leading,
                onNpcTap: (npc) => unawaited(showMyNpcCard(context, npc)),
              );
            },
            loading: () => const _LoadingBody(),
            error: (error, _) => _ErrorBody(
              message: _errorMessage(error),
              onRetry: () => ref.invalidate(myPlayerNpcsProvider),
            ),
          ),
        ],
      ),
    );
  }

  static String _errorMessage(Object error) => userFacingApiMessage(
    error,
    options: const ApiUserMessageOptions(
      fallback: StatCardConstants.myNpcsLoadFailed,
    ),
  );
}

/// Tiles are always sized for a 3-column grid; `Wrap` centres partial rows,
/// so 1 NPC is centred and 2 sit side by side in the middle. Shared by My
/// NPCs and a friend's card.
class PlayerNpcGrid extends StatelessWidget {
  const PlayerNpcGrid({
    super.key,
    required this.npcs,
    this.onNpcTap,
    this.leading = const [],
  });

  final List<PlayerNpcSummary> npcs;

  /// Tiles drawn first, in the same cells (the waiting shadow's "??").
  final List<Widget> leading;

  /// Null keeps the tiles inert (a friend's NPCs).
  final void Function(PlayerNpcSummary npc)? onNpcTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const columns = AttributesMyNpcsSection._maxColumns;
        const gaps = AttributesMyNpcsSection._crossAxisSpacing * (columns - 1);
        final tileWidth = ((constraints.maxWidth - gaps) / columns).clamp(
          48.0,
          double.infinity,
        );
        final tileHeight =
            tileWidth / AttributesMyNpcsSection._childAspectRatio;

        return Wrap(
          alignment: WrapAlignment.center,
          spacing: AttributesMyNpcsSection._crossAxisSpacing,
          runSpacing: AttributesMyNpcsSection._mainAxisSpacing,
          children: [
            for (final tile in leading)
              SizedBox(width: tileWidth, height: tileHeight, child: tile),
            for (final npc in npcs)
              SizedBox(
                key: ValueKey(npc.npcId),
                width: tileWidth,
                height: tileHeight,
                child: MyNpcGridTile(
                  npc: npc,
                  onTap: onNpcTap == null ? null : () => onNpcTap!(npc),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody();

  @override
  Widget build(BuildContext context) {
    return Text(
      StatCardConstants.myNpcsEmpty,
      textAlign: TextAlign.left,
      style: GrowthHudTheme.summaryBody(
        context,
        fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
      ).copyWith(height: 1.4),
    );
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: GrowthHudTheme.summaryBody(
            context,
            fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
          ).copyWith(height: 1.4),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: onRetry,
          style: TextButton.styleFrom(
            foregroundColor: GrowthHudTheme.cardBlue,
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            AppTypography.structuralLabel(StatCardConstants.myNpcsRetry),
            style: GrowthHudTheme.summaryHeading(
              context,
              fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
            ),
          ),
        ),
      ],
    );
  }
}
