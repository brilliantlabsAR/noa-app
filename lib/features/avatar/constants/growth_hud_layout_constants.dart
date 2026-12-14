import 'package:material_ui/material_ui.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';

/// Layout for the Growth HUD (Attributes card under the player avatar).
abstract final class GrowthHudLayoutConstants {
  static const double pageDotsHeight = 0;

  /// Open / close motion for sheet, avatar fly-up, and backdrop blur.
  static const Duration openAnimationDuration = Duration(milliseconds: 320);

  /// Light frost behind Attributes — map stays readable.
  static const double backdropBlurSigma = 3;

  /// Soft dim over the blurred map so the HUD card reads clearly.
  static const Color backdropDimColor = Color(0xFF000000);

  /// Peak dim alpha while the HUD is open (lighter so tiles stay visible).
  static const double backdropDimOpacity = 0.14;

  /// Sheet dismiss: drag distance (px) or flick velocity (px/s).
  static const double sheetDismissDistance = 120;
  static const double sheetDismissFlickVelocity = 300;

  /// Home persistent avatar size — fly-up starts from this scale.
  static const double homeAvatarSize = AvatarMapLayoutConstants.homeAvatarSize;

  /// Fraction of avatar height tucked under the sheet top edge.
  /// Keep low so the Attributes avatar stays fully visible above the card.
  static const double avatarCardOverlapFraction = 0.04;

  /// Matches [HomeChatInput] pill height in [NoaChatInputBar].
  static const double chatInputBarHeight = 44;

  /// Shell positions chat input `padding.bottom + 8`.
  static const double chatInputBottomMargin = 8;

  /// White card height as a fraction of full screen — taller so sheet fills to bottom.
  static const double cardHeightFraction = 0.62;
  static const double cardHeightFractionMin = 0.68;
  static const double cardHeightFractionMax = 0.82;

  static const double headerTitleFontSize = 20;

  static const double statNameFontSize = 18;
  static const double statLevelFontSize = 12;
  static const double statSummaryFontSize = 12;

  /// Top-slot player avatar (stats / Attributes page).
  static const double statsTopAvatarSize = 220;

  static const double cardInnerTopPadding = 8;

  static const double maxTopSlotHeight = statsTopAvatarSize;

  static double get maxAvatarCardOverlap =>
      statsTopAvatarSize * avatarCardOverlapFraction;

  /// Open sheet sits flush on the device bottom (covers chat). Inner pages
  /// still pad [sheetContentBottomInset] for the home indicator.
  static double hudBottomInset(BuildContext context) {
    return 0;
  }

  /// Safe-area padding for scroll content inside the flush sheet.
  static double sheetContentBottomInset(BuildContext context) {
    return MediaQuery.paddingOf(context).bottom;
  }

  static double cardHeight(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    final target = screenHeight * cardHeightFraction;
    final preferred = target.clamp(
      screenHeight * cardHeightFractionMin,
      screenHeight * cardHeightFractionMax,
    );
    // Leave room for the full avatar standing on the sheet top edge.
    final maxHeight =
        screenHeight -
        media.padding.top -
        maxTopSlotHeight -
        pageDotsHeight +
        maxAvatarCardOverlap -
        8;
    final upper = maxHeight < 280 ? 280.0 : maxHeight;
    return preferred.clamp(280.0, upper);
  }

  static double blockHeight(double cardH) {
    // Top slot is [maxTopSlotHeight] so the avatar's feet sit on the card.
    return maxTopSlotHeight + cardH + pageDotsHeight - maxAvatarCardOverlap;
  }
}
