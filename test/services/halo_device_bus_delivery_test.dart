import 'dart:typed_data';

import 'package:brilliant_ble/brilliant_connection_state.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/halo_text_hold.dart';

/// Records every `sendMessage`; throws Android GATT busy for the first
/// [busyFailures] writes of [busyFlag].
class _FakeDevice extends BrilliantDevice {
  _FakeDevice({this.busyFlag, this.busyFailures = 0})
    : super(
        state: BrilliantConnectionState.connected,
        device: BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF'),
        maxDataLength: 20,
      );

  final int? busyFlag;
  int busyFailures;
  final List<(int, List<int>)> writes = [];

  @override
  Future<void> sendMessage(
    int msgCode,
    Uint8List payload, {
    bool awaitBtResponse = true,
  }) async {
    writes.add((msgCode, List<int>.of(payload)));
    if (msgCode == busyFlag && busyFailures > 0) {
      busyFailures--;
      throw Exception('ERROR_GATT_WRITE_REQUEST_BUSY (returned 201)');
    }
  }
}

void main() {
  late ProviderContainer container;
  late HaloDeviceBus bus;

  setUp(() {
    container = ProviderContainer();
    bus = container.read(haloDeviceBusProvider.notifier);
  });

  tearDown(() {
    HaloAudioTxBridge.endTtsPlaybackHold();
    container.dispose();
  });

  final big = Uint8List(64); // > maxDataLength - 3 → several chunks
  final small = Uint8List.fromList([1, 2, 3]);

  test(
    'reports delivery: true when written, false when skipped for TTS',
    () async {
      final device = _FakeDevice();
      expect(
        await bus.send(device, DeviceProtocolFlags.imageSpriteFlag, small),
        isTrue,
      );

      HaloAudioTxBridge.beginTtsPlaybackHold();
      expect(
        await bus.send(device, DeviceProtocolFlags.imageSpriteFlag, small),
        isFalse,
      );
      expect(device.writes, hasLength(1));
      expect(await bus.send(null, 0x71, small), isFalse);
    },
  );

  test('a live text step holds screen writes but keeps its own', () async {
    final device = _FakeDevice();
    container.read(haloTextHoldProvider.notifier).setActive(true);

    // Drawn over the step: dropped, reported as shown.
    expect(
      await bus.send(device, DeviceProtocolFlags.setLayoutFlag, small),
      isTrue,
    );
    expect(
      await bus.send(device, DeviceProtocolFlags.speechWaveFlag, small),
      isTrue,
    );
    expect(
      await bus.send(device, DeviceProtocolFlags.xpBurstFlag, small),
      isTrue,
    );
    // The step's own screen and non-display traffic still go out.
    await bus.send(device, DeviceProtocolFlags.teleprompterScriptFlag, small);
    await bus.send(device, DeviceProtocolFlags.captionsScreenFlag, small);
    await bus.send(device, DeviceProtocolFlags.startListeningFlag, small);
    expect(device.writes.map((w) => w.$1), [
      DeviceProtocolFlags.teleprompterScriptFlag,
      DeviceProtocolFlags.captionsScreenFlag,
      DeviceProtocolFlags.startListeningFlag,
    ]);

    container.read(haloTextHoldProvider.notifier).setActive(false);
    await bus.send(device, DeviceProtocolFlags.setLayoutFlag, small);
    expect(device.writes.last.$1, DeviceProtocolFlags.setLayoutFlag);
  });

  test(
    'busy retry of a multi-chunk message clears the glasses first',
    () async {
      final device = _FakeDevice(
        busyFlag: DeviceProtocolFlags.imageSpriteFlag,
        busyFailures: 1,
      );
      expect(
        await bus.send(device, DeviceProtocolFlags.imageSpriteFlag, big),
        isTrue,
      );
      expect(device.writes.map((w) => w.$1).toList(), [
        DeviceProtocolFlags.imageSpriteFlag,
        HaloDeviceBus.accumResetFlag,
        DeviceProtocolFlags.imageSpriteFlag,
      ]);
      expect(device.writes[1].$2, [DeviceProtocolFlags.imageSpriteFlag]);
    },
  );

  test('busy retry of a single-chunk message sends no reset', () async {
    final device = _FakeDevice(
      busyFlag: DeviceProtocolFlags.lightStatusFlag,
      busyFailures: 1,
    );
    await bus.send(device, DeviceProtocolFlags.lightStatusFlag, small);
    expect(device.writes.map((w) => w.$1).toList(), [
      DeviceProtocolFlags.lightStatusFlag,
      DeviceProtocolFlags.lightStatusFlag,
    ]);
  });

  test(
    'on-demand capture goes out during TTS; interval capture yields',
    () async {
      final device = _FakeDevice();
      HaloAudioTxBridge.beginTtsPlaybackHold();

      final interval = await bus.triggerCapture(
        device,
        resolution: 512,
        qualityIndex: 2,
      );
      expect(interval, isFalse);
      expect(device.writes, isEmpty);

      final onDemand = await bus.triggerCapture(
        device,
        resolution: 512,
        qualityIndex: 2,
        force: true,
      );
      expect(onDemand, isTrue);
      expect(device.writes.single.$1, DeviceProtocolFlags.captureFlag);
    },
  );

  test('image recovery reset is a queued control write', () async {
    final device = _FakeDevice();
    HaloAudioTxBridge.beginTtsPlaybackHold();
    await bus.resetDeviceAccumulator(
      device,
      DeviceProtocolFlags.imageSpriteFlag,
    );
    expect(device.writes.single.$1, HaloDeviceBus.accumResetFlag);
  });

  test('chunk estimate matches SDK framing', () {
    final device = _FakeDevice();
    expect(HaloDeviceBus.spansSeveralChunks(device, Uint8List(17)), isFalse);
    expect(HaloDeviceBus.spansSeveralChunks(device, Uint8List(18)), isTrue);
  });
}
