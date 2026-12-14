import 'package:material_ui/material_ui.dart';

/// A sheet opened from a dock tile grows out of that tile: while
/// [animation] runs (0 → 1 opening, back to 0 closing) it widens from the
/// tile's spot along the bottom edge and fades in, so it reads as coming
/// from the tile that was tapped.
///
/// The widget tree is the same at every value (an opacity over a transform,
/// 1 and the identity at rest), so the sheet's own state —
/// scroll position, open tab, typed text — is never thrown away when the
/// animation starts or ends.
///
/// [originKey] is the tile; without it (opened some other way) the sheet
/// grows from the middle. Reduce Motion: no effect.
class TileOriginTransition extends StatefulWidget {
  const TileOriginTransition({
    super.key,
    required this.animation,
    required this.child,
    this.originKey,
    this.holdWhileRouteActive = false,
  });

  final Animation<double> animation;
  final GlobalKey? originKey;
  final Widget child;

  /// For a route's own animation (a modal bottom sheet): once fully open it
  /// holds still while the route is up, so dragging the sheet (which drives
  /// that same animation) never fades or narrows it under the finger; it
  /// shrinks back only when the route is really closing.
  final bool holdWhileRouteActive;

  @override
  State<TileOriginTransition> createState() => _TileOriginTransitionState();
}

class _TileOriginTransitionState extends State<TileOriginTransition> {
  bool _held = false;

  /// The tile's centre as an [Alignment] x, measured after a frame.
  double _originX = 0;
  bool _measureQueued = false;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
    _measureAfterFrame();
  }

  @override
  void didUpdateWidget(TileOriginTransition old) {
    super.didUpdateWidget(old);
    if (!identical(old.animation, widget.animation)) {
      old.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
    }
    if (old.originKey != widget.originKey) {
      _measureAfterFrame();
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.forward) {
      // Opening again: the tile may have moved since the last time.
      _measureAfterFrame();
    }
    if (!widget.holdWhileRouteActive || !mounted) {
      return;
    }
    if (status == AnimationStatus.completed && !_held) {
      setState(() => _held = true);
    }
  }

  /// Held, unless the route is on its way out.
  bool get _holding {
    if (!_held) {
      return false;
    }
    final route = ModalRoute.of(context);
    return route == null || route.isActive;
  }

  /// Reads the tile's spot once the frame is laid out. Never during build:
  /// the tile can be mid-move then (the dock rebuilding as the sheet opens),
  /// and asking an inactive element for its render object throws.
  void _measureAfterFrame() {
    if (_measureQueued || widget.originKey == null) {
      return;
    }
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (!mounted) {
        return;
      }
      final x = _measureOriginX();
      if (x != null && x != _originX) {
        setState(() => _originX = x);
      }
    });
  }

  /// The tile's centre as an [Alignment] x (-1 left edge … 1 right edge);
  /// null when it is not laid out.
  double? _measureOriginX() {
    final ctx = widget.originKey?.currentContext;
    if (ctx == null || !ctx.mounted) {
      return null;
    }
    final box = ctx.findRenderObject();
    final width = MediaQuery.sizeOf(context).width;
    if (box is! RenderBox || !box.attached || !box.hasSize || width <= 0) {
      return null;
    }
    final centre = box.localToGlobal(box.size.center(Offset.zero)).dx;
    return (centre / width * 2 - 1).clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final alignment = Alignment(widget.originKey == null ? 0 : _originX, 1);
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (context, child) {
        final t = still || _holding
            ? 1.0
            : Curves.easeOutCubic.transform(
                widget.animation.value.clamp(0.0, 1.0),
              );
        // Always this shape: at rest opacity 1 adds no layer and the
        // transform is the identity.
        return Opacity(
          opacity: 0.35 + 0.65 * t,
          child: Transform.scale(
            scaleX: 0.8 + 0.2 * t,
            scaleY: 0.94 + 0.06 * t,
            alignment: alignment,
            child: child,
          ),
        );
      },
    );
  }
}
