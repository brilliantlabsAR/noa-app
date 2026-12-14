import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders an inline SVG string (same role as the old Iconify widget).
class SvgIcon extends StatelessWidget {
  final String icon;
  final Color? color;
  final double? size;

  const SvgIcon(this.icon, {super.key, this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      icon,
      colorFilter: color != null
          ? ColorFilter.mode(color!, BlendMode.srcIn)
          : null,
      width: size,
      height: size,
      alignment: Alignment.center,
    );
  }
}
