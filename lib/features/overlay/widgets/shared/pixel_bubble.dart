import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/overlay/theme/overlay_theme.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_bubble_theme.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_tail_painter.dart';

export 'pixel_bubble_theme.dart';

/// A unified pixel-art style chat bubble used across Genesis, PvE and PvP.
///
/// - [isBlue] = true  → blue narrator/player bubble (right-aligned intent)
/// - [isBlue] = false → white NPC/system bubble   (left-aligned intent)
///
/// Both styles use the same pixel-stair tail and border treatment so the app
/// feels visually consistent regardless of which flow is active.
///
/// The [child] can be any widget — typically a [Text] or [EncounterCinematicText].
/// Wrap in [AnimatedOpacity] at the call site for fade in/out.
class PixelBubble extends ConsumerStatefulWidget {
  final Widget child;

  /// When true renders the Blue/narrator style; false = White/NPC style.
  final bool isBlue;

  /// Maximum width as a fraction of screen width. Defaults to 0.82.
  final double maxWidthFactor;

  /// Minimum width. Defaults to 150.
  final double minWidth;

  /// Maximum height before scrolling kicks in. Defaults to 280.
  final double maxHeight;
  final bool noTail;

  const PixelBubble({
    super.key,
    required this.child,
    this.isBlue = false,
    this.maxWidthFactor = 0.82,
    this.minWidth = 150,
    this.maxHeight = 280,
    this.noTail = false,
  });

  @override
  ConsumerState<PixelBubble> createState() => _PixelBubbleState();
}

class _PixelBubbleState extends ConsumerState<PixelBubble> {
  @override
  Widget build(BuildContext context) {
    final theme = PixelBubbleTheme.forVariant(
      context: context,
      isBlue: widget.isBlue,
    );

    final text = DefaultTextStyle.merge(
      style: OverlayTheme.bubbleBody(
        context,
        isBlue: widget.isBlue,
      ).copyWith(color: theme.textColor),
      child: widget.child,
    );
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: widget.minWidth,
        maxWidth: MediaQuery.of(context).size.width * widget.maxWidthFactor,
        maxHeight: widget.maxHeight,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: theme.backgroundColor,
          borderRadius: BorderRadius.circular(26),
          border: Border(
            bottom: BorderSide(color: theme.borderColor, width: 4),
            right: BorderSide(color: theme.borderColor, width: 4),
          ),
        ),
        // No height cap (a chapter in the page's scroll): no inner scroller.
        // With nothing to scroll it still took the drag and bounced the text
        // inside the bubble on iOS instead of scrolling the page.
        child: widget.maxHeight.isFinite
            ? SingleChildScrollView(
                reverse: true, // newest content always visible at bottom
                child: text,
              )
            : text,
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 12), child: bubble),
        Positioned(
          bottom: 1,
          left: 40,
          child: widget.noTail
              ? const SizedBox.shrink()
              : CustomPaint(
                  size: const Size(24, 15),
                  painter: PixelTailPainter(
                    fillColor: theme.backgroundColor,
                    borderColor: theme.borderColor,
                  ),
                ),
        ),
      ],
    );
  }
}

/// A specialized pixel bubble for the Genesis loading state, using the same
/// visual grammar as [PixelBubble] but showing animated dots.
class PixelLoadingBubble extends StatefulWidget {
  const PixelLoadingBubble({super.key});

  @override
  State<PixelLoadingBubble> createState() => _PixelLoadingBubbleState();
}

class _PixelLoadingBubbleState extends State<PixelLoadingBubble> {
  int _dotCount = 1;
  StreamSubscription<int>? _sub;

  @override
  void initState() {
    super.initState();
    _sub =
        Stream.periodic(
          const Duration(milliseconds: 500),
          (i) => (i % 3) + 1,
        ).listen((count) {
          if (mounted) {
            setState(() => _dotCount = count);
          }
        });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = PixelBubbleTheme.forVariant(context: context, isBlue: false);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: theme.backgroundColor,
              borderRadius: BorderRadius.circular(22),
              border: Border(
                bottom: BorderSide(color: theme.borderColor, width: 3),
                right: BorderSide(color: theme.borderColor, width: 3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                final active = i < _dotCount;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  width: active ? 9 : 6,
                  height: active ? 9 : 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active
                        ? theme.textColor
                        : theme.textColor.withValues(alpha: 0.35),
                  ),
                );
              }),
            ),
          ),
        ),
        Positioned(
          bottom: 1,
          left: 40,
          child: CustomPaint(
            size: const Size(24, 15),
            painter: PixelTailPainter(
              fillColor: theme.backgroundColor,
              borderColor: theme.borderColor,
            ),
          ),
        ),
      ],
    );
  }
}
