import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:logging/logging.dart';

final _log = Logger('LineRevealText');

/// Text whose lines fade in one at a time, like a page of a storybook. Each
/// line rises [LineRevealText.lineRise] into place as it fades in.
///
/// A line appears once [revealedChars] (grapheme characters, the count a
/// typewriter uses) reaches it, so a caller that paces [revealedChars] to a
/// voice readout gets lines that fade in as the voice reaches them.
///
/// The widget is as wide as the full text (the bubble never jumps sideways
/// or re-wraps) and as tall as the lines shown so far: each new line grows
/// the height in step with its fade, so a bubble never sits empty below the
/// text. The first line's height is kept from the start.
///
/// [holdLastLine] keeps the last line hidden (a streaming reply whose last
/// line may still grow) — at most [holdLastLineMax] after the text last
/// changed, so a reply never stays cut off if streaming is not ended. With [fadeNewLines] false, newly reached lines show
/// at once (a settled message); lines already fading finish their fade.
/// [shownChars] marks text the reader already saw before this widget was
/// built (a reply rebuilt mid-reveal): its lines show at once.
/// Reduce Motion shows reached lines without a fade or rise.
class LineRevealText extends StatefulWidget {
  const LineRevealText({
    super.key,
    required this.text,
    this.style,
    this.textAlign = TextAlign.start,
    this.revealedChars,
    this.holdLastLine = false,
    this.fadeNewLines = true,
    this.shownChars = 0,
    this.lineFade = defaultLineFade,
    this.lineRise = 8,
  });

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  /// Characters reached so far; null means the whole text.
  final int? revealedChars;
  final bool holdLastLine;
  final bool fadeNewLines;

  /// Grapheme characters already seen when this widget was first built;
  /// read once, at mount.
  final int shownChars;

  /// How long each line takes to fade in (and grow the height).
  final Duration lineFade;

  /// How far below its place (logical pixels) a line starts its fade; it
  /// slides up with the fade's curve. 0 fades in place.
  final double lineRise;

  static const Duration defaultLineFade = Duration(milliseconds: 420);

  /// Longest [holdLastLine] wait without new text. Streams send text far
  /// more often; a longer quiet gap means the stream was never ended.
  static const Duration holdLastLineMax = Duration(milliseconds: 1500);

  @override
  State<LineRevealText> createState() => _LineRevealTextState();
}

class _LineRevealTextState extends State<LineRevealText>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  /// Frame time (the clock animations use; faked in tests).
  Duration get _now => SchedulerBinding.instance.currentFrameTimeStamp;

  /// Bumped every frame while a line is fading: lays the text out again.
  final ValueNotifier<int> _frame = ValueNotifier(0);

  /// When each line was first reached, on [_now]. Lines keep their index
  /// while text is appended (earlier lines do not re-wrap).
  final List<Duration?> _shownAt = [];

  /// Lines reached while fading was off: shown at once.
  final Set<int> _instant = {};

  /// Fading switched off just now still fades the lines it releases (a
  /// streaming reply's last line, released as streaming ends).
  Duration? _fadeGraceUntil;

  /// Code-unit end of [LineRevealText.shownChars] at mount: lines starting
  /// before it were already seen and show without a fade.
  int _seenOffset = 0;

  /// Releases a held last line after [LineRevealText.holdLastLineMax].
  Timer? _holdTimer;
  bool _holdExpired = false;

  void _armHoldTimer() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _holdExpired = false;
    if (!widget.holdLastLine) {
      return;
    }
    _holdTimer = Timer(LineRevealText.holdLastLineMax, () {
      _holdTimer = null;
      if (!mounted) {
        return;
      }
      _holdExpired = true;
      _log.info(
        '[LineReveal] last line shown — still marked streaming '
        '${LineRevealText.holdLastLineMax.inMilliseconds} ms after the last '
        'text (${widget.text.length} chars)',
      );
      _frame.value++;
    });
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _frame.value++);
    _armHoldTimer();
    if (widget.shownChars > 0) {
      _seenOffset = widget.text.characters
          .take(widget.shownChars)
          .toString()
          .length;
    }
  }

  @override
  void didUpdateWidget(LineRevealText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.text.startsWith(oldWidget.text)) {
      // Different words, not more of them: start over.
      _shownAt.clear();
      _instant.clear();
      _seenOffset = 0;
    }
    if (oldWidget.fadeNewLines && !widget.fadeNewLines) {
      _fadeGraceUntil = _now + const Duration(seconds: 1);
    }
    if (widget.text != oldWidget.text ||
        widget.holdLastLine != oldWidget.holdLastLine) {
      _armHoldTimer();
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _fadeActive {
    if (widget.fadeNewLines) {
      return true;
    }
    final grace = _fadeGraceUntil;
    return grace != null && _now < grace;
  }

  /// Code-unit offset reached: the first [LineRevealText.revealedChars]
  /// grapheme characters.
  int get _revealedOffset {
    final chars = widget.revealedChars;
    if (chars == null) {
      return widget.text.length;
    }
    return widget.text.characters.take(chars).toString().length;
  }

  /// Reveal progress (0 hidden … 1 fully in) of line [index], which starts
  /// at code unit [lineStart]. Records when a line is first reached; called
  /// during layout.
  double _progressOf(int index, int lineStart, bool isLast, bool reduceMotion) {
    while (_shownAt.length <= index) {
      _shownAt.add(null);
    }
    var shownAt = _shownAt[index];
    if (shownAt == null) {
      final reached =
          _revealedOffset > lineStart &&
          !(isLast && widget.holdLastLine && !_holdExpired);
      if (!reached) {
        return 0;
      }
      shownAt = _now;
      _shownAt[index] = shownAt;
      if (!_fadeActive || lineStart < _seenOffset) {
        _instant.add(index);
      }
    }
    final fadeMs = widget.lineFade.inMilliseconds;
    if (reduceMotion || _instant.contains(index) || fadeMs <= 0) {
      return 1;
    }
    final t = (_now - shownAt).inMilliseconds / fadeMs;
    return Curves.easeOut.transform(t.clamp(0.0, 1.0));
  }

  /// Ticks only while some line is mid-fade. Called at the end of a layout,
  /// so the change waits for the frame to finish.
  void _keepTicking(bool fading) {
    if (fading == _ticker.isActive) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (fading && !_ticker.isActive) {
        _ticker.start();
      } else if (!fading && _ticker.isActive) {
        _ticker.stop();
      }
    });
    if (fading) {
      // Make sure the post-frame callback runs even when nothing else asks
      // for a frame.
      SchedulerBinding.instance.scheduleFrame();
    }
  }

  @override
  Widget build(BuildContext context) {
    var style = DefaultTextStyle.of(context).style.merge(widget.style);
    // Same as Text: the system Bold Text setting makes text bold.
    if (MediaQuery.boldTextOf(context)) {
      style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: _LineRevealBox(
          state: this,
          text: widget.text,
          revealedOffset: _revealedOffset,
          holdLastLine: widget.holdLastLine,
          style: style,
          textAlign: widget.textAlign,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          heightBehavior:
              DefaultTextStyle.of(context).textHeightBehavior ??
              DefaultTextHeightBehavior.maybeOf(context),
          locale: Localizations.maybeLocaleOf(context),
          reduceMotion: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
          lineRise: widget.lineRise,
        ),
      ),
    );
  }
}

class _LineRevealBox extends LeafRenderObjectWidget {
  const _LineRevealBox({
    required this.state,
    required this.text,
    required this.revealedOffset,
    required this.holdLastLine,
    required this.style,
    required this.textAlign,
    required this.textDirection,
    required this.textScaler,
    required this.heightBehavior,
    required this.locale,
    required this.reduceMotion,
    required this.lineRise,
  });

  final _LineRevealTextState state;
  final String text;
  final int revealedOffset;
  final bool holdLastLine;
  final TextStyle style;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final TextHeightBehavior? heightBehavior;
  final Locale? locale;
  final bool reduceMotion;
  final double lineRise;

  @override
  _RenderLineReveal createRenderObject(BuildContext context) =>
      _RenderLineReveal(state)..update(this);

  @override
  void updateRenderObject(BuildContext context, _RenderLineReveal render) =>
      render.update(this);
}

/// One laid-out line: where it sits and the code unit it starts at.
class _Line {
  const _Line(this.top, this.height, this.start);

  final double top;
  final double height;
  final int start;
}

/// Lays out the full text (width, line breaks) but sizes to the lines shown
/// so far, and paints each line with its fade and rise.
class _RenderLineReveal extends RenderBox {
  _RenderLineReveal(this._state);

  _LineRevealTextState _state;
  _LineRevealBox? _config;
  final TextPainter _painter = TextPainter();
  bool _textDirty = true;

  /// Width bounds [_lines] were found for.
  (double, double)? _linesFor;
  List<_Line> _lines = const [];

  /// Progress per line, from the last layout; read while painting.
  List<double> _progress = const [];

  void update(_LineRevealBox config) {
    final old = _config;
    _config = config;
    if (!identical(_state, config.state)) {
      if (attached) {
        _state._frame.removeListener(markNeedsLayout);
        config.state._frame.addListener(markNeedsLayout);
      }
      _state = config.state;
    }
    if (old == null ||
        old.text != config.text ||
        old.style != config.style ||
        old.textAlign != config.textAlign ||
        old.textDirection != config.textDirection ||
        old.textScaler != config.textScaler ||
        old.heightBehavior != config.heightBehavior ||
        old.locale != config.locale) {
      _textDirty = true;
      markNeedsLayout();
      return;
    }
    if (old.revealedOffset != config.revealedOffset ||
        old.holdLastLine != config.holdLastLine ||
        old.reduceMotion != config.reduceMotion) {
      markNeedsLayout();
    } else if (old.lineRise != config.lineRise) {
      markNeedsPaint();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _state._frame.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _state._frame.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }

  /// Lays the full text out like a [Text] would, between [minWidth] and
  /// [maxWidth], and finds where each line starts.
  void _layoutText({double minWidth = 0, double maxWidth = double.infinity}) {
    final config = _config!;
    if (_textDirty) {
      _painter
        ..text = TextSpan(
          // An empty text still takes one line, like Text.
          text: config.text.isEmpty ? '​' : config.text,
          style: config.style,
        )
        ..textAlign = config.textAlign
        ..textDirection = config.textDirection
        ..textScaler = config.textScaler
        ..textHeightBehavior = config.heightBehavior
        ..locale = config.locale;
      _textDirty = false;
      _linesFor = null;
    }
    _painter.layout(minWidth: minWidth, maxWidth: maxWidth);
    final key = (minWidth, maxWidth);
    if (_linesFor == key) {
      return;
    }
    final lines = <_Line>[];
    var top = 0.0;
    for (final line in _painter.computeLineMetrics()) {
      final probe = Offset(0, line.baseline - line.ascent / 2);
      final start = _painter
          .getLineBoundary(_painter.getPositionForOffset(probe))
          .start;
      lines.add(_Line(top, line.height, start));
      top += line.height;
    }
    _lines = lines;
    _linesFor = key;
  }

  /// Height of the lines shown so far (each growing with its fade), never
  /// less than the first line. Records newly reached lines.
  double _shownHeight() {
    final config = _config!;
    if (config.text.isEmpty || _lines.isEmpty) {
      return _painter.height;
    }
    var height = 0.0;
    var fading = false;
    final progress = <double>[];
    for (var i = 0; i < _lines.length; i++) {
      final p = _state._progressOf(
        i,
        _lines[i].start,
        i == _lines.length - 1,
        config.reduceMotion,
      );
      progress.add(p);
      // A line reached this frame is still at 0: it is fading too.
      if (p < 1 && _state._shownAt[i] != null) {
        fading = true;
      }
      height += _lines[i].height * p;
    }
    _progress = progress;
    _state._keepTicking(fading);
    return math.max(height, _lines.first.height);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    _layoutText();
    return _painter.minIntrinsicWidth;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    _layoutText();
    return _painter.maxIntrinsicWidth;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    _layoutText(maxWidth: width);
    return _shownHeight();
  }

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    _layoutText(minWidth: constraints.minWidth, maxWidth: constraints.maxWidth);
    return constraints.constrain(Size(_painter.width, _shownHeight()));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    _layoutText(minWidth: constraints.minWidth, maxWidth: constraints.maxWidth);
    return _painter.computeDistanceToActualBaseline(baseline);
  }

  @override
  void performLayout() {
    _layoutText(minWidth: constraints.minWidth, maxWidth: constraints.maxWidth);
    size = constraints.constrain(Size(_painter.width, _shownHeight()));
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final config = _config!;
    if (config.text.isEmpty) {
      return;
    }
    final canvas = context.canvas;
    canvas.save();
    // Lines still growing in sit partly below the box: keep them inside.
    canvas.clipRect(offset & size);
    for (var i = 0; i < _lines.length && i < _progress.length; i++) {
      final p = _progress[i];
      if (p <= 0) {
        continue;
      }
      final line = _lines[i];
      final band = Rect.fromLTWH(
        offset.dx,
        offset.dy + line.top,
        size.width,
        line.height,
      );
      canvas.save();
      // Clip after the shift so the band holds only this line while it
      // rises; the line below is not shown yet.
      canvas.translate(0, (1 - p) * config.lineRise);
      canvas.clipRect(band);
      if (p < 1) {
        canvas.saveLayer(band, Paint()..color = Color.fromRGBO(0, 0, 0, p));
        _painter.paint(canvas, offset);
        canvas.restore();
      } else {
        _painter.paint(canvas, offset);
      }
      canvas.restore();
    }
    canvas.restore();
  }
}
