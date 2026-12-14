import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:mcumgr_flutter/mcumgr_flutter.dart' as mcumgr;
import 'package:mcumgr_flutter/models/firmware_upgrade_mode.dart';
import 'package:noa/core/constants/firmware_versions.dart';
import 'package:noa/services/dfu_service.dart';

/// Service for performing Halo firmware updates using MCU Manager (mcumgr).
///
/// Halo devices use the SMP protocol for firmware updates. This service handles:
/// - Loading firmware from bundled assets (.bin files)
/// - Driving mcumgr update and reporting progress to DfuService
/// - Automatic retry on iOS "handle is invalid" errors (up to 2 retries)
class HaloFirmwareUpdater {
  HaloFirmwareUpdater(this._factory);

  final Logger _log = Logger('HaloFirmwareUpdater');
  final mcumgr.FirmwareUpdateManagerFactory _factory;

  /// Maximum number of retry attempts
  static const int _maxRetries = 2;

  /// Current retry count (reset on each updateHaloFirmware call)
  int _retryCount = 0;

  // Store firmware data so we don't reload on retries
  Uint8List? _cachedFirmwareData;
  String? _cachedDeviceId;

  static const String _uploadingPhase = 'Uploading firmware…';

  /// Performs a firmware update on a Halo device using mcumgr.
  ///
  /// [dfuDeviceId] is the device's remote ID (MAC on Android, UUID on iOS).
  /// Progress and phase updates are reported via [DfuService].
  Future<void> updateHaloFirmware({required String dfuDeviceId}) async {
    // Reset retry count on fresh call
    if (_cachedDeviceId != dfuDeviceId) {
      _retryCount = 0;
      _cachedFirmwareData = null;
      _cachedDeviceId = dfuDeviceId;
    }

    _log.info(
      'Starting Halo firmware update for device: $dfuDeviceId (attempt ${_retryCount + 1}/${_maxRetries + 1})',
    );

    StreamSubscription? stateSubscription;
    StreamSubscription? progressSubscription;
    Completer<void>? completer;
    mcumgr.FirmwareUpdateManager? updateManager;

    try {
      // Load firmware data (cache for retries)
      if (_cachedFirmwareData == null) {
        DfuService.updateFirmwareProgress(0.0, phase: _uploadingPhase);
        _cachedFirmwareData = await _loadFirmwareData();
        if (_cachedFirmwareData == null) {
          throw Exception('Failed to load Halo firmware from assets');
        }
        _log.info('Loaded firmware data: ${_cachedFirmwareData!.length} bytes');
      }

      // Build images
      DfuService.updateFirmwareProgress(0.05, phase: _uploadingPhase);
      final images = [mcumgr.Image(image: 0, data: _cachedFirmwareData!)];
      _log.info('Built ${images.length} firmware image(s)');

      // Get update manager for the device
      DfuService.updateFirmwareProgress(0.1, phase: _uploadingPhase);
      updateManager = await _factory.getUpdateManager(dfuDeviceId);
      final updateStream = updateManager.setup();

      // Create completer for this attempt
      completer = Completer<void>();

      // Subscribe to update state changes
      stateSubscription = updateStream.listen(
        (state) {
          _log.info('mcumgr state: $state');

          final currentProgress =
              DfuService.currentState.firmwareUpdateProgress;
          DfuService.updateFirmwareProgress(
            currentProgress,
            phase: state == mcumgr.FirmwareUpgradeState.success
                ? 'Firmware update complete!'
                : _uploadingPhase,
          );

          // Complete when we reach success state
          if (state == mcumgr.FirmwareUpgradeState.success) {
            _log.info('mcumgr reports SUCCESS state');
            if (!completer!.isCompleted) {
              completer.complete();
            }
          }
        },
        onError: (error) {
          _log.severe('mcumgr state stream error: $error');
          if (!completer!.isCompleted) {
            completer.completeError(error);
          }
        },
        onDone: () {
          _log.info('mcumgr state stream closed');
          if (!completer!.isCompleted) {
            completer.completeError(
              Exception('Update stream closed without success'),
            );
          }
        },
      );

      // Subscribe to progress updates
      progressSubscription = updateManager.progressStream.listen((progress) {
        final percent = progress.imageSize > 0
            ? progress.bytesSent / progress.imageSize
            : 0.0;

        // Scale progress: 10% for setup, 85% for transfer, 5% for finalization
        final scaledProgress = 0.1 + (percent * 0.85);
        final pctInt = (percent * 100).toInt();

        DfuService.updateFirmwareProgress(
          scaledProgress,
          phase: _uploadingPhase,
        );

        _log.fine(
          'Progress: ${progress.bytesSent}/${progress.imageSize} bytes '
          '($pctInt% raw, ${(scaledProgress * 100).toInt()}% scaled)',
        );
      });

      // MCUboot test mode: upload → test → reset. The firmware self-confirms via
      // boot_write_img_confirmed() after a successful full boot.
      // Do not use confirmOnly — that bypasses the anti-brick revert path.
      const configuration = mcumgr.FirmwareUpgradeConfiguration(
        estimatedSwapTime: Duration(seconds: 5),
        eraseAppSettings: true,
        firmwareUpgradeMode: FirmwareUpgradeMode.testOnly,
      );

      _log.info(
        'Starting mcumgr firmware update with ${images.length} image(s)',
      );

      // Must await — otherwise PlatformException escapes try/catch as a zone
      // error (Crashlytics fatal), e.g. UpdateManagerDoesNotExist.
      await updateManager.update(images, configuration: configuration);

      // Wait for completion
      await completer.future;

      // Update complete - clear cached data
      _cachedFirmwareData = null;
      _cachedDeviceId = null;
      _retryCount = 0;

      DfuService.updateFirmwareProgress(
        1.0,
        phase: 'Firmware update complete!',
      );
      _log.info('Halo firmware update completed successfully');
    } catch (e) {
      // Clean up subscriptions first
      await stateSubscription?.cancel();
      await progressSubscription?.cancel();

      _log.severe('Halo firmware update error: $e');

      final isDoesNotExist =
          e is PlatformException && e.code == 'UpdateManagerDoesNotExist';

      if (isDoesNotExist) {
        // Manager already gone — fail DFU UI without Crashlytics-style fatal.
        _log.warning(
          'UpdateManagerDoesNotExist — treating as non-fatal OTA failure',
        );
        DfuService.updateFirmwareProgress(0.0, phase: 'Firmware update failed');
        _cachedFirmwareData = null;
        _cachedDeviceId = null;
        _retryCount = 0;
        return;
      }

      // Check if we should retry (iOS handle error)
      final errorString = e.toString().toLowerCase();
      final isHandleError = errorString.contains('handle');
      final isIOS = Platform.isIOS;
      final shouldRetry = _retryCount < _maxRetries && (isHandleError || isIOS);

      _log.info(
        'isHandleError=$isHandleError, isIOS=$isIOS, shouldRetry=$shouldRetry',
      );

      if (shouldRetry) {
        _retryCount++;
        _log.warning('RETRYING firmware update ($_retryCount/$_maxRetries)...');

        DfuService.updateFirmwareProgress(
          0.05,
          phase: 'Retrying ($_retryCount/$_maxRetries)...',
        );

        // Kill once here; clear so finally does not kill again (race on retry).
        try {
          await updateManager?.kill();
          _log.info('Disposed failed update manager before retry');
        } catch (killError) {
          _log.warning('Error disposing update manager: $killError');
        }
        updateManager = null;

        await Future.delayed(const Duration(seconds: 3));

        // Retry by calling ourselves again - DO NOT RETHROW
        return updateHaloFirmware(dfuDeviceId: dfuDeviceId);
      }

      // Max retries reached or non-retryable error - NOW update to failed
      _log.severe('Max retries reached or non-retryable error');
      DfuService.updateFirmwareProgress(0.0, phase: 'Firmware update failed');
      _cachedFirmwareData = null;
      _cachedDeviceId = null;
      _retryCount = 0;
      rethrow;
    } finally {
      // Ensure subscriptions are cleaned up
      await stateSubscription?.cancel();
      await progressSubscription?.cancel();

      // Dispose once (skipped when catch already killed before retry)
      if (updateManager != null) {
        try {
          await updateManager.kill();
          _log.info('Disposed update manager');
        } catch (e) {
          _log.warning('Error disposing update manager: $e');
        }
      }
    }
  }

  /// Load firmware data from bundled assets.
  Future<Uint8List?> _loadFirmwareData() async {
    try {
      return await DeviceFirmwareVersions.getFirmwareData(
        BrilliantDeviceType.halo,
      );
    } catch (e) {
      _log.warning('Failed to load Halo firmware data: $e');
      return null;
    }
  }
}
