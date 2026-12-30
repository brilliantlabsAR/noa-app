import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/services/captions/captions_screen.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

/// Halo's round panel drawing a caption screen as the glass does: the same
/// block and "CC" mark as `view/captions_view.lua`, in the same Dogica font.
class CaptionsHaloPreview extends StatelessWidget {
  const CaptionsHaloPreview({
    super.key,
    required this.texts,
    required this.fontPx,
    required this.rows,
    this.size = 200,
  });

  final List<CaptionText> texts;
  final int fontPx;
  final int rows;
  final double size;

  @override
  Widget build(BuildContext context) {
    final geometry = TeleprompterGeometry.of(fontPx: fontPx, rows: rows);
    final lines = CaptionsScreen.build(texts, geometry);
    return Semantics(
      image: true,
      label: 'Halo preview: ${lines.map((l) => l.text).join(' ')}',
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _CaptionsPanelPainter(geometry: geometry, lines: lines),
          ),
        ),
      ),
    );
  }
}

class _CaptionsPanelPainter extends CustomPainter {
  _CaptionsPanelPainter({required this.geometry, required this.lines});

  final TeleprompterGeometry geometry;
  final List<CaptionLine> lines;

  // Glass colours (Lua COLORS / MARK) and the battery ring hint.
  static const Map<CaptionLineKind, Color> _colors = {
    CaptionLineKind.done: Color(0xFFFFFFFF),
    CaptionLineKind.inProgress: Color(0xFF9A9A9A),
    CaptionLineKind.original: Color(0xFF5A5A5A),
  };
  static const Color _mark = Color(0xFF3C8CFF);
  static const Color _ring = Color(0xFF2A2A2A);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / TeleprompterGeometry.panel;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, size.width / 2, Paint()..color = Colors.black);
    canvas.drawCircle(
      center,
      118.5 * scale,
      Paint()
        ..color = _ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17 * scale,
    );
    _text(canvas, 'CC', 120, geometry.y - 14, 8, _mark, scale);
    for (var i = 0; i < lines.length; i++) {
      _text(
        canvas,
        lines[i].text,
        geometry.x,
        geometry.y + i * geometry.lineHeight,
        geometry.fontPx,
        _colors[lines[i].kind]!,
        scale,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    int x,
    int y,
    int fontPx,
    Color color,
    double scale,
  ) {
    TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: AppFonts.smooth,
            fontSize: fontPx * scale,
            height: 1,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )
      ..layout()
      ..paint(canvas, Offset(x * scale, y * scale));
  }

  @override
  bool shouldRepaint(_CaptionsPanelPainter old) => true;
}
