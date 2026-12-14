import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Global app background that provides consistent theming across all pages.
/// Place as the bottom layer in the app's [Stack].
class AppBackground extends StatelessWidget {
  final bool showBackground;

  const AppBackground({super.key, this.showBackground = true});

  /// Navy fill behind the retro texture (matches login / splash).
  static const Color baseColor = AppColors.appSurfaceDark;

  /// `bgRetroBlue.png` has a flat band in the bottom ~15%. Scale from the top
  /// so the map texture continues to the screen edge.
  static const double _textureScale = 1.18;

  @override
  Widget build(BuildContext context) {
    if (!showBackground) {
      return const ColoredBox(color: baseColor);
    }

    return ColoredBox(
      color: baseColor,
      child: ClipRect(
        child: Transform.scale(
          scale: _textureScale,
          alignment: Alignment.topCenter,
          child: const SizedBox.expand(
            child: DecoratedBox(
              decoration: BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/images/bgRetroBlue.png'),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
