import 'dart:async';

import 'package:brilliant_ble/brilliant_connection_state.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_device_bus.dart';

/// Answers each `sendString` with [printed] lines on [stringResponse];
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
  final List<String> sent = [];
  final _strings = StreamController<String>.broadcast();

  @override
  Stream<String> get stringResponse => _strings.stream;

  @override
  Future<String?> sendString(
    String string, {
    bool awaitResponse = true,
    bool log = true,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    sent.add(string);
    if (busyFailures > 0) {
      busyFailures--;
      throw Exception('ERROR_GATT_WRITE_REQUEST_BUSY (returned 201)');
    }
    scheduleMicrotask(() {
      for (final line in printed) {
        _strings.add(line);
      }
    });
    return null;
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

  bool isJson(String line) => line.startsWith('{');

  test('returns the matching printed line, not the first one', () async {
    final device = _FakeDevice(
      printed: ['Starting microphone (AI/WW)', ' {"pitch":1.00} '],
    );
    expect(
      await bus.runLua(device, 'print(1)', isReply: isJson),
      '{"pitch":1.00}',
    );
  });

  test('retries a GATT busy write', () async {
    final device = _FakeDevice(printed: ['{"ok":1}'], busyFailures: 1);
    expect(await bus.runLua(device, 'print(1)', isReply: isJson), '{"ok":1}');
    expect(device.sent, hasLength(2));
  });

  test('times out when nothing matching is printed', () async {
    final device = _FakeDevice(printed: ['hello']);
    await expectLater(
      bus.runLua(
        device,
        'print(1)',
        isReply: isJson,
        timeout: const Duration(milliseconds: 50),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('throws without a device', () async {
    await expectLater(
      bus.runLua(null, 'print(1)', isReply: isJson),
      throwsStateError,
    );
  });
}
