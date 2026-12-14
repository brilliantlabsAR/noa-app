part of 'noa_toast.dart';

/// Newest on top; the one before tucks behind, a little smaller.
class _Stack extends StatelessWidget {
  const _Stack({required this.items, required this.waiting});

  final List<NoaToastItem> items;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    final newest = items.last;
    final behind = items.length > 1 ? items[items.length - 2] : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (behind != null)
              Positioned.fill(
                top: 9,
                child: Transform.scale(
                  scale: 0.94,
                  alignment: Alignment.bottomCenter,
                  child: GestureDetector(
                    // Still tappable: a push toast pushed back by a newer
                    // one can be opened.
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      NoaToasts.dismiss(behind.id);
                      behind.onTap?.call();
                    },
                    child: Opacity(
                      opacity: 0.8,
                      child: _Card(item: behind, faded: true),
                    ),
                  ),
                ),
              ),
            // Room below for the card behind to peek out (and be tapped).
            Padding(
              padding: EdgeInsets.only(bottom: behind != null ? 9 : 0),
              child: _Swipeable(
                key: ValueKey(newest.id),
                item: newest,
                child: _Card(item: newest),
              ),
            ),
          ],
        ),
        if (waiting > 0)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.surfaceCardLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.overlayBubbleBorder),
              ),
              child: Text(
                '+$waiting more',
                style: _textStyle(size: 9, color: AppColors.textOnLightIsland),
              ),
            ),
          ),
      ],
    );
  }
}

/// "Character peek": the sender's face (or the kind's emoji) slides in from
/// the left edge, then says the message in a white speech bubble. When its
/// time is up the bubble folds back and the face slides out the same way.
class _CharacterPeek extends StatefulWidget {
  const _CharacterPeek({required this.item});

  final NoaToastItem item;

  static const double faceSize = 46;

  /// Bubble never wider than this (tablets, landscape).
  static const double maxBubbleWidth = 340;

  @override
  State<_CharacterPeek> createState() => _CharacterPeekState();
}

class _CharacterPeekState extends State<_CharacterPeek>
    with SingleTickerProviderStateMixin {
  static const Duration _inDuration = Duration(milliseconds: 460);
  static const Duration _outDuration = Duration(milliseconds: 280);

  late final AnimationController _t;

  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Before marking it seen: seen before (a result in place of a spinner,
    // the stack shrinking back to it) means already in, no second slide.
    _t = AnimationController(
      vsync: this,
      duration: _inDuration,
      value: widget.item._entered ? 1 : 0,
    );
    widget.item._entered = true;
    NoaToasts._leaveHandlers[widget.item.id] = _leave;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_leaving) {
      // Reduce Motion turned on mid-exit stops the slide: just go.
      if (reduceMotion) {
        NoaToasts.dismiss(widget.item.id);
      }
      return;
    }
    // Reduce Motion: it is simply there.
    if (reduceMotion) {
      _t.value = 1;
    } else if (_t.value == 0 && !_t.isAnimating) {
      _t.forward();
    }
  }

  void _leave() {
    if (_leaving) {
      return;
    }
    _leaving = true;
    final id = widget.item.id;
    // No frames (app in the background) would hold the slide until resume.
    if (!mounted ||
        MediaQuery.disableAnimationsOf(context) ||
        !WidgetsBinding.instance.framesEnabled) {
      NoaToasts.dismiss(id);
      return;
    }
    _t
        .animateBack(0, duration: _outDuration)
        .whenComplete(() => NoaToasts.dismiss(id));
  }

  @override
  void dispose() {
    final id = widget.item.id;
    if (NoaToasts._leaveHandlers[id] == _leave) {
      NoaToasts._leaveHandlers.remove(id);
    }
    // Torn down mid-exit (the stack took over): the slide's end never
    // comes, so finish leaving here.
    if (_leaving) {
      scheduleMicrotask(() => NoaToasts.dismiss(id));
    }
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    const faceSize = _CharacterPeek.faceSize;
    // Screen minus the host's side padding, the face and the gap.
    final maxBubbleW = (MediaQuery.sizeOf(context).width - 24 - faceSize - 6)
        .clamp(120.0, _CharacterPeek.maxBubbleWidth);
    final face = _PeekFace(item: item);
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxBubbleW),
      child: _PeekBubble(item: item),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: AnimatedBuilder(
        animation: _t,
        // Built once per toast, not per frame: only the transforms move.
        builder: (context, _) {
          final t = _t.value;
          // In: a little overshoot. Out: no bounce, it just slides away.
          final curve = _leaving ? Curves.easeIn : Curves.easeOutBack;
          // Face first (0–60 %).
          final faceIn = curve.transform((t / 0.6).clamp(0, 1));
          // Bubble pops out of the face's side after (40–100 %).
          final bubbleIn = curve.transform(((t - 0.4) / 0.6).clamp(0, 1));
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Transform.translate(
                offset: Offset(-(faceSize + 12) * (1 - faceIn), 0),
                child: face,
              ),
              const SizedBox(width: 6),
              Opacity(
                opacity: bubbleIn.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.85 + 0.15 * bubbleIn,
                  alignment: Alignment.topLeft,
                  child: bubble,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The round face: avatar, spinner, or the kind's emoji, ringed in the
/// kind's colour.
class _PeekFace extends StatelessWidget {
  const _PeekFace({required this.item});

  final NoaToastItem item;

  Widget get _glyph =>
      Center(child: Text(item.glyph, style: const TextStyle(fontSize: 22)));

  @override
  Widget build(BuildContext context) {
    const size = _CharacterPeek.faceSize;
    final Widget inside;
    if (item.busy) {
      inside = const Padding(
        padding: EdgeInsets.all(12),
        child: CircularProgressIndicator(
          strokeWidth: 2.6,
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
        ),
      );
    } else if (item.hasAvatar) {
      final url = item.avatarUrl!.trim();
      final key = item.avatarCacheKey?.trim() ?? '';
      inside = NoaAvatar(
        url: url,
        cacheKey: key.isEmpty ? url : key,
        size: size,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        // A picture that will not load: the kind's emoji, not an empty ring.
        errorChild: _glyph,
      );
    } else {
      inside = _glyph;
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceCardLight,
        border: Border.all(color: item.glow, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: inside,
    );
  }
}

/// White speech bubble (the NPC bubble's look); its sharp top-left corner
/// points at the face. "Open" sits under the words when it can be opened.
class _PeekBubble extends StatelessWidget {
  const _PeekBubble({required this.item});

  final NoaToastItem item;

  @override
  Widget build(BuildContext context) {
    final canOpen = item.actionLabel != null && item.onTap != null;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(3),
          topRight: Radius.circular(14),
          bottomLeft: Radius.circular(14),
          bottomRight: Radius.circular(14),
        ),
        border: Border.all(color: AppColors.overlayBubbleBorder, width: 1.4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.message,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: _textStyle(size: 12, color: AppColors.textOnLightIsland),
          ),
          if (canOpen) ...[
            const SizedBox(height: 8),
            _ActionPill(label: item.actionLabel!),
          ],
        ],
      ),
    );
  }
}

/// A white island card (the NPC bubble's look) for the stack.
class _Card extends StatelessWidget {
  const _Card({required this.item, this.faded = false});

  final NoaToastItem item;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.overlayBubbleBorder, width: 1.4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 26,
            decoration: BoxDecoration(
              color: item.glow,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          _Leading(item: item, onDark: false),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.message,
              maxLines: faded ? 1 : 3,
              overflow: TextOverflow.ellipsis,
              style: _textStyle(size: 12, color: AppColors.textOnLightIsland),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a toast starts with: the person's avatar, a spinner while
/// something runs, or the kind's emoji.
class _Leading extends StatelessWidget {
  const _Leading({required this.item, required this.onDark});

  final NoaToastItem item;

  /// On the black pill (true) or the white card.
  final bool onDark;

  static const double _avatarSize = 30;

  @override
  Widget build(BuildContext context) {
    if (item.busy) {
      return SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          valueColor: AlwaysStoppedAnimation<Color>(
            onDark ? AppColors.candyYellow : AppColors.primary,
          ),
        ),
      );
    }
    if (!item.hasAvatar) {
      return Text(item.glyph, style: const TextStyle(fontSize: 18));
    }
    final url = item.avatarUrl!.trim();
    final key = item.avatarCacheKey?.trim() ?? '';
    return Container(
      width: _avatarSize,
      height: _avatarSize,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onDark ? const Color(0xFF26262E) : AppColors.surfaceLight,
        border: Border.all(color: item.glow, width: 1.6),
      ),
      child: NoaAvatar(
        url: url,
        cacheKey: key.isEmpty ? url : key,
        size: _avatarSize,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
      ),
    );
  }
}

/// "Open" at the end of the pill: the whole toast is the button, this
/// only says so.
class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.candyPink,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        label,
        style: _textStyle(size: 9, color: AppColors.textOnLightIsland),
      ),
    );
  }
}

/// Follows the finger: up or sideways past a little way dismisses (it
/// flies off); short of that it springs back. A tap opens it.
class _Swipeable extends StatefulWidget {
  const _Swipeable({super.key, required this.item, required this.child});

  final NoaToastItem item;
  final Widget child;

  @override
  State<_Swipeable> createState() => _SwipeableState();
}

class _SwipeableState extends State<_Swipeable>
    with SingleTickerProviderStateMixin {
  Offset _drag = Offset.zero;
  late final AnimationController _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  Offset _flyTo = Offset.zero;
  Offset _flyFrom = Offset.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce Motion: a swipe dismisses without the fly-off.
    _fly.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
  }

  @override
  void dispose() {
    _fly.dispose();
    super.dispose();
  }

  void _end(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    final up = _drag.dy < -24 || v.dy < -300;
    final side = _drag.dx.abs() > 80 || v.dx.abs() > 600;
    if (up || side) {
      _flyFrom = _drag;
      _flyTo = up
          ? Offset(_drag.dx, -200)
          : Offset(_drag.dx.sign * MediaQuery.sizeOf(context).width, _drag.dy);
      _fly
          .forward(from: 0)
          .whenComplete(() => NoaToasts.dismiss(widget.item.id));
    } else {
      setState(() => _drag = Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        NoaToasts.dismiss(widget.item.id);
        widget.item.onTap?.call();
      },
      onPanUpdate: (d) => setState(() {
        // Down is resisted: it only stretches a little (rubber band).
        final dy = _drag.dy + d.delta.dy;
        _drag = Offset(_drag.dx + d.delta.dx, dy > 0 ? dy * 0.3 : dy);
      }),
      onPanEnd: _end,
      child: AnimatedBuilder(
        animation: _fly,
        builder: (context, child) {
          final o = Offset.lerp(_flyFrom, _flyTo, _fly.value)!;
          final at = _fly.isAnimating || _fly.value > 0 ? o : _drag;
          return Transform.translate(
            offset: at,
            child: Opacity(
              opacity: (1 - _fly.value).clamp(0.0, 1.0),
              child: child,
            ),
          );
        },
        child: Semantics(
          liveRegion: true,
          button: widget.item.onTap != null,
          label: widget.item.message,
          // The label already says the words; do not read them twice.
          excludeSemantics: true,
          child: widget.child,
        ),
      ),
    );
  }
}

TextStyle _textStyle({required double size, required Color color}) => TextStyle(
  fontFamily: AppFonts.smooth,
  fontSize: size,
  fontWeight: FontWeight.w700,
  height: 1.35,
  color: color,
);
