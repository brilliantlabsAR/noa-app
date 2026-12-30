import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice_activity_service.dart';

class _Device extends DeviceController {
  int speakerStopped = 0;

  @override
  DeviceState build() => const DeviceState();

  @override
  void markHaloSpeakerStoppedExternally() {
    speakerStopped++;
  }
}

class _Overlay extends ChatOverlayNotifier {
  @override
  ChatOverlayData build() => const ChatOverlayData();
}

class _Voice extends VoiceActivityService {
  @override
  VoiceActivityState build() => const VoiceActivityState();

  @override
  void discardStandbyPendingAudio() {}

  @override
  void markDeviceStandbyConfirmed() {}

  @override
  Future<void> pauseForDeviceStandby() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Halo entering standby marks its speaker as stopped', () async {
    final container = ProviderContainer(
      overrides: [
        chatOverlayNotifierProvider.overrideWith(_Overlay.new),
        deviceControllerProvider.overrideWith(_Device.new),
        voiceActivityServiceProvider.overrideWith(_Voice.new),
      ],
    );
    addTearDown(container.dispose);
    final device = container.read(deviceControllerProvider.notifier) as _Device;

    await container
        .read(standbyCoordinatorProvider.notifier)
        .onDeviceEnteredStandby();

    expect(device.speakerStopped, 1);
  });
}
