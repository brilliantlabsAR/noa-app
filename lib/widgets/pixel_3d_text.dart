import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

class Pixel3DText extends StatelessWidget {
  final String text;
  final double fontSize;

  const Pixel3DText({super.key, required this.text, this.fontSize = 32});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: SharedWidgetTheme.pixel3dTitle(context, fontSize: fontSize),
    );
  }
}
