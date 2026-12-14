import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/post_fight_stat_provider.dart';
import 'package:noa/features/avatar/widgets/growth_hud_backdrop.dart';
import 'package:noa/features/avatar/widgets/growth_hud_stat_card_page.dart';
import 'package:noa/features/avatar/widgets/growth_hud_top_slot.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';

/// Growth HUD: the Attributes card under the player avatar.
///
/// On open: map blurs, avatar flies into the top slot, card slides up under
/// it.
///
/// Panel-wide vertical drag translates the sheet down from anywhere; dismiss
/// on distance or flick. Nested lists keep scrolling when not at top
/// (standard sheet pattern).
class GrowthHudCarouselOverlay extends ConsumerStatefulWidget {
  const GrowthHudCarouselOverlay({super.key});

  @override
  ConsumerState<GrowthHudCarouselOverlay> createState() =>
      _GrowthHudCarouselOverlayState();
}

class _GrowthHudCarouselOverlayState
    extends ConsumerState<GrowthHudCarouselOverlay> {
  /// How far the sheet has been dragged down (px).
  double _dragOffset = 0;

  /// Nested Attributes scroll is at its top edge.
  bool _nestedScrollAtTop = true;

  /// Screen Y of persistent-avatar feet on Home (map centre + design offset,
  /// see [AvatarMapLayoutConstants]) so the HUD fly-in starts at the avatar.
  double _homeAvatarFeetY(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return height / 2 + AvatarMapLayoutConstants.homeFeetBelowCenter;
  }

  bool _canSheetDrag() {
    return _nestedScrollAtTop || _dragOffset > 0;
  }

  void _applySheetDrag(double deltaDy) {
    if (!_canSheetDrag()) {
      return;
    }
    final next = (_dragOffset + deltaDy).clamp(0.0, double.infinity);
    if (next == _dragOffset) {
      return;
    }
    setState(() {
      _dragOffset = next;
    });
  }

  void _endSheetDrag(double? primaryVelocity) {
    if (_dragOffset <= 0 &&
        (primaryVelocity == null ||
            primaryVelocity <=
                GrowthHudLayoutConstants.sheetDismissFlickVelocity)) {
      return;
    }
    final flickDown =
        (primaryVelocity ?? 0) >
        GrowthHudLayoutConstants.sheetDismissFlickVelocity;
    final farEnough =
        _dragOffset >= GrowthHudLayoutConstants.sheetDismissDistance;
    if (flickDown || farEnough) {
      setState(() {
        _dragOffset = 0;
      });
      _dismiss();
      return;
    }
    setState(() {
      _dragOffset = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOpen = ref.watch(growthHudOpenProvider);
    final media = MediaQuery.of(context);
    final screenH = media.size.height;
    final cardH = GrowthHudLayoutConstants.cardHeight(context);
    final blockH = GrowthHudLayoutConstants.blockHeight(cardH);
    final bottomInset = GrowthHudLayoutConstants.hudBottomInset(context);
    final openAvatarTop = screenH - bottomInset - blockH;
    final closedAvatarTop =
        _homeAvatarFeetY(context) - GrowthHudLayoutConstants.homeAvatarSize;

    const homeScale =
        GrowthHudLayoutConstants.homeAvatarSize /
        GrowthHudLayoutConstants.statsTopAvatarSize;

    ref.listen<bool>(growthHudOpenProvider, (previous, next) {
      if (next && (previous == null || !previous)) {
        setState(() {
          _nestedScrollAtTop = true;
          _dragOffset = 0;
        });
        ref.read(growthHudPageIndexProvider.notifier).reset();
        ref.read(growthHudAttributesScrollOffsetProvider.notifier).reset();
      }
      if (!next && (previous ?? false)) {
        ref.read(growthHudPageIndexProvider.notifier).reset();
        ref.read(growthHudAttributesScrollOffsetProvider.notifier).reset();
        if (_dragOffset != 0 || !_nestedScrollAtTop) {
          setState(() {
            _dragOffset = 0;
            _nestedScrollAtTop = true;
          });
        }
      }
    });

    const duration = GrowthHudLayoutConstants.openAnimationDuration;
    final curve = isOpen ? Curves.easeOutCubic : Curves.easeInCubic;
    final dragDy = isOpen ? _dragOffset : 0.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        GrowthHudBackdrop(visible: isOpen, onDismiss: _dismiss),
        AnimatedPositioned(
          duration: duration,
          curve: curve,
          left: 0,
          right: 0,
          top: isOpen ? openAvatarTop : closedAvatarTop,
          height: GrowthHudLayoutConstants.maxTopSlotHeight,
          child: Transform.translate(
            offset: Offset(0, dragDy),
            child: IgnorePointer(
              ignoring: !isOpen,
              child: AnimatedOpacity(
                duration: isOpen
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                opacity: isOpen ? 1.0 : 0.0,
                child: AnimatedScale(
                  duration: duration,
                  curve: curve,
                  scale: isOpen ? 1.0 : homeScale,
                  alignment: Alignment.topCenter,
                  child: const GrowthHudTopSlot(),
                ),
              ),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: _dragOffset > 0 ? Duration.zero : duration,
          curve: curve,
          left: 0,
          right: 0,
          bottom: isOpen ? bottomInset : -(cardH + 24),
          child: Transform.translate(
            offset: Offset(0, dragDy),
            child: IgnorePointer(
              ignoring: !isOpen,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onNestedScroll,
                child: GestureDetector(
                  onVerticalDragUpdate: (details) {
                    if (!_canSheetDrag()) {
                      return;
                    }
                    _applySheetDrag(details.delta.dy);
                  },
                  onVerticalDragEnd: (details) {
                    if (!_canSheetDrag() && _dragOffset <= 0) {
                      return;
                    }
                    _endSheetDrag(details.primaryVelocity);
                  },
                  onTap: () {},
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: isOpen ? 1.0 : 0.0,
                    child: Builder(
                      builder: (context) {
                        final keys = ref.watch(coachMarkKeysProvider);
                        return SizedBox(
                          key: keys.growthHudCardKey,
                          height: cardH,
                          child: GrowthHudStatCardPage(cardHeight: cardH),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _dismiss() {
    if (!ref.read(growthHudOpenProvider)) {
      return;
    }
    ref.read(growthHudOpenProvider.notifier).close();
    ref.read(postFightStatProvider.notifier).clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(pageBoundsProvider.notifier).restoreDefaultHeaderRect(context);
    });
  }

  /// Nested scroll drives sheet dismiss only while at top (or mid-drag).
  bool _onNestedScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }

    final atTop = notification.metrics.pixels <= 0;
    if (atTop != _nestedScrollAtTop) {
      setState(() {
        _nestedScrollAtTop = atTop;
      });
    }

    if (notification is ScrollUpdateNotification) {
      final dy = notification.dragDetails?.delta.dy;
      if (dy != null && (_dragOffset > 0 || (atTop && dy > 0))) {
        _applySheetDrag(dy);
      }
    }

    if (notification is OverscrollNotification) {
      final dy = notification.dragDetails?.delta.dy;
      if (dy != null && dy > 0) {
        _applySheetDrag(dy);
      } else if (notification.overscroll < 0) {
        _applySheetDrag(-notification.overscroll);
      }
    }

    if (notification is ScrollEndNotification && _dragOffset > 0) {
      _endSheetDrag(notification.dragDetails?.primaryVelocity);
    }

    return false;
  }
}
