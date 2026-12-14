import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/models/game/encounter_models.dart';
import 'package:noa/features/game/providers/outcome_avatar_provider.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/overlay/theme/overlay_theme.dart';
import 'package:noa/features/overlay/widgets/shared/encounter_opponent_avatar.dart';
import 'package:noa/widgets/global/header_system.dart';

/// Centralized avatar display slot that renders the correct image
/// based on the current interaction mode:
///
/// | Mode                             | Rendered image                         |
/// |----------------------------------|----------------------------------------|
/// | Genesis active                   | Embryo stage PNG                        |
/// | Encounter intro / opponentReveal | Opponent `RemoteNetworkImage`         |
/// | PvP resume, phase 0 (player)     | Current user avatar bytes               |
/// | PvP resume, phase 2 (opponent)   | Opponent `RemoteNetworkImage`         |
/// | Encounter combat / victory/defeat | Opponent image                         |
/// | None active                      | SizedBox.shrink()                      |
///
/// This replaces the old [EncounterAvatarLayer] and the Genesis embryo rendering
/// that was spread across `global_chat_overlay.dart`.
class InteractiveAvatarDisplay extends ConsumerWidget {
  /// If true, the avatar is rendered smaller and offset (used during combat HUD animations).
  final bool compact;

  const InteractiveAvatarDisplay({super.key, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final encounterStatus = ref.watch(
      encounterControllerProvider.select((s) => s.status),
    );
    final showingGenesis = ref.watch(chatOverlayShowingQuestionnaireProvider);
    final embryoStage = ref.watch(chatOverlayDisplayedEmbryoStageProvider);

    final bounds = ref.watch(pageBoundsProvider);
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    final safeBottom = media.padding.bottom;
    final headerBottom =
        bounds.headerRect?.bottom ??
        HeaderSystem.calculateTotalHeaderHeight(context);

    const bubbleHeight = 56.0;
    const headerToBubbleGap = 8.0;
    const chatBubbleToAvatarGap = 12.0;
    final slotTop =
        headerBottom + headerToBubbleGap + bubbleHeight + chatBubbleToAvatarGap;

    final navTop = bounds.navVisibleTop;
    final double slotBottom;
    if (navTop != null && navTop.isFinite) {
      slotBottom =
          (screenHeight - navTop).clamp(0.0, double.infinity) + safeBottom;
    } else {
      slotBottom = 80.0 + safeBottom;
    }

    // ── Genesis: show embryo ─────────────────────────────────────────────────
    if (encounterStatus == EncounterStatus.idle && showingGenesis) {
      final stage = embryoStage.clamp(0, GenesisV3Steps.maxEmbryoDisplayStage);
      return _positioned(
        top: slotTop,
        bottom: slotBottom,
        compact: compact,
        child: Image.asset(
          'assets/images/embryo/stage_$stage.png',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        ),
      );
    }

    // ── Encounter is idle: nothing to show ───────────────────────────────────
    if (encounterStatus == EncounterStatus.idle) {
      return const SizedBox.shrink();
    }

    final opponent = ref.watch(
      encounterControllerProvider.select((s) => s.data?.opponent),
    );
    final imageUrl = opponent?.imageUrl;
    final emoji = opponent?.emoji;
    // NPC (non-PvP) portraits never fall back to the embryo.
    final opponentIsNpc = !ref.watch(
      encounterControllerProvider.select((s) => s.isPvp),
    );

    // ── Victory / Defeat: centralized avatar switch ───────────────────────────
    // outcomeShowPlayerProvider is flipped by EncounterOutcomeWidget at the
    // right moment (_exitBadge or _onNpcLineTypingComplete).
    if (encounterStatus == EncounterStatus.victory ||
        encounterStatus == EncounterStatus.defeat) {
      final showPlayer = ref.watch(outcomeShowPlayerProvider);
      // Ending pose for a PvP opponent, from the opponent's side: they won
      // when the viewer lost. A tie, an NPC, or a pose that fails to load
      // keeps the fight image.
      final isDraw = ref.watch(
        encounterControllerProvider.select((s) => s.pvpDraw),
      );
      final opponentWon = encounterStatus == EncounterStatus.defeat && !isDraw;
      final poseUrl = opponentIsNpc || isDraw
          ? null
          : opponent?.poseUrl(
              opponentWon
                  ? EncounterOpponent.poseWin
                  : EncounterOpponent.poseLose,
            );
      final Widget opponentWidget = EncounterOpponentAvatar(
        key: ValueKey('outcome_opponent_${poseUrl != null ? 'pose' : 'base'}'),
        avatarUrl:
            poseUrl ?? imageUrl ?? AvatarConstants.pvcNpcDefaultAvatarAsset,
        fallbackUrl: poseUrl != null
            ? (imageUrl ?? opponent?.fallbackImageUrl)
            : opponent?.fallbackImageUrl,
        isNpc: opponentIsNpc,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        fallback: _buildEmojiOrFallback(context, emoji),
      );

      Widget playerWidget;
      final playerBytes = ref.watch(cachedAvatarBytesProvider).value;
      if (playerBytes != null && playerBytes.isNotEmpty) {
        playerWidget = Image.memory(
          key: const ValueKey('outcome_player'),
          playerBytes,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        );
      } else {
        // Fallback to embryo if player bytes not loaded
        final stage = embryoStage.clamp(
          0,
          GenesisV3Steps.maxEmbryoDisplayStage,
        );
        playerWidget = Image.asset(
          key: const ValueKey('outcome_player_embryo'),
          'assets/images/embryo/stage_$stage.png',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        );
      }

      return _positioned(
        top: slotTop,
        bottom: slotBottom,
        compact: compact,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: showPlayer ? playerWidget : opponentWidget,
        ),
      );
    }

    // ── Combat: show opponent ─────────────────────────────────────────────────
    if (encounterStatus != EncounterStatus.combat) {
      return const SizedBox.shrink();
    }

    final child = EncounterOpponentAvatar(
      avatarUrl: imageUrl ?? AvatarConstants.pvcNpcDefaultAvatarAsset,
      fallbackUrl: opponent?.fallbackImageUrl,
      isNpc: opponentIsNpc,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
      fallback: _buildEmojiOrFallback(context, emoji),
    );

    return _positioned(
      top: slotTop,
      bottom: slotBottom,
      compact: compact,
      child: child,
    );
  }

  Widget _buildEmojiOrFallback(BuildContext context, String? emoji) {
    if (emoji != null && emoji.isNotEmpty) {
      return Center(
        child: Text(
          emoji,
          style: OverlayTheme.revealName(context).copyWith(
            fontSize: 96,
            letterSpacing: 0,
            fontWeight: FontWeight.normal,
          ),
        ),
      );
    }
    return Image.asset(
      AvatarConstants.embryoAsset(AvatarConstants.maxEmbryoStageAssetIndex),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );
  }

  Widget _positioned({
    required double top,
    required double bottom,
    required bool compact,
    required Widget child,
  }) {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      top: compact ? top + 50 : top,
      bottom: compact ? bottom - 50 : bottom,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: AnimatedScale(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            scale: compact ? 0.8 : 1.0,
            child: Column(mainAxisSize: MainAxisSize.min, children: [child]),
          ),
        ),
      ),
    );
  }
}
