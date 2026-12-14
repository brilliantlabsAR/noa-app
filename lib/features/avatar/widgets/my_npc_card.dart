import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/api_error_codes.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/api_user_message.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/avatar/utils/npc_place_label.dart';
import 'package:noa/features/avatar/widgets/my_npc_grid_tile.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/models/game/player_npc_summary.dart';
import 'package:noa/widgets/components/base_context_menu.dart';

final _log = Logger('MyNpcCard');

/// Opens the owner's card for one of their created NPCs: full art, name,
/// message and where it stands. Pushed on the root navigator so it sits
/// above the Attributes HUD (the map's NPC card is drawn under it).
Future<void> showMyNpcCard(BuildContext context, PlayerNpcSummary npc) {
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: npc.name,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, _, _) => MyNpcCard(npc: npc),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Same look as the map's NPC card (gradient, big portrait, white card),
/// with owner content instead of Talk: message, location and ⋯ Delete.
class MyNpcCard extends ConsumerStatefulWidget {
  const MyNpcCard({super.key, required this.npc});

  final PlayerNpcSummary npc;

  @override
  ConsumerState<MyNpcCard> createState() => _MyNpcCardState();
}

class _MyNpcCardState extends ConsumerState<MyNpcCard> {
  final GlobalKey _menuKey = GlobalKey();
  bool _deleting = false;

  PlayerNpcSummary get _npc => widget.npc;

  /// Server `poi_name`, shortened; null hides the location line.
  String? get _locationLine => npcPlaceLabel(_npc.poiName);

  void _close() {
    Navigator.of(context).maybePop();
  }

  bool get _canShowOnMap => _npc.lat != null && _npc.long != null;

  /// Close the card and Attributes, then
  /// fly the Local map to this NPC. A tap away on the map returns to me.
  void _showOnMap() {
    final lat = _npc.lat;
    final lng = _npc.long;
    if (lat == null || lng == null) {
      return;
    }
    HapticFeedback.selectionClick();
    _close();
    ref.read(growthHudOpenProvider.notifier).close();
    ref
        .read(mapNavigateProvider.notifier)
        .navigateTo(
          MapNavPoint(
            lat,
            lng,
            npcPin: MapNavNpcPin(
              npcId: _npc.npcId,
              name: _npc.name,
              imageUrl: _npc.isReady ? _npc.imageUrl : null,
            ),
          ),
        );
  }

  void _showMenu() {
    final box = _menuKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    HapticFeedback.mediumImpact();
    BaseContextMenu.show(
      context: context,
      position: Offset(
        topLeft.dx + box.size.width,
        topLeft.dy + box.size.height,
      ),
      items: [
        BaseContextMenuItem(
          label: StatCardConstants.myNpcDeleteMenu,
          icon: Icons.delete_outline,
          isDestructive: true,
          onTap: () => unawaited(_confirmDelete()),
        ),
      ],
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          StatCardConstants.myNpcDeleteTitle,
          style: AppTypography.sectionTitle(dialogContext)
              .copyWith(color: AppColors.textColorBlack),
        ),
        content: Text(
          StatCardConstants.myNpcDeleteBody(_npc.name),
          style: AppTypography.body(
            dialogContext,
            fontSize: 12,
            color: AppColors.textColorBlack,
          ).copyWith(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              StatCardConstants.myNpcDeleteCancel,
              style: AppTypography.body(
                dialogContext,
                color: AppColors.textColorBlack,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              StatCardConstants.myNpcDeleteConfirm,
              style: AppTypography.body(
                dialogContext,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _delete();
    }
  }

  Future<void> _delete() async {
    setState(() => _deleting = true);
    try {
      await ref.read(gameRepositoryProvider).deletePlayerNpc(_npc.npcId);
      _dropDeletedNpc();
      showAppToast(StatCardConstants.myNpcDeleted, kind: AppToastKind.success);
    } catch (e) {
      // The grid only lists the caller's own NPCs, so not-found means it is
      // already gone (another device, moderation): clear it like a delete.
      if (e is ApiException && e.errorCode == ApiErrorCodes.playerNpcNotFound) {
        _log.info('delete ${_npc.npcId}: already gone on the server');
        _dropDeletedNpc();
        showAppToast(userFacingApiMessage(e));
        return;
      }
      _log.warning('delete ${_npc.npcId} failed: $e');
      showAppToast(
        userFacingApiMessage(
          e,
          options: const ApiUserMessageOptions(
            fallback: StatCardConstants.myNpcDeleteFailed,
          ),
        ),
        kind: AppToastKind.error,
      );
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  /// Removes the NPC from My NPCs and the local map, then closes the card.
  void _dropDeletedNpc() {
    ref.invalidate(myPlayerNpcsProvider);
    unawaited(
      ref.read(mapPresenceProvider.notifier).removeLocalNpc(_npc.npcId),
    );
    if (mounted) {
      _close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final availH = constraints.maxHeight;
        final availW = constraints.maxWidth;
        final topGap = media.padding.top + 56;
        final avatarSize = (availH * 0.38)
            .clamp(120.0, 340.0)
            .clamp(0.0, math.max(0.0, availH - topGap - 160))
            .toDouble();
        final cardMargin = (availW * 0.03).clamp(8.0, 16.0).toDouble();
        final cardPadH = (availW * 0.05).clamp(12.0, 24.0).toDouble();
        final cardPadV = (availH * 0.018).clamp(10.0, 20.0).toDouble();
        final nameFontSize = (availH * 0.032).clamp(18.0, 28.0).toDouble();
        final bodyFontSize = (availH * 0.015).clamp(10.0, 14.0).toDouble();
        final sectionGap = (availH * 0.018).clamp(8.0, 20.0).toDouble();

        return Material(
          color: Colors.transparent,
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        WorldTheme.profileGradientTop,
                        WorldTheme.profileGradientBottom,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    children: [
                      SizedBox(height: topGap),
                      MyNpcPortrait(npc: _npc, size: avatarSize),
                      Container(
                        margin: EdgeInsets.fromLTRB(
                          cardMargin,
                          0,
                          cardMargin,
                          media.padding.bottom + 24,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: cardPadH,
                          vertical: cardPadV,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: _buildInfo(
                          nameFontSize: nameFontSize,
                          bodyFontSize: bodyFontSize,
                          sectionGap: sectionGap,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: media.padding.top + 8,
                right: 12,
                child: InkWell(
                  onTap: _close,
                  customBorder: const CircleBorder(),
                  child: Ink(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfo({
    required double nameFontSize,
    required double bodyFontSize,
    required double sectionGap,
  }) {
    final message = _npc.message.trim();
    final locationLine = _locationLine;
    final helpedLine = helpedCountLabel(_npc.helpedCount);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _npc.name,
                style: WorldTheme.friendProfileName(
                  context,
                  fontSize: nameFontSize,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (StatCardConstants.myNpcDeleteEnabled) ...[
              const SizedBox(width: 8),
              GestureDetector(
                key: _menuKey,
                onTap: _deleting ? null : _showMenu,
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SquareDot(),
                      SizedBox(width: 5),
                      _SquareDot(),
                      SizedBox(width: 5),
                      _SquareDot(),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        if (message.isNotEmpty) ...[
          SizedBox(height: sectionGap),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: WorldTheme.profileChallengeQuoteBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              message,
              style: WorldTheme.friendProfileQuote(
                context,
                fontSize: bodyFontSize,
              ),
            ),
          ),
        ],
        if (locationLine != null) ...[
          SizedBox(height: sectionGap),
          InkWell(
            onTap: _canShowOnMap ? _showOnMap : null,
            borderRadius: BorderRadius.circular(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Pin icon: tap = go there on the map.
                Icon(
                  Icons.location_on_outlined,
                  size: bodyFontSize + 4,
                  color: AppColors.textSecondary(context)
                      .withValues(alpha: 0.7),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    locationLine,
                    style: WorldTheme.friendProfileChallengeQuote(
                      context,
                      fontSize: bodyFontSize * 0.9,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (helpedLine != null) ...[
          SizedBox(height: sectionGap),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Same muted row as the place line above.
              Icon(
                Icons.favorite_border,
                size: bodyFontSize + 4,
                color: AppColors.textSecondary(context).withValues(alpha: 0.7),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  helpedLine,
                  style: WorldTheme.friendProfileChallengeQuote(
                    context,
                    fontSize: bodyFontSize * 0.9,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (_deleting) ...[
          SizedBox(height: sectionGap),
          const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ],
      ],
    );
  }
}

/// Hard-cornered pixel dot of the ⋯ menu, as on the map card.
class _SquareDot extends StatelessWidget {
  const _SquareDot();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 8,
      height: 8,
      child: ColoredBox(color: Colors.black),
    );
  }
}
