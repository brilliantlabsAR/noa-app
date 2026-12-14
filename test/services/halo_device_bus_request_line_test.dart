import 'dart:async';
import 'dart:typed_data';

import 'package:brilliant_ble/brilliant_connection_state.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_device_bus.dart';

/// Answers each `sendMessage` with [printed] lines on [stringResponse];
/// throws Android GATT busy for the first [busyFailures] writes.
class _FakeDevice extends BrilliantDevice {
  _FakeDevice({required this.printed, this.busyFailures = 0})
    : super(
        state: BrilliantConnectionState.connected,
        device: BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF'),
        maxDataLength: 20,
      );

  final List<String> printed;
  int busyFailures;
  final List<(int, Uint8List)> sent = [];
  final _strings = StreamController<String>.broadcast();

  @override
  Stream<String> get stringResponse => _strings.stream;

  @override
  Future<void> sendMessage(
    int msgCode,
    Uint8List payload, {
    bool awaitBtResponse = true,
  }) async {
    sent.add((msgCode, payload));
    if (busyFailures > 0) {
      busyFailures--;
      throw Exception('ERROR_GATT_WRITE_REQUEST_BUSY (returned 201)');
    }
    scheduleMicrotask(() {
      for (final line in printed) {
        _strings.add(line);
      }
    });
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

  bool isImu(String line) => line.startsWith('IMU:');
  final payload = Uint8List.fromList([0]);

  test('returns the matching printed line, not the first one', () async {
    final device = _FakeDevice(
      printed: ['Starting microphone (AI/WW)', ' IMU:{"pitch":1.00} '],
    );
    expect(
      await bus.requestLine(device, 0x57, payload, isReply: isImu),
      'IMU:{"pitch":1.00}',
    );
    expect(device.sent.single.$1, 0x57);
  });

  test('retries a GATT busy write', () async {
    final device = _FakeDevice(printed: ['IMU:{"ok":1}'], busyFailures: 1);
    expect(
      await bus.requestLine(device, 0x57, payload, isReply: isImu),
      'IMU:{"ok":1}',
    );
    expect(device.sent, hasLength(2));
  });

  test(
    'joins a reply split across notifications until it is complete',
    () async {
      final device = _FakeDevice(
        printed: ['IMU:{"accelerometer":{"x":1,', '"y":2,"z":3}}'],
      );
      expect(
        await bus.requestLine(
          device,
          0x57,
          payload,
          isReply: isImu,
          isComplete: (line) => line.endsWith('}'),
        ),
        'IMU:{"accelerometer":{"x":1,"y":2,"z":3}}',
      );
    },
  );

  test('times out when nothing matching is printed', () async {
    final device = _FakeDevice(printed: ['hello']);
    await expectLater(
      bus.requestLine(
        device,
        0x57,
        payload,
        isReply: isImu,
        timeout: const Duration(milliseconds: 50),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('throws without a device', () async {
    await expectLater(
      bus.requestLine(null, 0x57, payload, isReply: isImu),
      throwsStateError,
    );
  });
}
