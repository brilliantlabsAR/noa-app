import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/widgets/pixel_3d_text.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

class NoaLogoHeader extends StatelessWidget {
  // Logo aspect ratio from assets/images/noa-logo-blue.png (246×98px)
  static const double _logoAspectRatio = 246.0 / 98.0; // ≈2.51:1

  /// Optional override for which logo asset to render.
  ///
  /// If not provided, we default to the filled logo (`HeaderBrandConstants.noaFilled`).
  final String? imagePath;
  final double? logoWidth;
  final double spacing;
  final double subtitleFontSize;
  final bool showText;
  final String? pixelatedText;
  final VoidCallback? onTap;

  const NoaLogoHeader({
    super.key,
    this.imagePath,
    this.logoWidth,
    this.spacing = 0,
    this.subtitleFontSize = AppConstants.fontSizeBody,
    this.showText = true,
    this.pixelatedText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final logoAssetPath = imagePath ?? HeaderBrandConstants.noaFilled;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: logoWidth,
          child: AspectRatio(
            aspectRatio: _logoAspectRatio,
            child: Image.asset(logoAssetPath, fit: BoxFit.contain),
          ),
        ),
        if (pixelatedText != null) ...[
          Pixel3DText(
            text: pixelatedText!,
            fontSize: AppConstants.fontSizeBody,
          ),
        ],
        SizedBox(height: spacing),
        if (showText && pixelatedText == null) ...[
          Text(
            'your daily AI assistant',
            style: SharedWidgetTheme.logoSubtitle(
              context,
              fontSize: subtitleFontSize,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );

    // Wrap in InkWell (with Material) if onTap is provided so taps give visual feedback.
    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(onTap: onTap, child: content),
      );
    }

    return content;
  }
}
