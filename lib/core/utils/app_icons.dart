import 'package:material_ui/material_ui.dart';
import 'package:noa/core/utils/icon_svg_data.dart';
import 'package:noa/widgets/svg_icon.dart';

/// App-facing icon aliases over [IconSvgData] (only symbols still referenced).
class AppIcons {
  static const String chat = IconSvgData.message;
  static const String mic = IconSvgData.mic;
  static const String hack = IconSvgData.analytics;
  static const String chevronRight = IconSvgData.chevron_right;
  static const String trash = IconSvgData.trash;

  // Authentication
  static const String apple = IconSvgData.fa_apple;
  static const String google = IconSvgData.fa_google;
  static const String email = IconSvgData.mail;

  // Program editor
  static const String add = IconSvgData.plus;
  static const String addBold = IconSvgData.plusBold;
  static const String playArrow = IconSvgData.play;
  static const String stop = IconSvgData.close;
  static const String save = IconSvgData.bookmark;

  static Widget icon(String iconData, {Color? color, double size = 24}) {
    return SvgIcon(iconData, color: color, size: size);
  }

  static Widget pixelIcon(String iconData, {Color? color, double size = 24}) {
    return SvgIcon(
      iconData,
      color: color ?? const Color(0xFF0F0F0F),
      size: size,
    );
  }
}
