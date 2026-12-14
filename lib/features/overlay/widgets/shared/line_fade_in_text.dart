import 'package:material_ui/material_ui.dart';

/// Text that appears one line at a time, each line fading in, like a page of
/// a storybook. Plays once per mount; plain text with Reduce Motion on.
class LineFadeInText extends StatefulWidget {
  const LineFadeInText({
    super.key,
    required this.text,
    required this.style,
    this.lineDelay = const Duration(milliseconds: 380),
    this.lineFade = const Duration(milliseconds: 420),
  });

  final String text;
  final TextStyle style;

  /// Time between one line starting and the next.
  final Duration lineDelay;

  /// How long each line takes to fade in.
  final Duration lineFade;

  @override
  State<LineFadeInText> createState() => _LineFadeInTextState();
}

class _LineFadeInTextState extends State<LineFadeInText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  List<String> _lines = const [];
  double? _laidOutWidth;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didUpdateWidget(LineFadeInText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      // New words: lay out again and play the fade for them.
      _laidOutWidth = null;
      _started = false;
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The text split exactly where a paragraph of [width] wraps it.
  List<String> _splitLines(double width, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final lines = <String>[];
    for (final metrics in painter.computeLineMetrics()) {
      final y = metrics.baseline - metrics.ascent / 2;
      final range = painter.getLineBoundary(
        painter.getPositionForOffset(Offset(0, y)),
      );
      lines.add(widget.text.substring(range.start, range.end).trimRight());
    }
    painter.dispose();
    return lines;
  }

  Duration _durationFor(int lines) =>
      widget.lineDelay * (lines - 1) + widget.lineFade;

  double _opacityOf(int line) {
    if (_controller.isCompleted) {
      return 1;
    }
    final total = _controller.duration?.inMilliseconds ?? 0;
    if (total == 0) {
      return 1;
    }
    final elapsed = _controller.value * total;
    final start = line * widget.lineDelay.inMilliseconds;
    return ((elapsed - start) / widget.lineFade.inMilliseconds).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return Text(widget.text, style: style);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (_laidOutWidth != width) {
          _laidOutWidth = width;
          _lines = _splitLines(width, style);
          if (_started && !_controller.isCompleted) {
            // Re-wrapped mid-fade (rotation, text size): time it for the
            // new line count so no line is left behind.
            _controller.duration = _durationFor(_lines.length);
          }
        }
        if (!_started && _lines.isNotEmpty) {
          _started = true;
          _controller.duration = _durationFor(_lines.length);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _controller.forward();
            }
          });
        }
        return Semantics(
          label: widget.text,
          child: ExcludeSemantics(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _lines.length; i++)
                    Opacity(
                      opacity: _opacityOf(i),
                      child: Text(
                        _lines[i],
                        style: style,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
