import 'package:material_ui/material_ui.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/ui/widgets/program_author_artwork.dart';
import 'package:noa/features/programs/utils/program_store_install_status.dart';
import 'package:noa/widgets/global/header_system.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

/// Which tab context a mini-app grid card is shown in.
enum ProgramGridCardMode { library, store }

/// Layout constants for the LAB mini-app list: one candy row per app.
abstract final class ProgramMiniAppGridLayout {
  /// Coloured face of a row.
  static const double rowFaceHeight = 50;

  /// The darker strip under the face, as on the Home dock's candy tiles.
  static const double rowEdge = 5;

  /// Face + edge: one row's height.
  static const double rowHeight = rowFaceHeight + rowEdge;

  static const double rowSpacing = 8;

  /// Side margin of the list: a little wider than the Library / Store toggle.
  static const double sidePadding = 16;

  // ── Vertical rhythm ────────────────────────────────────────────────────
  // The page is full-bleed, so these are absolute: the status bar and the
  // header band the logo sits in, then the toggle, then the apps. The toggle
  // floats and the list scrolls under it, the header and the status bar.

  /// Gap under the logo before the Library / Store row. The toggle sits under
  /// the logo, not against it — 2 read as crowding the LAB mark.
  static const double tabsTopGap = 14;

  /// The toggle's own height — the shared sliding pill.
  static const double tabsHeight = SlidingPillSegmentedControl.height;

  /// Gap between the toggle and the first row of mini apps.
  static const double tabsToGridGap = 10;

  /// Top of the floating Library / Store row.
  static double tabsTop(BuildContext context) =>
      HeaderSystem.calculateTotalHeaderHeight(context) + tabsTopGap;

  /// Where the first row starts: clear of the floating toggle.
  static double gridTopPadding(BuildContext context) =>
      tabsTop(context) + tabsToGridGap;

  /// From the screen bottom to the top of the 🏠 · search · → bar.
  static double bottomChromeHeight(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return padding.bottom +
        GrowthHudLayoutConstants.chatInputBottomMargin +
        HomeCandyTile.height +
        16;
  }
}

/// Shared list delegate: one full-width candy row per mini app.
SliverGridDelegate programMiniAppGridDelegate(BuildContext context) {
  return const SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 1,
    mainAxisSpacing: ProgramMiniAppGridLayout.rowSpacing,
    mainAxisExtent: ProgramMiniAppGridLayout.rowHeight,
  );
}

/// One mini app as a candy row: artwork on the left,
/// the name, and its likes in a pill on the right, on a coloured face with a
/// darker bottom edge like the Home dock's tiles.
class ProgramGridCard extends StatelessWidget {
  const ProgramGridCard({
    super.key,
    required this.program,
    required this.mode,
    this.colorIndex = 0,
    this.isRunning = false,
    this.isLoading = false,
    this.isError = false,
    this.onTap,
    this.onLongPress,
    this.artworkHeroTag,
    this.tag,
  });

  final Program program;

  /// A small chip left of the likes pill ("Update", "Unavailable").
  final Widget? tag;

  /// Library only: lets the artwork fly into the run popup. Store cards pass
  /// null — two Heroes with one tag on screen would break the flight.
  final Object? artworkHeroTag;
  final ProgramGridCardMode mode;

  /// Position in the list: picks the row colour, so neighbours differ.
  final int colorIndex;
  final bool isRunning;
  final bool isLoading;
  final bool isError;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  static const Color _likeHeartRed = Color(0xFFE53935);
  static const double _radius = 14;

  /// Row colours in turn: (face tint, bottom edge).
  static const List<(Color, Color)> _rowColors = [
    (AppColors.candyYellow, AppColors.candyPink),
    (AppColors.candyPurple, AppColors.candyPurple),
    (AppColors.candyBlue, AppColors.candyBlue),
  ];

  Widget _heroWrapped(Widget art) {
    final tag = artworkHeroTag;
    return tag == null ? art : Hero(tag: tag, child: art);
  }

  @override
  Widget build(BuildContext context) {
    final isActive = isRunning || isLoading;
    final isBlocked =
        program.parentUnpublished && mode == ProgramGridCardMode.library;
    final (tint, edgeColor) = _rowColors[colorIndex % _rowColors.length];
    final face = Color.lerp(tint, AppColors.surfaceCardLight, 0.72)!;
    const faceHeight = ProgramMiniAppGridLayout.rowFaceHeight;
    // Fits inside the face's border: the whole head shows, the character
    // standing on the bottom edge.
    const artworkSize = faceHeight - 3;
    final faceShape = BorderRadius.circular(_radius);
    final faceBorder = Border.all(
      color: AppColors.overlayBubbleBorder,
      width: 1.5,
    );

    final cardBody = _PressInRow(
      pressable: !isBlocked && onTap != null,
      onTap: isBlocked ? null : onTap,
      onLongPress: onLongPress,
      // The darker bottom edge.
      edge: DecoratedBox(
        decoration: BoxDecoration(
          color: edgeColor,
          borderRadius: faceShape,
          border: faceBorder,
        ),
      ),
      face: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: face,
                borderRadius: faceShape,
                border: faceBorder,
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  SizedBox(
                    width: artworkSize,
                    height: faceHeight,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: _RunMotion(
                        active: isActive,
                        error: isError,
                        child: SizedBox(
                          width: artworkSize,
                          height: artworkSize,
                          child: _heroWrapped(
                            ProgramAuthorArtwork(
                              program: program,
                              size: artworkSize,
                              useRoundedClip: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      program.name,
                      style: AppTypography.statLabel(
                        context,
                        fontSize: 13,
                        color: AppColors.textOnLightIsland,
                      ),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Shrinks before it would push the pill out of the row.
                  if (tag != null) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 72),
                      child: FittedBox(fit: BoxFit.scaleDown, child: tag),
                    ),
                    const SizedBox(width: 6),
                  ],
                  _LikeBadge(
                    count: program.likeCount,
                    heartColor: _likeHeartRed,
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
          ),
          if (isActive) Positioned.fill(child: _RunRing(fast: isLoading)),
          if (isError) const Positioned(top: 4, left: 6, child: _ErrorDot()),
        ],
      ),
    );

    Widget card = cardBody;

    if (isBlocked) {
      card = Stack(
        children: [
          AbsorbPointer(child: cardBody),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: faceHeight,
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  borderRadius: faceShape,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                // Narrow phones or large text: shrink, never overflow.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.block,
                        color: AppColors.textSecondary(context),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Unpublished',
                        style: AppTypography.caption(context, fontSize: 10),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Hold for options',
                        style: AppTypography.caption(context, fontSize: 9)
                            .copyWith(
                              color: AppColors.textSecondary(context)
                                  .withValues(alpha: 0.75),
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // The row has a fixed height: cap large text so the name and the pill
    // stay inside it (same cap as the toast).
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: card);
  }
}

/// The row's candy press, as on the Home dock's tiles: the face sinks into
/// its darker edge while a finger is on it. Owns the row's tap and hold.
class _PressInRow extends StatefulWidget {
  const _PressInRow({
    required this.edge,
    required this.face,
    required this.pressable,
    this.onTap,
    this.onLongPress,
  });

  final Widget edge;
  final Widget face;

  /// Off for a blocked row: it only takes a hold.
  final bool pressable;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<_PressInRow> createState() => _PressInRowState();
}

class _PressInRowState extends State<_PressInRow> {
  bool _down = false;

  void _setDown(bool down) {
    if (_down != down) {
      setState(() => _down = down);
    }
  }

  @override
  Widget build(BuildContext context) {
    const faceHeight = ProgramMiniAppGridLayout.rowFaceHeight;
    const edge = ProgramMiniAppGridLayout.rowEdge;
    final sink = _down ? edge - 1 : 0.0;
    final pressable = widget.pressable;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // A hold or a scroll cancels the tap: the face comes back up.
      onTapDown: pressable ? (_) => _setDown(true) : null,
      onTapUp: pressable ? (_) => _setDown(false) : null,
      onTapCancel: pressable ? () => _setDown(false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: edge,
            height: faceHeight,
            child: widget.edge,
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 70),
            curve: Curves.easeOut,
            left: 0,
            right: 0,
            top: sink,
            height: faceHeight,
            child: widget.face,
          ),
        ],
      ),
    );
  }
}

/// Running: a slow breath. Error: one short shake. Idle: still.
class _RunMotion extends StatelessWidget {
  const _RunMotion({
    required this.active,
    required this.error,
    required this.child,
  });

  final bool active;
  final bool error;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return child;
    }
    if (active) {
      return child
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scaleXY(
            begin: 1,
            end: 1.05,
            duration: 900.ms,
            curve: Curves.easeInOutSine,
          );
    }
    return child
        .animate(target: error ? 1 : 0)
        .shake(hz: 5, offset: const Offset(4, 0), duration: 380.ms);
  }
}

/// Pulsing running-blue ring around the artwork; faster while preparing.
class _RunRing extends StatelessWidget {
  const _RunRing({required this.fast});

  final bool fast;

  @override
  Widget build(BuildContext context) {
    final ring = IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ProgramTheme.fabPlay, width: 2),
          boxShadow: [
            BoxShadow(
              color: ProgramTheme.fabPlay.withValues(alpha: 0.35),
              blurRadius: 10,
            ),
          ],
        ),
      ),
    );
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return ring;
    }
    return ring
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .fade(
          begin: 0.35,
          end: 1,
          duration: fast ? 450.ms : 900.ms,
          curve: Curves.easeInOutSine,
        );
  }
}

/// Small red dot: the last run of this card failed (open it to see why).
class _ErrorDot extends StatelessWidget {
  const _ErrorDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: ProgramTheme.errorIcon,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
    ).animate().scale(duration: 220.ms, curve: Curves.easeOutBack);
  }
}

/// Likes in a white pill: heart + three digits.
class _LikeBadge extends StatelessWidget {
  const _LikeBadge({required this.count, required this.heartColor});

  final int count;
  final Color heartColor;

  @override
  Widget build(BuildContext context) {
    final display = count.clamp(0, 999).toString().padLeft(3, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.overlayBubbleBorder, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.favorite, size: 13, color: heartColor),
          const SizedBox(width: 3),
          Text(
            display,
            style: AppTypography.caption(context, fontSize: 11).copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textOnLightIsland,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton loader matching a [ProgramGridCard] row.
class ProgramGridCardSkeleton extends StatelessWidget {
  const ProgramGridCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        height: ProgramMiniAppGridLayout.rowFaceHeight,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(ProgramGridCard._radius),
        ),
      ),
    );
  }
}

/// Store-specific callbacks wired from [LibraryPage].
class ProgramSheetStoreCallbacks {
  const ProgramSheetStoreCallbacks({
    this.onInstall,
    this.onRemix,
    this.selectedVersionTag,
    this.installStatus,
  });

  final Future<void> Function()? onInstall;
  final Future<void> Function()? onRemix;
  final String? selectedVersionTag;
  final ProgramStoreInstallInfo? installStatus;
}
