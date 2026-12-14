import 'dart:async';

import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/utils/connect_modal_display_policy.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/bluetooth/theme/bluetooth_theme.dart';
import 'package:noa/features/bluetooth/widgets/ai_model_loading_content.dart';
import 'package:noa/features/bluetooth/widgets/connection_complete_content.dart';
import 'package:noa/features/bluetooth/widgets/device_selection_content.dart';
import 'package:noa/features/bluetooth/widgets/firmware_update_content.dart';
import 'package:noa/features/bluetooth/widgets/pairing_content.dart';
import 'package:noa/features/bluetooth/widgets/scanning_content.dart';
import 'package:noa/features/bluetooth/widgets/speaker_enrollment_content.dart';
import 'package:noa/features/bluetooth/widgets/upload_progress_content.dart';
import 'package:noa/features/bluetooth/widgets/version_check_content.dart';
import 'package:noa/features/bluetooth/widgets/connection_status_row.dart';
import 'package:noa/features/profile/widgets/settings_connect_model_download_section.dart';
import 'package:noa/features/profile/widgets/settings_connect_model_load_section.dart';
import 'package:noa/features/profile/widgets/settings_glassless_connection_panel.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/overlay/providers/modal_layer_provider.dart';
import 'package:noa/services/bluetooth_forget_device.dart';
import 'package:noa/features/bluetooth/widgets/device_mode_segmented_control.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger("BluetoothStatusModal");

/// Bluetooth status modal as widget for OverlayPortal rendering
class BluetoothStatusModal extends ConsumerStatefulWidget {
  const BluetoothStatusModal({super.key});

  @override
  ConsumerState<BluetoothStatusModal> createState() =>
      _BluetoothStatusModalState();
}

class _BluetoothStatusModalState extends ConsumerState<BluetoothStatusModal>
    with TickerProviderStateMixin {
  ModalDisplayState? _lastSeenState;
  Timer? _autoDismissTimer;

  // DraggableScrollableController for entrance animation
  late DraggableScrollableController _sheetController;

  // Track if we've already animated the entrance
  bool _hasAnimatedEntrance = false;
  bool _pairNoticeShownConnecting = false;

  /// Handle modal state transitions and manage timers
  void _handleModalStateTransition(
    ModalDisplayState? previousState,
    ModalDisplayState newState,
  ) {
    _log.info(
      "Modal state transition: ${previousState?.name} -> ${newState.name}",
    );

    // ALWAYS cancel auto-dismiss timer on ANY state change
    _autoDismissTimer?.cancel();

    switch (newState) {
      case ModalDisplayState.connecting:
        final btState = ref.read(bluetoothControllerProvider);
        final selectedId = btState.selectedDevice?.device.remoteId.toString();
        final newDevice =
            selectedId != null && selectedId != btState.pairedDeviceId;
        final isFirstSession =
            btState.lastConnectionTime == null ||
            btState.pairedDeviceId.isEmpty;
        if (!_pairNoticeShownConnecting && (isFirstSession || newDevice)) {
          _pairNoticeShownConnecting = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            LocalNotification.showInfo(
              'Confirm the Bluetooth pairing prompt',
              duration: const Duration(seconds: 5),
            );
          });
        }
        // Expand modal to help users notice system pairing prompt
        if (_sheetController.isAttached) {
          _sheetController.animateTo(
            0.9,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
          );
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _sheetController.isAttached) {
              _sheetController.animateTo(
                0.9,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
              );
            }
          });
        }
        // Controller handles timeout; we just display it
        break;

      case ModalDisplayState.scanning:
        if (_sheetController.isAttached) {
          _sheetController.animateTo(
            0.6,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          );
        }
        break;

      case ModalDisplayState.connected:
        // Reset pairing notices for next sessions
        _pairNoticeShownConnecting = false;
        // Only auto-dismiss if we actually transitioned from a non-connected state.
        if (previousState != null &&
            previousState != ModalDisplayState.connected) {
          _autoDismissTimer = Timer(const Duration(seconds: 2), () {
            if (mounted) {
              _handleSuccess();
            }
          });
        }
        break;

      case ModalDisplayState.checking:
      case ModalDisplayState.scriptUploading:
      case ModalDisplayState.updating:
      case ModalDisplayState.aiModelLoading:
      case ModalDisplayState.speakerEnrollment:
        _pairNoticeShownConnecting = false;
        _animateSheetToFixedSetupHeight();
        break;

      case ModalDisplayState.error:
        _pairNoticeShownConnecting = false;
      case ModalDisplayState.disconnected:
        _pairNoticeShownConnecting = false;
      case ModalDisplayState.offline:
      case ModalDisplayState.idle:
        // Clear any timers for these states
        _autoDismissTimer?.cancel();
        break;
    }
  }

  @override
  void initState() {
    super.initState();

    // Initialize DraggableScrollableController
    _sheetController = DraggableScrollableController();

    // Listen to sheet size changes and auto-dismiss when very small
    _sheetController.addListener(_onSheetSizeChanged);
  }

  @override
  void dispose() {
    _sheetController.removeListener(_onSheetSizeChanged);
    _autoDismissTimer?.cancel();
    _sheetController.dispose();
    super.dispose();
  }

  void _onSheetSizeChanged() {
    if (_sheetController.isAttached && _sheetController.size < 0.02) {
      // Sheet is below 2%, dismiss the modal and overlay
      if (mounted) {
        final modalLayerState = ref.read(modalLayerProvider);
        if (modalLayerState.hasActiveModal) {
          ref.read(modalLayerProvider.notifier).hide();
        }
      }
    }
  }

  /// Locks sheet height during setup/upload so content text changes do not resize it.
  void _animateSheetToFixedSetupHeight() {
    const target = 0.72;
    if (_sheetController.isAttached) {
      _sheetController.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sheetController.isAttached) {
          _sheetController.animateTo(
            target,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusState = ref.watch(bluetoothStatusProvider);
    final modalLayerState = ref.watch(modalLayerProvider);

    // Handle entrance animation on first build if modal is already active
    if (modalLayerState.hasActiveModal && !_hasAnimatedEntrance) {
      _hasAnimatedEntrance = true;

      // Animate sheet entrance after the frame is built
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sheetController.isAttached) {
          _sheetController.animateTo(
            0.7,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }

    // Listen to modal layer state changes for future show/hide cycles
    ref.listen<ModalLayerState>(modalLayerProvider, (previous, next) {
      final wasVisible = previous?.hasActiveModal ?? false;
      final isVisible = next.hasActiveModal;

      if (!wasVisible && isVisible && !_hasAnimatedEntrance) {
        // Modal is being shown - animate sheet from 0 to 0.7
        _hasAnimatedEntrance = true;

        // Use post-frame callback to ensure sheet is built before animating
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _sheetController.isAttached) {
            _sheetController.animateTo(
              0.7,
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
            );
          }
        });
      } else if (wasVisible && !isVisible) {
        // Modal is being hidden - reset entrance flag for next show
        _hasAnimatedEntrance = false;
      }
    });

    // Handle state transitions based on modal state machine
    if (_lastSeenState != statusState.displayState) {
      _handleModalStateTransition(_lastSeenState, statusState.displayState);
      _lastSeenState = statusState.displayState;
    }

    // Note: Do not auto-dismiss on connected merely because the modal is open.
    // Auto-dismiss only when a real transition to connected happens, handled
    // in _handleModalStateTransition.

    // DraggableScrollableSheet with controller for animated entrance
    return Align(
      alignment: Alignment.bottomCenter,
      child: DraggableScrollableSheet(
        controller: _sheetController,
        initialChildSize:
            0.1, // Start minimal (just handle), fade content as sheet grows
        minChildSize: 0.0, // Allow fully hidden for animation
        maxChildSize: 0.9,
        snap: true,
        snapSizes: const [0.7, 0.9],
        expand: false,
        builder: (context, scrollController) {
          return Container(
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: CustomScrollView(
              controller: scrollController, // Entire sheet is now draggable
              slivers: [
                // Drag handle - now draggable
                const SliverToBoxAdapter(child: _DragHandle()),

                // Header with simplified status - now draggable
                const SliverToBoxAdapter(child: _BluetoothModalHeader()),

                // Content - selective rebuilding, fills remaining space
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _BluetoothModalContent(
                        onStartScanning: _startScanning,
                        onReconnectDevice: _reconnectDevice,
                        onForgetDevice: _forgetDevice,
                        onStopScanning: _stopScanning,
                        onSelectDevice: _selectDevice,
                        onPairingComplete: _onPairingComplete,
                        onVersionCheckComplete: _onVersionCheckComplete,
                        onFirmwareUpdateComplete: _onFirmwareUpdateComplete,
                        onFirmwareUpdateError: _onFirmwareUpdateError,
                        onHandleSuccess: _handleSuccess,
                      ),
                    ]),
                  ),
                ),

                // Close button - always show (allow cancel/close), now draggable
                SliverToBoxAdapter(
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _handleCancel,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surface,
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface,
                            elevation: 0,
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.outline
                                  .withValues(alpha: 0.5),
                              width: 1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            statusState.displayState ==
                                    ModalDisplayState.connecting
                                ? 'Cancel'
                                : 'Close',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Simplified action handlers
  void _startScanning() {
    ref.read(bluetoothControllerProvider.notifier).startScanning();
  }

  void _reconnectDevice() {
    ref.read(bluetoothControllerProvider.notifier).reconnectImmediately();
  }

  void _forgetDevice() {
    confirmAndForgetPairedDevice(context, ref);
  }

  void _stopScanning() {
    ref.read(bluetoothControllerProvider.notifier).stopScanning();
  }

  void _selectDevice(BrilliantScannedDevice device) {
    ref.read(bluetoothControllerProvider.notifier).connect(device);
  }

  void _onPairingComplete() {
    // Controller handles state transitions automatically
  }

  void _onVersionCheckComplete({
    bool needsFirmware = false,
    bool needsScripts = false,
  }) {
    if (needsFirmware || needsScripts) {
      return;
    }
    final device = ref.read(bluetoothControllerProvider).connectedDevice;
    advanceModalAfterDeviceSetupReady(
      btStatus: ref.read(bluetoothStatusProvider.notifier),
      promoteToFullyConnected: shouldPromoteModalToConnectedAfterDeviceSetup(
        connectedDevice: device,
        manuallyDisconnected: ref
            .read(liveKitControllerProvider)
            .manuallyDisconnected,
        roomStatus: ref.read(liveKitControllerProvider).roomStatus,
        voiceSessionMode: ref.read(liveKitControllerProvider).voiceSessionMode,
        registry: ref.read(modelRegistryProvider),
      ),
      isVasHaloDevice: device != null && VasCapability.isSupported(device),
    );
  }

  void _onFirmwareUpdateComplete() {
    _log.info("Firmware update completed successfully");
    // Controller handles state transitions automatically
  }

  void _onFirmwareUpdateError(String error) {
    _log.warning("Firmware update error: $error");
    // Controller will transition to error state automatically
  }

  void _handleSuccess() {
    if (!mounted) return;

    _log.info("Bluetooth modal completed successfully");
    _autoDismissTimer?.cancel();

    // Animate sheet down FIRST, then hide modal
    if (_sheetController.isAttached) {
      _sheetController
          .animateTo(
            0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInCubic,
          )
          .then((_) {
            // THEN hide modal after animation completes
            if (mounted) {
              ref.read(bluetoothStatusProvider.notifier).hide();
            }
          });
    } else {
      // Fallback if controller not attached
      ref.read(bluetoothStatusProvider.notifier).hide();
    }
  }

  void _handleCancel() {
    if (!mounted) return;

    final statusState = ref.read(bluetoothStatusProvider);

    _log.info(
      "Bluetooth modal cancelled from state: ${statusState.displayState.name}",
    );

    // Clean up timers
    _autoDismissTimer?.cancel();

    // If we're in the middle of connecting, abort the connection
    if (statusState.displayState == ModalDisplayState.connecting) {
      _log.info("Aborting connection attempt");
      final controller = ref.read(bluetoothControllerProvider.notifier);
      controller.cancelConnection();
    }

    // If user pressed Cancel during connecting, do NOT close the modal; leave it visible
    if (statusState.displayState == ModalDisplayState.connecting) {
      return;
    }

    // Otherwise, treat Cancel as Close (animate down and hide)
    if (_sheetController.isAttached) {
      _sheetController
          .animateTo(
            0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInCubic,
          )
          .then((_) {
            if (mounted) {
              ref.read(modalLayerProvider.notifier).hide();
            }
          });
    } else {
      ref.read(modalLayerProvider.notifier).hide();
    }
  }
}

/// Static drag handle widget
class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Header widget that only rebuilds when modal state or device name changes
class _BluetoothModalHeader extends ConsumerWidget {
  const _BluetoothModalHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only watch the fields that affect the header display
    final displayState = ref.watch(
      bluetoothStatusProvider.select((state) => state.displayState),
    );
    final errorMessage = ref.watch(
      bluetoothStatusProvider.select((state) => state.errorMessage),
    );
    final deviceName = ref.watch(
      bluetoothControllerProvider.select((state) => state.deviceName),
    );

    final statusInfo = _getStatusInfo(displayState, deviceName, errorMessage);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          // Small status icon
          Image.asset(
            statusInfo['icon'],
            height: 24,
            cacheHeight: (24 * MediaQuery.devicePixelRatioOf(context)).round(),
            color: statusInfo['color'],
            colorBlendMode: BlendMode.srcIn,
          ),
          const SizedBox(width: 12),

          // Simplified status text with countdown support
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusInfo['title'],
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(
                  height: 18,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: statusInfo['subtitle'] != null
                        ? (displayState == ModalDisplayState.connecting
                              ? _CountdownSubtitle(statusInfo['subtitle'])
                              : Text(
                                  statusInfo['subtitle'],
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.7),
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ))
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Get simplified status information based on modal state
  Map<String, dynamic> _getStatusInfo(
    ModalDisplayState displayState,
    String deviceName,
    String? errorMessage,
  ) {
    switch (displayState) {
      case ModalDisplayState.idle:
      case ModalDisplayState.disconnected:
        return {
          'icon': 'assets/icons/notConnected.png',
          'color': AppColors.primaryColorDark,
          'title': 'Connect Your Device',
          'subtitle': 'Pair your device to get started',
        };

      case ModalDisplayState.offline:
        final deviceDisplayName = deviceName.isNotEmpty ? deviceName : 'Device';
        return {
          'icon': 'assets/icons/notConnected.png',
          'color': Colors.orange,
          'title': '$deviceDisplayName Offline',
          'subtitle': 'Device is out of range',
        };

      case ModalDisplayState.scanning:
        return {
          'icon': 'assets/icons/notConnected.png',
          'color': AppColors.primaryColor,
          'title': 'Scanning',
          'subtitle': 'Looking for nearby devices...',
        };

      case ModalDisplayState.connecting:
        return {
          'icon': 'assets/icons/notConnected.png',
          'color': AppColors.primaryColor,
          'title': 'Connecting',
          'subtitle': 'Establishing connection...',
        };

      case ModalDisplayState.checking:
        return {
          'icon': 'assets/icons/connected.png',
          'color': Colors.orange,
          'title': 'Setting Up',
          'subtitle': 'Preparing your device...',
        };

      case ModalDisplayState.updating:
        return {
          'icon': 'assets/icons/connected.png',
          'color': AppColors.primaryColor,
          'title': 'Updating Firmware',
          'subtitle': null, // Progress will be shown by content widget
        };

      case ModalDisplayState.scriptUploading:
        return {
          'icon': 'assets/icons/connected.png',
          'color': AppColors.primaryColor,
          'title': 'Uploading Scripts',
          'subtitle': null, // Progress will be shown by content widget
        };

      case ModalDisplayState.aiModelLoading:
        return {
          'icon': 'assets/icons/connected.png',
          'color': AppColors.primaryColor,
          'title': 'Loading AI Models',
          'subtitle': null, // Progress will be shown by content widget
        };

      case ModalDisplayState.speakerEnrollment:
        return {
          'icon': 'assets/icons/connected.png',
          'color': AppColors.primaryColor,
          'title': 'Set Up Your Voice',
          'subtitle': null,
        };

      case ModalDisplayState.connected:
        return {
          'icon': 'assets/icons/connected.png',
          'color': AppColors.primaryColorDark,
          'title': 'Connected!',
          'subtitle': 'Your device is ready to use',
        };

      case ModalDisplayState.error:
        return {
          'icon': 'assets/icons/notConnected.png',
          'color': Colors.red,
          'title': 'Connection Error',
          'subtitle': errorMessage ?? 'Something went wrong',
        };
    }
  }
}

/// Countdown subtitle that rebuilds only when countdown changes
class _CountdownSubtitle extends ConsumerStatefulWidget {
  final String baseText;

  const _CountdownSubtitle(this.baseText);

  @override
  ConsumerState<_CountdownSubtitle> createState() => _CountdownSubtitleState();
}

class _CountdownSubtitleState extends ConsumerState<_CountdownSubtitle> {
  Timer? _timer;
  DateTime? _startTime;
  int _timeoutSeconds = 15;
  int _remaining = 0;

  @override
  void initState() {
    super.initState();
    // Initialize once then let a local ticker poll provider state via ref.read
    final bt = ref.read(bluetoothControllerProvider);
    if (bt.connectionState == BluetoothConnectionState.connecting &&
        bt.connectionStartTime != null) {
      _startTime = bt.connectionStartTime;
      _timeoutSeconds = bt.connectionTimeoutSeconds;
    }
    _startTicker();
  }

  void _startTicker() {
    _timer?.cancel();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    final bt = ref.read(bluetoothControllerProvider);
    if (bt.connectionState == BluetoothConnectionState.connecting &&
        bt.connectionStartTime != null) {
      // (Re)sync local baseline if it changed
      if (_startTime != bt.connectionStartTime) {
        _startTime = bt.connectionStartTime;
        _timeoutSeconds = bt.connectionTimeoutSeconds;
      }
      final elapsed = DateTime.now().difference(_startTime!).inSeconds;
      final remain = _timeoutSeconds - elapsed;
      setState(() {
        _remaining = remain > 0 ? remain : 0;
      });
    } else {
      // Not connecting: show base text (no countdown)
      if (_remaining != 0) {
        setState(() {
          _remaining = 0;
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayState = ref.watch(
      bluetoothStatusProvider.select((s) => s.displayState),
    );
    if (displayState != ModalDisplayState.connecting) {
      return Text(
        widget.baseText,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      );
    }
    final text = _remaining > 0
        ? '${widget.baseText} (${_remaining}s)'
        : widget.baseText;
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
      ),
    );
  }
}

/// Content widget that only rebuilds when content-specific data changes
class _BluetoothModalContent extends ConsumerWidget {
  final VoidCallback onStartScanning;
  final VoidCallback onReconnectDevice;
  final VoidCallback onForgetDevice;
  final VoidCallback onStopScanning;
  final Function(BrilliantScannedDevice) onSelectDevice;
  final VoidCallback onPairingComplete;
  final Function({bool needsFirmware, bool needsScripts})
  onVersionCheckComplete;
  final VoidCallback onFirmwareUpdateComplete;
  final Function(String) onFirmwareUpdateError;
  final VoidCallback onHandleSuccess;

  const _BluetoothModalContent({
    required this.onStartScanning,
    required this.onReconnectDevice,
    required this.onForgetDevice,
    required this.onStopScanning,
    required this.onSelectDevice,
    required this.onPairingComplete,
    required this.onVersionCheckComplete,
    required this.onFirmwareUpdateComplete,
    required this.onFirmwareUpdateError,
    required this.onHandleSuccess,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch only the modal state for content switching
    final displayState = ref.watch(
      bluetoothStatusProvider.select((state) => state.displayState),
    );
    ref.watch(
      bluetoothControllerProvider.select(
        (s) => (
          s.connectionState,
          s.pairedDeviceId,
          s.deviceName,
          s.originalDeviceName,
          s.errorMessage,
          s.discoveredDevices,
          s.isScanning,
          s.selectedDevice,
          s.uploadProgress,
          s.connectedDevice,
          s.currentMTU,
          s.lastConnectionTime,
          s.firmwareUpdateProgress,
          s.currentFirmwarePhase,
        ),
      ),
    );
    final bluetoothState = ref.read(bluetoothControllerProvider);
    final statusState = ref.watch(
      bluetoothStatusProvider.select(
        (s) => (displayState: s.displayState, errorMessage: s.errorMessage),
      ),
    );

    // Phone mode: show phone connection UI instead of BLE modal content when
    // LiveKit is connected without a Halo device.
    final glasslessEnabled = ref.watch(glasslessModeNotifierProvider);
    final liveKitRoomStatus = ref.watch(liveKitRoomStatusProvider);
    final liveKitDevice = ref.watch(
      liveKitControllerProvider.select((state) => state.device),
    );
    // liveKitState.device == null guards against the case where the glassless
    // toggle is still persisted as `true` from a previous session while a real
    // Halo/Frame device is now connected. If a real device is present, always
    // show the normal BT UI — never the glassless overlay.
    // Phone + Halo: dedicated download/load panels while models fetch/warm.
    // Glassless "Starting…" panel only after those sections dismiss.
    final showConnectDownload = ref.watch(
      settingsConnectDownloadSectionVisibleProvider,
    );
    final showConnectLoad = ref.watch(
      settingsConnectLoadSectionVisibleProvider,
    );
    // Model detail never lives on NOA/Voice rows.
    // Firmware / Lua / pairing own the sheet — do not replace with model load.
    final showDedicatedModelUi =
        (showConnectDownload || showConnectLoad) &&
        !isModalInDeviceConnectFlow(displayState);
    final isPhoneMode = glasslessEnabled && liveKitDevice == null;

    final isGlasslessConnected =
        isPhoneMode &&
        liveKitRoomStatus == RoomConnectionStatus.connected &&
        !showDedicatedModelUi &&
        displayState != ModalDisplayState.aiModelLoading;

    if (showDedicatedModelUi) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DeviceModeSegmentedControl(compact: true),
            const SizedBox(height: 12),
            ConnectionStatusRow(
              bluetoothState: bluetoothState.connectionState,
              useCompactStatusLabels: true,
              glasslessMode: isPhoneMode,
            ),
            if (showConnectDownload)
              const SettingsConnectModelDownloadSection()
            else
              const SettingsConnectModelLoadSection(),
          ],
        ),
      );
    }

    if (isPhoneMode) {
      // Race: VAS set aiModelLoading before download/load providers flip.
      // Show the same progress chrome as Halo so Phone is not stuck on Starting….
      if (displayState == ModalDisplayState.aiModelLoading) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DeviceModeSegmentedControl(compact: true),
              const SizedBox(height: 12),
              AIModelLoadingContent(
                bluetoothState: bluetoothState,
                onLoadingComplete: onHandleSuccess,
              ),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DeviceModeSegmentedControl(compact: true),
            const SizedBox(height: 12),
            const SettingsGlasslessConnectionPanel(),
            if (isGlasslessConnected) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () => ref.read(modalLayerProvider.notifier).hide(),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(
                    'Done',
                    style: BluetoothTheme.glasslessDoneLabel(context),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final Widget body;
    switch (displayState) {
      case ModalDisplayState.idle:
      case ModalDisplayState.disconnected:
      case ModalDisplayState.offline:
        body = DeviceSelectionContent(
          bluetoothState: bluetoothState,
          onScanPressed: onStartScanning,
          onReconnectPressed: onReconnectDevice,
          onForgetPressed: onForgetDevice,
        );

      case ModalDisplayState.scanning:
        body = ScanningContent(
          bluetoothState: bluetoothState,
          onDeviceSelected: onSelectDevice,
          onStopScanning: onStopScanning,
        );

      case ModalDisplayState.connecting:
        body = PairingContent(
          bluetoothState: bluetoothState,
          onPairingComplete: onPairingComplete,
        );

      case ModalDisplayState.checking:
        body = VersionCheckContent(
          bluetoothState: bluetoothState,
          onVersionCheckComplete: onVersionCheckComplete,
        );

      case ModalDisplayState.updating:
        body = FirmwareUpdateContent(
          bluetoothState: bluetoothState,
          onUpdateComplete: onFirmwareUpdateComplete,
          onUpdateError: onFirmwareUpdateError,
        );

      case ModalDisplayState.scriptUploading:
        body = UploadProgressContent(
          bluetoothState: bluetoothState,
          onUploadComplete: onHandleSuccess,
        );

      case ModalDisplayState.aiModelLoading:
        // Stale aiModelLoading after voice settle (e.g. old vision progress
        // callbacks) must not keep "Getting Voice AI Ready" open.
        if (ref.watch(connectSessionSettledProvider)) {
          body = ConnectionCompleteContent(
            bluetoothState: bluetoothState,
            onDismiss: onHandleSuccess,
            onForgetDevice: () => confirmAndForgetPairedDevice(context, ref),
          );
        } else {
          body = AIModelLoadingContent(
            bluetoothState: bluetoothState,
            onLoadingComplete: onHandleSuccess,
          );
        }

      case ModalDisplayState.speakerEnrollment:
        body = SpeakerEnrollmentContent(
          bluetoothState: bluetoothState,
          onEnrollmentComplete: onHandleSuccess,
        );

      case ModalDisplayState.connected:
        // Note: Disconnect button is intentionally omitted here.
        // Users can disconnect via ConnectionStatusRow instead.
        body = ConnectionCompleteContent(
          bluetoothState: bluetoothState,
          onDismiss: onHandleSuccess,
          onForgetDevice: () => confirmAndForgetPairedDevice(context, ref),
        );

      case ModalDisplayState.error:
        body = _ErrorContent(errorMessage: statusState.errorMessage);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DeviceModeSegmentedControl(compact: true),
          const SizedBox(height: 12),
          body,
        ],
      ),
    );
  }
}

/// Error content widget with const constructor for optimization
class _ErrorContent extends ConsumerWidget {
  final String? errorMessage;

  const _ErrorContent({this.errorMessage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            errorMessage ?? 'An error occurred',
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                // Reset to appropriate state based on paired device
                final controller = ref.read(
                  bluetoothControllerProvider.notifier,
                );
                final currentState = ref.read(bluetoothControllerProvider);

                // Clear the error and let the user retry
                controller.clearError();

                // Determine appropriate next state based on paired device
                final hasStoredDevice = currentState.pairedDeviceId.isNotEmpty;
                if (hasStoredDevice) {
                  // Try to reconnect to stored device
                  controller.reconnectImmediately();
                } else {
                  // Start scanning for new devices
                  controller.startScanning();
                }
              },
              child: const Text('Try Again'),
            ),
          ),
        ],
      ),
    );
  }
}
