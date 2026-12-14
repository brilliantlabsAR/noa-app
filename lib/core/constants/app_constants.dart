import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/global/header_system.dart';

/// Application-wide constants for responsive sizing and typography.
///
/// This class provides a centralized font sizing system that scales
/// responsively based on screen width while maintaining readability
/// across different device sizes.
///
/// Base screen width: 400px
/// Scaling range: 0.8x - 1.5x (clamped)
class AppConstants {
  /// Private constructor to prevent instantiation
  AppConstants._();

  // ============================================================================
  // Base Font Sizes (at 400px screen width)
  // ============================================================================

  /// Tiny text size (8px base)
  /// Typically used for captions, labels, or small UI elements
  static const double fontSizeTiny = 8.0;

  /// Body text size (12px base)
  /// Standard text size for general content
  static const double fontSizeBody = 12.0;

  /// Subtitle text size (14px base)
  /// Used for section subtitles or emphasized body text
  static const double fontSizeSubtitle = 14.0;

  /// Title text size (18px base)
  /// Used for card titles, dialog headers, etc.
  static const double fontSizeTitle = 18.0;

  /// Large title text size (24px base)
  /// Used for page headers and major section titles
  static const double fontSizeLargeTitle = 24.0;

  // ============================================================================
  // Responsive Scaling Configuration
  // ============================================================================

  /// Base screen width for responsive calculations (400px)
  static const double baseScreenWidth = 400.0;

  /// Minimum scaling factor (prevents text from becoming too small)
  static const double minScaleFactor = 0.8;

  /// Maximum scaling factor (prevents text from becoming too large)
  static const double maxScaleFactor = 1.5;

  // ============================================================================
  // Typography Constants
  // ============================================================================

  /// Standard letter spacing for body text
  static const double letterSpacingNormal = 0.0;

  /// Tight letter spacing for compact text
  static const double letterSpacingTight = -0.5;

  /// Wide letter spacing for headings
  static const double letterSpacingWide = 0.5;

  /// Extra wide letter spacing for emphasis
  static const double letterSpacingExtraWide = 1.0;

  /// Tight line height for compact layouts
  static const double lineHeightTight = 1.2;

  /// Normal line height for body text
  static const double lineHeightNormal = 1.5;

  /// Relaxed line height for readability
  static const double lineHeightRelaxed = 1.8;

  // ============================================================================
  // Responsive Font Sizing Method
  // ============================================================================

  /// Calculates a responsive font size based on screen width.
  ///
  /// The calculation uses the formula:
  /// `baseSize * clamp(screenWidth / 400, 0.8, 1.5)`
  ///
  /// This ensures:
  /// - On 400px screens: exact base size
  /// - On smaller screens (e.g., 320px): 0.8x base size (minimum)
  /// - On larger screens (e.g., 600px+): 1.5x base size (maximum)
  ///
  /// Example usage:
  /// ```dart
  /// Text(
  ///   'Hello World',
  ///   style: TextStyle(
  ///     fontSize: AppConstants.getResponsiveFontSize(
  ///       AppConstants.fontSizeBody,
  ///       context,
  ///     ),
  ///   ),
  /// )
  /// ```
  ///
  /// [baseSize] The base font size at 400px screen width
  /// [context] BuildContext to access MediaQuery
  ///
  /// Returns the calculated responsive font size
  static double getResponsiveFontSize(double baseSize, BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scaleFactor = (screenWidth / baseScreenWidth).clamp(
      minScaleFactor,
      maxScaleFactor,
    );
    return baseSize * scaleFactor;
  }

  /// Helper method to get responsive tiny text size
  static double getTinySize(BuildContext context) =>
      getResponsiveFontSize(fontSizeTiny, context);

  /// Helper method to get responsive body text size
  static double getBodySize(BuildContext context) =>
      getResponsiveFontSize(fontSizeBody, context);

  /// Helper method to get responsive subtitle text size
  static double getSubtitleSize(BuildContext context) =>
      getResponsiveFontSize(fontSizeSubtitle, context);

  /// Helper method to get responsive title text size
  static double getTitleSize(BuildContext context) =>
      getResponsiveFontSize(fontSizeTitle, context);

  /// Helper method to get responsive large title text size
  static double getLargeTitleSize(BuildContext context) =>
      getResponsiveFontSize(fontSizeLargeTitle, context);
}

/// Layout constants for consistent chat/avatar positioning and spacing.
///
/// This class provides centralized layout constants that ensure consistent
/// positioning of UI elements across the application, particularly for
/// chat bubbles, avatars, and their relationships to headers and navigation.
class LayoutConstants {
  /// Private constructor to prevent instantiation
  LayoutConstants._();

  // ============================================================================
  // Spacing Constants
  // ============================================================================

  /// Gap between chat bubble bottom and avatar top (24px)
  /// This ensures proper visual separation between the chat bubble
  /// and the avatar while maintaining visual cohesion
  static const double chatBubbleToAvatarGap = 24.0;

  /// Gap between header bottom and bubble top (48px)
  /// Provides breathing room between the page header and chat content
  static const double headerToBubbleGap = 48.0;

  /// Standard bottom navigation height (96px)
  /// Used for calculating available screen space
  static const double bottomNavigationHeight = 96.0;

  // ============================================================================
  // Dynamic Layout Calculations
  // ============================================================================

  /// Calculates the chat bubble height based on available screen space.
  ///
  /// The calculation takes into account:
  /// - Screen height
  /// - Dynamic header height (including safe area)
  /// - Bottom navigation height
  /// - Bottom safe area (for devices with notches/home indicators)
  ///
  /// The bubble occupies 17% of the remaining vertical space after
  /// accounting for headers and navigation.
  ///
  /// Example usage:
  /// ```dart
  /// final bubbleHeight = LayoutConstants.calculateBubbleHeight(context);
  /// Container(
  ///   height: bubbleHeight,
  ///   child: ChatBubble(),
  /// )
  /// ```
  ///
  /// [context] BuildContext to access MediaQuery and screen dimensions
  ///
  /// Returns the calculated bubble height in logical pixels
  static double calculateBubbleHeight(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final headerHeight = HeaderSystem.calculateTotalHeaderHeight(context);
    const bottomNavHeight = bottomNavigationHeight;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final remainingHeight =
        screenHeight - headerHeight - bottomNavHeight - safeBottom;
    return remainingHeight * 0.17; // 17% of remaining space
  }
}
