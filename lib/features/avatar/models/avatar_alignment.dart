import 'package:material_ui/material_ui.dart';

/// Alignment options for avatar positioning and layer arrangement
enum AvatarAlignment {
  /// Align to top position
  top,

  /// Align to center position
  center,

  /// Align to bottom position
  bottom;

  /// Get the Flutter Alignment for this enum value
  Alignment get alignmentValue {
    switch (this) {
      case AvatarAlignment.top:
        return Alignment.topCenter;
      case AvatarAlignment.center:
        return Alignment.center;
      case AvatarAlignment.bottom:
        return Alignment.bottomCenter;
    }
  }

  /// Custom alignment is not supported in this simple enum
  bool get isCustom => false;

  /// Get display name for UI
  String get displayName {
    switch (this) {
      case AvatarAlignment.top:
        return 'Top';
      case AvatarAlignment.center:
        return 'Center';
      case AvatarAlignment.bottom:
        return 'Bottom';
    }
  }
}
