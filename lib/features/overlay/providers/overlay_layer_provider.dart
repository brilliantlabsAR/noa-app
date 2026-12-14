import 'package:noa/features/overlay/providers/overlay_controllers_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'overlay_layer_provider.g.dart';

/// Enum defining the different types of overlays that can be displayed
enum OverlayType {
  /// Global chat overlay
  chat,

  /// Tooltip overlays for UI guidance
  tooltip,

  /// Help and information overlays
  help,
}

/// Provider that manages non-blocking overlay layers for the application.
///
/// This provider handles multiple concurrent overlays using a Set to track
/// which overlay types are currently visible. Overlays are non-blocking and
/// can coexist simultaneously.
@Riverpod(keepAlive: true)
class GlobalOverlayLayer extends _$GlobalOverlayLayer {
  @override
  Set<OverlayType> build() {
    return {};
  }

  /// Shows the chat overlay, ignoring duplicate requests
  void showChat() {
    if (state.contains(OverlayType.chat)) {
      return;
    }
    state = {...state, OverlayType.chat};
    // Automatically show the OverlayPortal
    ref.read(overlayControllerProvider).show();
  }

  /// Hides the chat overlay
  void hideChat() {
    if (!state.contains(OverlayType.chat)) {
      return;
    }
    state = {...state}..remove(OverlayType.chat);
    // Automatically hide the OverlayPortal when all overlays are gone
    if (state.isEmpty) {
      ref.read(overlayControllerProvider).hide();
    }
  }

  /// Shows a tooltip overlay
  void showTooltip() {
    if (state.contains(OverlayType.tooltip)) {
      return;
    }
    state = {...state, OverlayType.tooltip};
    // Automatically show the OverlayPortal
    ref.read(overlayControllerProvider).show();
  }

  /// Hides the tooltip overlay
  void hideTooltip() {
    if (!state.contains(OverlayType.tooltip)) {
      return;
    }
    state = {...state}..remove(OverlayType.tooltip);
    // Automatically hide the OverlayPortal when all overlays are gone
    if (state.isEmpty) {
      ref.read(overlayControllerProvider).hide();
    }
  }

  /// Shows a help overlay
  void showHelp() {
    if (state.contains(OverlayType.help)) {
      return;
    }
    state = {...state, OverlayType.help};
    // Automatically show the OverlayPortal
    ref.read(overlayControllerProvider).show();
  }

  /// Hides the help overlay
  void hideHelp() {
    if (!state.contains(OverlayType.help)) {
      return;
    }
    state = {...state}..remove(OverlayType.help);
    // Automatically hide the OverlayPortal when all overlays are gone
    if (state.isEmpty) {
      ref.read(overlayControllerProvider).hide();
    }
  }

  /// Checks if a specific overlay type is currently visible
  ///
  /// [type] - The overlay type to check
  /// Returns true if the overlay is visible, false otherwise
  bool isVisible(OverlayType type) {
    return state.contains(type);
  }

  /// Hides all currently active overlays
  void hideAll() {
    if (state.isEmpty) {
      return;
    }
    state = {};
    // Automatically hide the OverlayPortal when clearing all overlays
    ref.read(overlayControllerProvider).hide();
  }

  /// Gets the count of currently visible overlays
  int get visibleCount => state.length;

  /// Checks if any overlays are currently visible
  bool get hasVisibleOverlays => state.isNotEmpty;
}
