import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

const _shutdownTimeout = Duration(seconds: 8);

/// Gracefully stops LiveKit / display before Bluetooth reset or device removal.
///
/// Never block logout on this — [AppStateManager.logout] tears down in the
/// background after auth is cleared.
Future<void> gracefulLivekitShutdownForSettings(WidgetRef ref) async {
  try {
    await _gracefulLivekitShutdownImpl(ref).timeout(
      _shutdownTimeout,
      onTimeout: () {
        unawaited(ref.read(liveKitControllerProvider.notifier).reset());
      },
    );
  } catch (_) {}
}

Future<void> _gracefulLivekitShutdownImpl(WidgetRef ref) async {
  final lkState = ref.read(liveKitControllerProvider);
  final lkController = ref.read(liveKitControllerProvider.notifier);
  final btState = ref.read(bluetoothControllerProvider);
  final device = lkState.device ?? btState.connectedDevice;

  if (device != null) {
    if (lkState.isCaptureSessionActive) {
      await lkController.leaveVoiceSession(device, isManual: true);
    } else {
      try {
        final disp = ref.read(displayControllerProvider.notifier);
        await disp.sendRasterizedText('leaving...');
        await Future.delayed(const Duration(milliseconds: 200));
        await disp.sendRasterizedText('idle...');
      } catch (_) {}

      if (lkState.roomStatus != RoomConnectionStatus.disconnected ||
          lkState.agent != null) {
        await lkController.reset();
      }
    }
  } else if (lkState.roomStatus != RoomConnectionStatus.disconnected ||
      lkState.agent != null) {
    await lkController.cleanup();
  }
}
