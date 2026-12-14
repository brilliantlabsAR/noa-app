import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';

class AppTheme {
  // Font constant sourced from AppFonts.pixel

  // Generic Text Styles
  static const TextStyle textDisplayLarge = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 24,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
    height: 1.1,
    letterSpacing: 0,
  );

  static const TextStyle textTitleMedium = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 18,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
  );

  static const TextStyle textTitleLarge = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 24,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
    height: 1.1,
    letterSpacing: 0,
  );

  static const TextStyle textBodyLarge = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
  );

  /// Primary default body (maps to [TextTheme.bodyMedium]).
  static const TextStyle textBodyMedium = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
    height: 1.5,
    letterSpacing: 0,
  );

  /// Muted body — use only on dark surfaces or as intentional low-contrast fill.
  static const TextStyle textBodyMediumMuted = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorLightGray,
    height: 1.5,
    letterSpacing: 0,
  );

  static const TextStyle textBodyMediumGrey = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 15, // Example size, from login.dart subtitle
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
  );

  static const TextStyle textBodyMediumWhite = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 15, // Example size, from login.dart subtitle
    fontWeight: FontWeight.w500,
    color: AppColors.textColorWhite,
  );

  static const TextStyle textBodyMediumPink = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.iconColorNoisePink,
  );

  static const TextStyle textBodySmall = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
  );

  static const TextStyle textLabelSmall = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 10, // Example size, from login.dart bottom links
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
    height: 2.0, // 20 / 10
    letterSpacing: 0,
  );

  static const TextStyle textLabelSmallPink = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: AppColors.iconColorNoisePink,
    height: 2.0, // 20 / 10
    letterSpacing: 0,
  );

  // Custom text styles will be added here as needed, e.g.:
  static const TextStyle customText17Black = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 17,
    fontWeight: FontWeight.w500,
    color: AppColors
        .textColorBlack, // Assuming Colors.black is AppColors.textColorBlack
    height: 22 / 17,
    letterSpacing: 0, // Assuming default letterspacing if not specified
  );

  static const TextStyle customText17Grey = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 17,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
    height: 22 / 17,
    letterSpacing: 0, // Assuming default letterspacing if not specified
  );

  static const TextStyle customText13W500 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color:
        AppColors.textPrimaryLight, // Default color for Text is usually black
  );

  static const TextStyle textBodyMediumBlack = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
    height: 1.5,
    letterSpacing: 0,
  );

  static const TextStyle customText13PinkGreyW500 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorPinkGrey,
    height: 1.3,
    letterSpacing: 0,
  );

  static const TextStyle customText13IconBlackW500 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.iconColorBlack,
    letterSpacing: 0,
  );

  static const TextStyle customText17GreyHint = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 17,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
    height: 1.5,
    letterSpacing: 0.01,
  );

  static const TextStyle textBodyLargeGrey = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
    height: 1.5,
  );

  static const TextStyle textLabelSmallPinkW700 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 10,
    fontWeight: FontWeight.w700, // Bold for links
    color: AppColors.iconColorNoisePink,
    height: 2.0,
    letterSpacing: 0,
  );

  static const TextStyle textLabelSmallBlackW500 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
    height: 2.0,
    letterSpacing: 0,
  );

  // Mobile-optimized text styles for high contrast and readability
  static const TextStyle mobileNodeTitle = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 15,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimaryLight,
    height: 1.2,
    letterSpacing: 0,
  );

  static const TextStyle mobileNodeDescription = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textColorGrey,
    height: 1.4,
    letterSpacing: 0,
  );

  static const TextStyle mobileNodeCategory = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 11,
    fontWeight: FontWeight.bold,
    color: AppColors.textColorGrey,
    height: 1.2,
    letterSpacing: 0,
  );

  static const TextStyle mobileNodeBadge = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 9,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimaryLight,
    height: 1.1,
    letterSpacing: 0,
  );

  static const TextStyle customText20BlackW500 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 20,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
    letterSpacing: 0.01,
    height: 1.3,
  );

  static const TextStyle customText17GreyW400 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 17,
    fontWeight: FontWeight.w400,
    color: AppColors.textColorGrey,
    height: 22 / 17,
    letterSpacing: 0,
  );

  static const TextStyle customText16HintW400 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    color: Color(0x543C3C43), // Specific hint color from account_default_page
  );

  static const TextStyle customText13GreyW700 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.sectionTitleColor,
    height: 16 / 13, // 16px line height / 13px font size
    letterSpacing: 0,
  );

  static const TextStyle customText17BlackW400 = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 17,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimaryLight,
    height: 22 / 17, // Assuming same height as other 17 W400
    letterSpacing: 0, // Assuming default letterspacing
  );

  static const TextStyle textBodySmallBlack = TextStyle(
    fontFamily: AppFonts.pixel,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimaryLight,
  );

  static ListTileThemeData get _listTileTheme {
    return const ListTileThemeData(iconColor: AppColors.iconColorBlack);
  }

  static ThemeData get lightTheme {
    return ThemeData(
      brightness: Brightness.light,
      primaryColor: AppColors.primaryColor,
      scaffoldBackgroundColor: AppColors
          .colorNoiseBG, // Or Colors.white based on common page backgrounds
      fontFamily: AppFonts.pixel,
      listTileTheme: _listTileTheme,
      textTheme: const TextTheme(
        displayLarge:
            textDisplayLarge, // For very large text, like login page title
        titleMedium: textTitleMedium, // For page titles or section headers
        bodyLarge: textBodyLarge, // For primary button text, input field text
        bodyMedium: textBodyMedium, // Primary default body text
        bodySmall: textBodySmall, // Secondary text, labels, hints
        labelSmall: textLabelSmall, // For very small text, captions, links
        titleLarge: textTitleLarge, // For page titles or section headers
      ),
      colorScheme: const ColorScheme.light(
        primary: AppColors.primaryColor,
        secondary: AppColors
            .colorNoiseBG, // Adjust if you have a distinct secondary color
        inverseSurface: AppColors.colorNoiseBG,
        surface: AppColors
            .colorNoiseBG, // Background for cards, dialogs, text fields
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.textPrimaryLight,
        error: Colors.red,
        onError: Colors.white,
        brightness: Brightness.light,
        // Utilize AppColors for other scheme colors as needed
        primaryContainer: AppColors.primaryColor, // Example
        secondaryContainer: AppColors.successColor, // Example
        tertiary: AppColors.textColorPinkGrey, // Example
        // ... and so on for other ColorScheme properties
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryColor,
          foregroundColor: Colors.white,
          textStyle: textBodyLarge.copyWith(
            color: Colors.white,
          ), // ensure button text is DogicaPixel
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor:
              AppColors.primaryColor, // Default color for text buttons
          textStyle: textBodySmall.copyWith(
            color: AppColors.iconColorNoisePink,
          ), // ensure text button text is DogicaPixel
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: textBodyLarge.copyWith(color: AppColors.iconColorGrey),
        border: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
        // Define other common input decoration properties
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.colorSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.iconColorBlack),
        titleTextStyle: textTitleMedium,
      ),
      // material_ui's Material 3 default scrim is ColorScheme.scrim at 32%;
      // keep the 54% black backdrop for dialogs and modal sheets that don't
      // pass their own barrierColor.
      dialogTheme: const DialogThemeData(barrierColor: Colors.black54),
      bottomSheetTheme: const BottomSheetThemeData(
        modalBarrierColor: Colors.black54,
      ),
      iconTheme: const IconThemeData(color: AppColors.iconColorBlack),
    );
  }
}

// It's good practice to also define any custom TextStyle that doesn't fit
// the standard TextTheme slots but are reused.

// Example of a more specific custom text style if needed:
// const TextStyle loginPageTitleStyle = TextStyle(
//   fontFamily: AppTheme._fontFamily,
//   color: AppColors.textColorBlack,
//   fontSize: 40,
//   fontWeight: FontWeight.w500,
//   letterSpacing: 0,
//   height: 1.1
// );
// This would typically be used directly: AppTheme.loginPageTitleStyle
