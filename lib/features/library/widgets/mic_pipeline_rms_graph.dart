import 'dart:collection';

import 'package:material_ui/material_ui.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';

/// Rolling history of level + VAD + WW (aec_compare-style graph).
class MicPipelineRmsGraphController extends ChangeNotifier {
  MicPipelineRmsGraphController({this.capacity = 240});

  final int capacity;
  final ListQueue<double> _level = ListQueue<double>();
  final ListQueue<double> _vad = ListQueue<double>();
  final ListQueue<double> _ww = ListQueue<double>();

  UnmodifiableListView<double> get level => UnmodifiableListView(_level);
  UnmodifiableListView<double> get vad => UnmodifiableListView(_vad);
  UnmodifiableListView<double> get ww => UnmodifiableListView(_ww);

  void add(double level, double vad, double ww) {
    _level.addLast(level.clamp(0.0, 1.0));
    _vad.addLast(vad.clamp(0.0, 1.0));
    _ww.addLast(ww.clamp(0.0, 1.0));
    while (_level.length > capacity) {
      _level.removeFirst();
    }
    while (_vad.length > capacity) {
      _vad.removeFirst();
    }
    while (_ww.length > capacity) {
      _ww.removeFirst();
    }
    notifyListeners();
  }

  void clear() {
    _level.clear();
    _vad.clear();
    _ww.clear();
    notifyListeners();
  }
}

class MicPipelineRmsGraph extends StatelessWidget {
  const MicPipelineRmsGraph({
    super.key,
    required this.controller,
    this.levelColor = Colors.tealAccent,
    this.vadColor = Colors.orangeAccent,
    this.wwColor = Colors.purpleAccent,
    this.height = 140,
  });

  final MicPipelineRmsGraphController controller;
  final Color levelColor;
  final Color vadColor;
  final Color wwColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _swatch(context, levelColor, 'Level'),
            const SizedBox(width: 12),
            _swatch(context, vadColor, 'VAD'),
            const SizedBox(width: 12),
            _swatch(context, wwColor, 'WW'),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              return CustomPaint(
                painter: _MicPipelineGraphPainter(
                  controller.level,
                  controller.vad,
                  controller.ww,
                  controller.capacity,
                  levelColor,
                  vadColor,
                  wwColor,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _swatch(BuildContext context, Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 3, color: c),
        const SizedBox(width: 4),
        Text(
          label,
          style: LibraryDevPanelTheme.panelBody(context).copyWith(fontSize: 11),
        ),
      ],
    );
  }
}

class _MicPipelineGraphPainter extends CustomPainter {
  _MicPipelineGraphPainter(
    this.level,
    this.vad,
    this.ww,
    this.capacity,
    this.levelColor,
    this.vadColor,
    this.wwColor,
  );

  final List<double> level;
  final List<double> vad;
  final List<double> ww;
  final int capacity;
  final Color levelColor;
  final Color vadColor;
  final Color wwColor;

  static const double _topPad = 6;
  static const double _botPad = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF101418),
    );
    canvas.clipRect(Offset.zero & size);

    final plotH = (size.height - _topPad - _botPad).clamp(1.0, size.height);
    double yOf(double v) => _topPad + plotH * (1 - v);

    final grid = Paint()
      ..color = Colors.white24
      ..strokeWidth = 0.5;
    for (final f in const [0.0, 0.25, 0.5, 0.75, 1.0]) {
      final y = yOf(f);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    _drawSeries(canvas, size, yOf, ww, wwColor, fill: false);
    _drawSeries(canvas, size, yOf, vad, vadColor, fill: false);
    _drawSeries(canvas, size, yOf, level, levelColor, fill: true);
  }

  void _drawSeries(
    Canvas canvas,
    Size size,
    double Function(double) yOf,
    List<double> data,
    Color color, {
    required bool fill,
  }) {
    if (data.isEmpty) {
      return;
    }
    final base = yOf(0);
    final dx = size.width / (capacity - 1);
    final path = Path();
    final fillPath = Path();
    for (var i = 0; i < data.length; i++) {
      final x = i * dx;
      final y = yOf(data[i]);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, base);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    if (fill) {
      fillPath.lineTo((data.length - 1) * dx, base);
      fillPath.close();
      canvas.drawPath(fillPath, Paint()..color = color.withValues(alpha: 0.13));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_MicPipelineGraphPainter old) => true;
}
