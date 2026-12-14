import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'overlay_controllers_provider.g.dart';

/// Model to hold the controller instances as state
class OverlayControllersState {
  final OverlayPortalController overlayController;
  final OverlayPortalController modalController;

  const OverlayControllersState({
    required this.overlayController,
    required this.modalController,
  });
}

/// Provider that manages OverlayPortalController instances for the two overlay layers
@Riverpod(keepAlive: true)
class OverlayControllers extends _$OverlayControllers {
  @override
  OverlayControllersState build() {
    // Initialize controllers and return as state
    return OverlayControllersState(
      overlayController: OverlayPortalController(),
      modalController: OverlayPortalController(),
    );
  }
}

// ============================================================================
// Convenience Providers for Direct Controller Access
// ============================================================================

/// Provider for the non-blocking overlays layer controller
@riverpod
OverlayPortalController overlayController(Ref ref) {
  return ref.watch(overlayControllersProvider).overlayController;
}

/// Provider for the blocking modals layer controller
@riverpod
OverlayPortalController modalController(Ref ref) {
  return ref.watch(overlayControllersProvider).modalController;
}
