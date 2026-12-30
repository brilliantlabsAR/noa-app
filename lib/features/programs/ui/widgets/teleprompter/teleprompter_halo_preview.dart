import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

/// Halo's round panel drawing Teleprompter text exactly as the glass does:
/// same block, wrap, scroll and word colours ([TeleprompterLayout] mirrors the
/// Lua view), in the same Dogica font, scaled to [size].
class TeleprompterHaloPreview extends StatelessWidget {
  const TeleprompterHaloPreview({
    super.key,
    required this.words,
    required this.fontPx,
    required this.rows,
    required this.currentWord,
    this.size = 200,
  });

  final List<String> words;
  final int fontPx;
  final int rows;

  /// 1-based highlighted word.
  final int currentWord;
  final double size;

  @override
  Widget build(BuildContext context) {
    final geometry = TeleprompterGeometry.of(fontPx: fontPx, rows: rows);
    final layout = TeleprompterLayout.of(words, geometry);
    final shown = words.take(12).join(' ');
    return Semantics(
      image: true,
      label: 'Halo preview: $shown',
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _HaloPanelPainter(
              layout: layout,
              words: words,
              currentWord: currentWord,
            ),
          ),
        ),
      ),
    );
  }
}

class _HaloPanelPainter extends CustomPainter {
  _HaloPanelPainter({
    required this.layout,
    required this.words,
    required this.currentWord,
  });

  final TeleprompterLayout layout;
  final List<String> words;
  final int currentWord;

  static const Color _panel = Color(0xFF000000);
  // Battery ring hint (bg_view draws 110..127 on the glass).
  static const Color _ring = Color(0xFF2A2A2A);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / TeleprompterGeometry.panel;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, size.width / 2, Paint()..color = _panel);
    canvas.drawCircle(
      center,
      118.5 * scale,
      Paint()
        ..color = _ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17 * scale,
    );

    final geometry = layout.geometry;
    final top = layout.topFor(currentWord);
    final lastLine = top + geometry.rows;
    for (final piece in layout.pieces) {
      if (piece.line < top || piece.line >= lastLine) {
        continue;
      }
      final x = geometry.x + piece.col * geometry.fontPx;
      final y = geometry.y + (piece.line - top) * geometry.lineHeight;
      final painter = TextPainter(
        text: TextSpan(
          text: piece.text,
          style: TextStyle(
            fontFamily: AppFonts.smooth,
            fontSize: geometry.fontPx * scale,
            height: 1,
            color: _colorOf(piece.word),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      painter.paint(canvas, Offset(x * scale, y * scale));
    }
  }

  Color _colorOf(int word) {
    final rgb = switch (word + 1) {
      final w when w < currentWord => TeleprompterGeometry.readRgb,
      final w when w == currentWord => TeleprompterGeometry.currentRgb,
      _ => TeleprompterGeometry.aheadRgb,
    };
    return Color(0xFF000000 | rgb);
  }

  @override
  bool shouldRepaint(_HaloPanelPainter old) {
    return old.layout != layout ||
        old.currentWord != currentWord ||
        !identical(old.words, words);
  }
}
