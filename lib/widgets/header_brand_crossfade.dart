import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/header_brand_constants.dart';

/// Crossfades Noa / LAB header logos while swiping Home ↔ MiniApp.
class HeaderBrandCrossfade extends StatelessWidget {
  const HeaderBrandCrossfade({
    super.key,
    required this.pagePosition,
    required this.settingsOpen,
    this.width = HeaderBrandConstants.logoWidth,
    this.onTap,
    this.onLongPress,
  });

  final double pagePosition;
  final bool settingsOpen;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final height = width / HeaderBrandConstants.logoAspectRatio;
    final brands = <_HeaderBrandLayer>[
      const _HeaderBrandLayer(
        pageIndex: HeaderBrandConstants.homePageIndex,
        filledAsset: HeaderBrandConstants.noaOutlined,
        outlinedAsset: HeaderBrandConstants.noaFilled,
      ),
      const _HeaderBrandLayer(
        pageIndex: HeaderBrandConstants.miniAppPageIndex,
        filledAsset: HeaderBrandConstants.labFilled,
      ),
    ];

    final content = SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          for (final brand in brands)
            _BrandLogoLayer(
              assetPath: settingsOpen && brand.outlinedAsset != null
                  ? brand.outlinedAsset!
                  : brand.filledAsset,
              opacity: HeaderBrandConstants.crossfadeOpacity(
                brand.pageIndex,
                pagePosition,
              ),
              width: width,
              height: height,
            ),
        ],
      ),
    );

    if (onTap == null && onLongPress == null) {
      return content;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, onLongPress: onLongPress, child: content),
    );
  }
}

class _HeaderBrandLayer {
  const _HeaderBrandLayer({
    required this.pageIndex,
    required this.filledAsset,
    this.outlinedAsset,
  });

  final int pageIndex;
  final String filledAsset;
  final String? outlinedAsset;
}

class _BrandLogoLayer extends StatelessWidget {
  const _BrandLogoLayer({
    required this.assetPath,
    required this.opacity,
    required this.width,
    required this.height,
  });

  final String assetPath;
  final double opacity;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0.001) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Image.asset(
          assetPath,
          width: width,
          height: height,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        ),
      ),
    );
  }
}
