import 'package:noa/controllers/device_controller.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';

/// Maps [DeviceState] to stable setup UI copy and checklist rows.
abstract final class HaloSetupUi {
  static const String setupTitle = 'Setting up your Halo';

  /// Reserved heights so the modal / settings card does not jump wildly between phases.
  /// Subtitle/status use min heights (not hard clips) so pixel type is not cut off.
  static const double progressBlockHeight = 120;
  static const double subtitleBlockHeight = 56;
  static const double stepRowHeight = 58;
  static const double footerSlotHeight = 64;
  static const double compactFooterSlotHeight = 36;
  static const double panelMinHeight = 360;

  static String subtitleFor(DeviceState state, {bool timedOut = false}) {
    if (timedOut) {
      return 'Setup timed out — try again';
    }
    if (state.firmwareStatus == DeviceUpdateStatus.error ||
        state.scriptStatus == ScriptUploadStatus.error) {
      return state.lastError ?? 'Something went wrong';
    }
    if (state.scriptStatus == ScriptUploadStatus.uploading) {
      return 'Uploading software to your Halo…';
    }
    if (state.scriptStatus == ScriptUploadStatus.checking) {
      return 'Checking software version…';
    }
    if (state.firmwareStatus == DeviceUpdateStatus.checking) {
      return 'Checking firmware…';
    }
    if (state.firmwareStatus == DeviceUpdateStatus.updating) {
      return 'Updating firmware…';
    }
    if (state.isLuaRunning) {
      return 'Finishing setup…';
    }
    if (state.scriptStatus == ScriptUploadStatus.completed) {
      return 'Starting Halo software…';
    }
    return 'Connecting to your Halo…';
  }

  static String? progressLabelFor(DeviceState state) {
    if (state.scriptStatus == ScriptUploadStatus.uploading) {
      return 'Software upload';
    }
    if (state.firmwareStatus == DeviceUpdateStatus.updating) {
      return 'Firmware update';
    }
    return null;
  }

  /// Determinate bar only while upload is in progress and below 100%.
  static double? overallProgress(DeviceState state, {double? uploadProgress}) {
    if (state.scriptStatus != ScriptUploadStatus.uploading) {
      return null;
    }

    final script = state.scriptProgress;
    final raw = script > 0 ? script : (uploadProgress ?? 0);
    if (raw <= 0 || raw >= 1.0) {
      return null;
    }
    return raw.clamp(0.0, 1.0);
  }

  static bool isSetupBusy(DeviceState state) {
    if (activeStepIndex(state) != null) {
      return true;
    }
    // Lua is running but LiveKit / display may still be catching up.
    if (state.isLuaRunning &&
        state.scriptStatus == ScriptUploadStatus.completed) {
      return true;
    }
    return false;
  }

  /// Index of the single in-progress step, or null when setup is done / idle.
  static int? activeStepIndex(DeviceState state) {
    if (state.device == null) {
      return 0;
    }

    if (state.firmwareStatus == DeviceUpdateStatus.checking ||
        state.firmwareStatus == DeviceUpdateStatus.unknown ||
        state.firmwareStatus == DeviceUpdateStatus.updating) {
      return 1;
    }

    if (state.scriptStatus == ScriptUploadStatus.checking ||
        state.scriptStatus == ScriptUploadStatus.uploading) {
      return 2;
    }

    if (state.scriptStatus == ScriptUploadStatus.completed &&
        !state.isLuaRunning) {
      return 3;
    }

    return null;
  }

  static List<HaloSetupStepItem> stepsFor(DeviceState state) {
    final active = activeStepIndex(state);

    return [
      HaloSetupStepItem(
        label: 'Connect to Halo',
        status: _statusForStep(0, active, state),
        detail: _connectDetail(state, active),
      ),
      HaloSetupStepItem(
        label: 'Check firmware',
        status: _statusForStep(1, active, state),
        detail: _firmwareDetail(state, active),
      ),
      HaloSetupStepItem(
        label: 'Upload software',
        status: _statusForStep(2, active, state),
        detail: _scriptsDetail(state, active),
      ),
      HaloSetupStepItem(
        label: 'Start Halo',
        status: _statusForStep(3, active, state),
        detail: _startDetail(state, active),
      ),
    ];
  }

  static HaloSetupStepStatus _statusForStep(
    int index,
    int? activeIndex,
    DeviceState state,
  ) {
    if (_stepHasError(index, state)) {
      return HaloSetupStepStatus.error;
    }
    if (activeIndex == null) {
      return HaloSetupStepStatus.complete;
    }
    if (index < activeIndex) {
      return HaloSetupStepStatus.complete;
    }
    if (index == activeIndex) {
      return HaloSetupStepStatus.active;
    }
    return HaloSetupStepStatus.pending;
  }

  static bool _stepHasError(int index, DeviceState state) {
    switch (index) {
      case 1:
        return state.firmwareStatus == DeviceUpdateStatus.error;
      case 2:
        return state.scriptStatus == ScriptUploadStatus.error;
      default:
        return false;
    }
  }

  static String _connectDetail(DeviceState state, int? active) {
    if (state.device == null) {
      return active == 0 ? 'Connecting…' : 'Waiting';
    }
    final name = state.device!.device.advName.trim();
    if (active == 0) {
      return name.isNotEmpty ? name : 'Connecting…';
    }
    return name.isNotEmpty ? name : 'Connected';
  }

  static String _firmwareDetail(DeviceState state, int? active) {
    if (state.firmwareStatus == DeviceUpdateStatus.checking) {
      return 'Checking…';
    }
    if (state.firmwareStatus == DeviceUpdateStatus.error) {
      return 'Failed';
    }
    if (state.currentFirmwareVersion.isNotEmpty) {
      return state.currentFirmwareVersion;
    }
    if (active != null && active > 1) {
      return 'Up to date';
    }
    return 'Waiting';
  }

  static String _scriptsDetail(DeviceState state, int? active) {
    if (state.scriptStatus == ScriptUploadStatus.checking) {
      return 'Checking…';
    }
    if (state.scriptStatus == ScriptUploadStatus.error) {
      return 'Failed';
    }
    if (state.scriptStatus == ScriptUploadStatus.uploading) {
      if (state.currentUploadingScript != null &&
          state.currentUploadingScript!.isNotEmpty) {
        return state.currentUploadingScript!;
      }
      return 'Uploading…';
    }
    if (state.scriptStatus == ScriptUploadStatus.completed) {
      return 'Up to date';
    }
    if (active != null && active > 2) {
      return 'Up to date';
    }
    return 'Waiting';
  }

  static String _startDetail(DeviceState state, int? active) {
    if (state.isLuaRunning) {
      return 'Ready';
    }
    if (active == 3) {
      return 'Launching…';
    }
    return 'Waiting';
  }
}
