import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_ui.dart';
import 'package:noa/services/device_mode_switch_state.dart';

final _versionCheckLog = Logger('VersionCheckContent');

/// Reactive version-check UI — mirrors [DeviceController.performPostConnectionSetup].
class VersionCheckContent extends ConsumerStatefulWidget {
  final BluetoothControllerState bluetoothState;
  final Function({bool needsFirmware, bool needsScripts})
  onVersionCheckComplete;

  const VersionCheckContent({
    super.key,
    required this.bluetoothState,
    required this.onVersionCheckComplete,
  });

  @override
  ConsumerState<VersionCheckContent> createState() =>
      _VersionCheckContentState();
}

class _VersionCheckContentState extends ConsumerState<VersionCheckContent> {
  static const Duration _setupTimeout = Duration(seconds: 45);

  Timer? _timeoutTimer;
  bool _completed = false;
  bool _timedOut = false;

  /// One silent reconnect before the error: a link whose setup never started
  /// (seen mid model compile) was torn down and left down until a manual tap.
  bool _autoRetried = false;
  bool _isChecking = true;
  bool _needsFirmwareUpdate = false;
  bool _needsScriptsUpdate = false;

  @override
  void initState() {
    super.initState();
    _startReactiveVersionCheck();
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  void _startReactiveVersionCheck() {
    final appState = ref.read(appStateManagerProvider);
    if (!appState.isLoggedIn) {
      _finishCheck(needsFirmware: false, needsScripts: false);
      return;
    }

    final deviceState = ref.read(deviceControllerProvider);
    if (_isDeviceAlreadyUpToDate(deviceState)) {
      _applyDeviceState(deviceState, complete: true);
      return;
    }

    _timeoutTimer = Timer(_setupTimeout, _onSetupTimeout);

    ref.listenManual(deviceControllerProvider, (previous, next) {
      if (!mounted || _completed) {
        return;
      }
      _applyDeviceState(next);
    });

    ref.listenManual(glasslessModeNotifierProvider, (previous, next) {
      if (!mounted || _completed || next != true) {
        return;
      }
      _versionCheckLog.info('Phone mode active — ending version check');
      _finishCheck(needsFirmware: false, needsScripts: false);
    });

    ref.listenManual(deviceModeSwitchInProgressProvider, (previous, next) {
      if (!mounted || _completed || !next) {
        return;
      }
      _versionCheckLog.fine('Mode switch in progress — ending version check');
      _finishCheck(needsFirmware: false, needsScripts: false);
    });

    _applyDeviceState(ref.read(deviceControllerProvider));
  }

  void _onSetupTimeout() {
    if (!mounted || _completed) {
      return;
    }

    if (!_autoRetried) {
      _autoRetried = true;
      _versionCheckLog.warning(
        'Version check timed out after $_setupTimeout — reconnecting once',
      );
      // cancelConnection resets a stuck post-connection setup; the reconnect
      // must not depend on this widget surviving the teardown.
      final bluetooth = ref.read(bluetoothControllerProvider.notifier);
      unawaited(() async {
        await bluetooth.cancelConnection();
        await bluetooth.reconnectImmediately();
      }());
      _timeoutTimer = Timer(_setupTimeout, _onSetupTimeout);
      return;
    }

    _versionCheckLog.warning('Version check timed out after $_setupTimeout');
    setState(() {
      _timedOut = true;
      _isChecking = false;
    });

    ref
        .read(bluetoothStatusProvider.notifier)
        .setError('Connection setup timed out. Please try again.');

    // Tear down the live BLE session — error UI alone left Halo half-connected.
    unawaited(
      ref.read(bluetoothControllerProvider.notifier).cancelConnection(),
    );

    _finishCheck(needsFirmware: false, needsScripts: false);
  }

  bool _isDeviceAlreadyUpToDate(DeviceState deviceState) {
    if (!deviceState.isLuaRunning) {
      return false;
    }
    if (deviceState.scriptStatus == ScriptUploadStatus.uploading ||
        deviceState.scriptStatus == ScriptUploadStatus.checking) {
      return false;
    }
    return deviceState.firmwareStatus == DeviceUpdateStatus.upToDate ||
        deviceState.scriptStatus == ScriptUploadStatus.completed;
  }

  void _applyDeviceState(DeviceState deviceState, {bool complete = false}) {
    final firmwareDone =
        deviceState.firmwareStatus != DeviceUpdateStatus.checking &&
        deviceState.firmwareStatus != DeviceUpdateStatus.unknown;
    final needsFirmware =
        deviceState.firmwareStatus == DeviceUpdateStatus.updateAvailable;
    final needsScripts = deviceState.scriptStatus == ScriptUploadStatus.error;

    final setupComplete =
        complete ||
        (deviceState.isLuaRunning &&
            firmwareDone &&
            (deviceState.scriptStatus == ScriptUploadStatus.completed ||
                deviceState.scriptStatus == ScriptUploadStatus.uploading));

    final setupFailed =
        deviceState.firmwareStatus == DeviceUpdateStatus.error ||
        deviceState.scriptStatus == ScriptUploadStatus.error;

    if (mounted) {
      setState(() {
        _needsFirmwareUpdate = needsFirmware;
        _needsScriptsUpdate = needsScripts;
        if (setupComplete || setupFailed) {
          _isChecking = false;
        }
      });
    }

    if ((setupComplete || setupFailed) && !_completed) {
      _finishCheck(needsFirmware: needsFirmware, needsScripts: needsScripts);
    }
  }

  void _finishCheck({required bool needsFirmware, required bool needsScripts}) {
    if (_completed) {
      return;
    }
    _completed = true;
    _timeoutTimer?.cancel();

    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) {
        widget.onVersionCheckComplete(
          needsFirmware: needsFirmware,
          needsScripts: needsScripts,
        );
      }
    });
  }

  void _handleRetry() {
    _timeoutTimer?.cancel();
    _completed = false;
    _timedOut = false;

    setState(() {
      _isChecking = true;
    });

    ref.read(bluetoothStatusProvider.notifier).clearError();
    ref.read(bluetoothControllerProvider.notifier).reconnectImmediately();

    _timeoutTimer = Timer(_setupTimeout, _onSetupTimeout);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(
      deviceControllerProvider.select(
        (s) => (
          s.firmwareStatus,
          s.scriptStatus,
          s.lastError,
          s.isLuaRunning,
          s.device,
          s.currentFirmwareVersion,
          s.scriptProgress,
          s.currentUploadingScript,
        ),
      ),
    );
    final deviceState = ref.read(deviceControllerProvider);
    final uploadProgress = widget.bluetoothState.uploadProgress;

    Widget? footer;
    if (_timedOut) {
      footer = SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _handleRetry,
          child: const Text('Retry'),
        ),
      );
    } else if (!_isChecking) {
      footer = _buildResultBanner(context);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      child: HaloSetupProgressPanel(
        title: HaloSetupUi.setupTitle,
        subtitle: HaloSetupUi.subtitleFor(deviceState, timedOut: _timedOut),
        steps: HaloSetupUi.stepsFor(deviceState),
        progress: HaloSetupUi.overallProgress(
          deviceState,
          uploadProgress: uploadProgress,
        ),
        progressLabel: HaloSetupUi.progressLabelFor(deviceState),
        footer: footer,
        showActivity:
            _isChecking && !_timedOut && HaloSetupUi.isSetupBusy(deviceState),
        activityStyle: deviceState.scriptStatus == ScriptUploadStatus.uploading
            ? HaloSetupActivityStyle.upload
            : HaloSetupActivityStyle.working,
        reserveFooterSlot: true,
      ),
    );
  }

  Widget _buildResultBanner(BuildContext context) {
    final needsUpdate = _needsFirmwareUpdate || _needsScriptsUpdate;

    if (!needsUpdate) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your Halo is ready to use.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Colors.green.shade700),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: Colors.orange, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Updates will continue automatically.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Colors.orange.shade700),
            ),
          ),
        ],
      ),
    );
  }
}
