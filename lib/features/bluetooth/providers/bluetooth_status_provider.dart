import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/overlay/providers/modal_layer_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'bluetooth_status_provider.freezed.dart';
part 'bluetooth_status_provider.g.dart';

/// Display states for the Bluetooth modal UI
enum ModalDisplayState {
  /// No modal shown, default state
  idle,

  /// Device disconnected, ready to scan/connect
  disconnected,

  /// Scanning for devices
  scanning,

  /// Connecting to device
  connecting,

  /// Connected and checking device status
  checking,

  /// Updating firmware via DFU
  updating,

  /// Uploading scripts/assets to device
  scriptUploading,

  /// Loading AI Models into memory
  aiModelLoading,

  /// Mandatory speaker voice calibration before audio pipeline
  speakerEnrollment,

  /// Successfully connected
  connected,

  /// Error occurred during connection/operation
  error,

  /// Device went offline after being connected
  offline,
}

/// Simple state holder for Bluetooth modal display
///
/// This is a DUMB state holder with no logic:
/// - Controller COMMANDS state via explicit methods
/// - Provider HOLDS state with no derivation or watching
/// - Modal DISPLAYS state from this provider
///
/// No debouncing, no mapping, no validation - just simple setters.
@freezed
sealed class BluetoothStatusState with _$BluetoothStatusState {
  const factory BluetoothStatusState({
    /// Current display state of the modal
    @Default(ModalDisplayState.idle) ModalDisplayState displayState,

    /// Whether modal is currently visible
    @Default(false) bool isVisible,

    /// Progress value for operations (0.0 to 1.0)
    @Default(0.0) double progress,

    /// Current phase description for progress operations
    String? currentPhase,

    /// Error message if displayState is error
    String? errorMessage,

    /// Whether auto-reconnect is enabled
    @Default(true) bool autoReconnectEnabled,
  }) = _BluetoothStatusState;
}

/// Simple state holder that BluetoothController explicitly controls
///
/// This provider maintains display state for the Bluetooth modal UI.
/// It has no business logic - just simple setters commanded by the controller.
@Riverpod(keepAlive: true)
class BluetoothStatus extends _$BluetoothStatus {
  @override
  BluetoothStatusState build() {
    // Initialize auto-reconnect from UserPrefs
    final userPrefs = UserPrefs();
    final autoReconnectEnabled =
        userPrefs.prefs.getBool('bluetooth_auto_reconnect_enabled') ?? true;

    return BluetoothStatusState(autoReconnectEnabled: autoReconnectEnabled);
  }

  /// Set the current display state
  ///
  /// For non-progress states (not updating/scriptUploading/aiModelLoading),
  /// this clears progress and phase information. For progress states, it
  /// preserves them.
  void setState(ModalDisplayState newState, {bool force = false}) {
    // Keep mandatory enrollment visible unless an explicit force (completed enroll).
    if (!force &&
        state.displayState == ModalDisplayState.speakerEnrollment &&
        newState == ModalDisplayState.connected) {
      return;
    }

    if (newState != ModalDisplayState.updating) {
      _settingsOpenedForFirmware = false;
    }

    final isProgressState =
        newState == ModalDisplayState.updating ||
        newState == ModalDisplayState.scriptUploading ||
        newState == ModalDisplayState.aiModelLoading ||
        newState == ModalDisplayState.speakerEnrollment;
    final preserveCompletedModelLoadProgress =
        newState == ModalDisplayState.connected &&
        (state.displayState == ModalDisplayState.aiModelLoading ||
            state.displayState == ModalDisplayState.speakerEnrollment) &&
        state.progress >= 1.0;

    state = state.copyWith(
      displayState: newState,
      progress: isProgressState
          ? state.progress
          : (preserveCompletedModelLoadProgress ? 1.0 : 0.0),
      currentPhase: isProgressState
          ? state.currentPhase
          : (preserveCompletedModelLoadProgress ? state.currentPhase : null),
      // Clear error message when transitioning away from error state
      errorMessage: newState == ModalDisplayState.error
          ? state.errorMessage
          : null,
    );
  }

  /// Update progress for long-running operations
  ///
  /// Progress is clamped to 0.0-1.0 range. Phase description is optional.
  void setProgress(double progress, [String? phase]) {
    // Clamp progress to valid range
    var clampedProgress = progress.clamp(0.0, 1.0);
    if (state.displayState == ModalDisplayState.aiModelLoading) {
      clampedProgress = clampedProgress.clamp(state.progress, 1.0);
    }

    state = state.copyWith(progress: clampedProgress, currentPhase: phase);
  }

  /// Set error state with message
  ///
  /// This automatically transitions to error display state.
  void setError(String message) {
    state = state.copyWith(
      displayState: ModalDisplayState.error,
      errorMessage: message,
      progress: 0.0,
      currentPhase: null,
    );
  }

  /// Whether [presentFirmwareUpdate] already opened Settings for the current
  /// update. Cleared when the display state leaves [ModalDisplayState.updating].
  bool _settingsOpenedForFirmware = false;

  /// Firmware update (Halo mcumgr, battery wait, Frame DFU): switch to the
  /// update screen and open Settings, whose inline panel shows it.
  ///
  /// Called on every progress event; Settings is opened once per update so a
  /// user who closes it is not pulled back on each tick. The battery wait
  /// must be visible: setup stays paused until the user taps Update there.
  void presentFirmwareUpdate({required double progress, String? phase}) {
    setState(ModalDisplayState.updating);
    setProgress(progress, phase);
    if (_settingsOpenedForFirmware) {
      return;
    }
    _settingsOpenedForFirmware = true;
    try {
      if (!ref.read(settingsOverlayOpenProvider)) {
        ref
            .read(settingsOverlayOpenProvider.notifier)
            .openWithTargetPx(_firmwareSettingsOpenPx);
      }
    } catch (_) {
      // Settings overlay not available (no shell yet): the update still runs.
    }
  }

  /// Same full-height open as other code paths that surface the panel.
  static const double _firmwareSettingsOpenPx = 2000;

  /// Show the modal. If user is on the Settings (scan) page, suppress the modal
  /// so the inline panel handles the flow.
  void show({bool force = false}) {
    try {
      final isSettingsOpen = ref.read(settingsOverlayOpenProvider);

      if (isSettingsOpen && !force) {
        // Ensure modal stays hidden while inline panel is visible.
        state = state.copyWith(isVisible: false);
        final modal = ref.read(modalLayerProvider);
        if (modal.activeModal == ModalType.bluetooth) {
          ref.read(modalLayerProvider.notifier).hide();
        }
        return;
      }
    } catch (_) {
      // If router not available, fall through to modal
    }

    // Default behavior: show modal via modal layer
    state = state.copyWith(isVisible: true);
    ref.read(modalLayerProvider.notifier).showBluetoothModal();
  }

  /// Hide the modal
  void hide() {
    state = state.copyWith(isVisible: false);
    // Trigger the modal layer to actually hide the modal
    ref.read(modalLayerProvider.notifier).hide();
  }

  /// Clear error state
  ///
  /// This clears the error message but does not change display state.
  /// Controller should call setState() to transition to a new state.
  void clearError() {
    state = state.copyWith(errorMessage: null);
  }

  /// Toggle auto-reconnect setting and persist to preferences
  Future<void> toggleAutoReconnect() async {
    final newValue = !state.autoReconnectEnabled;

    // Save to UserPrefs
    final userPrefs = UserPrefs();
    await userPrefs.setGlobalAutoReconnectEnabled(newValue);

    // Update state
    state = state.copyWith(autoReconnectEnabled: newValue);
  }
}
