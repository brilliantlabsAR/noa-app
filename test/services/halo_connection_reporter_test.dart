import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/devices_repository.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/models/api/halo_connection_promo.dart';
import 'package:noa/models/device_version_info.dart';
import 'package:noa/services/halo_connection_reporter.dart';

class _FakeDevices implements DevicesRepository {
  final calls = <({String eui, String firmware})>[];
  bool fail = false;

  @override
  Future<List<HaloConnectionPromo>> reportHaloConnected({
    required String eui,
    required String firmwareVersion,
  }) async {
    calls.add((eui: eui, firmware: firmwareVersion));
    if (fail) {
      throw Exception('offline');
    }
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('version reply', () {
    test('build 107 Lua adds the EUI', () {
      final info = DeviceVersionInfo.fromDeviceResponse(
        'f_v:0.8.28|a_v:6b263a02023c91be|p_v:373e5f73|eui:2CF7F1A1B2C3D4E5',
      );
      expect(info.firmwareVersion, '0.8.28');
      expect(info.pkgVersion, '373e5f73');
      expect(info.eui, '2CF7F1A1B2C3D4E5');
    });

    test('older scripts send none', () {
      final info = DeviceVersionInfo.fromDeviceResponse(
        'f_v:0.8.28|a_v:e6ebbee451ea4c94|p_v:373e5f73',
      );
      expect(info.eui, isEmpty);
      expect(info.isComplete, isTrue);
    });
  });

  test('promos are read by code and plan', () {
    final promos = HaloConnectionPromo.listFrom([
      {
        'code': 'halo_first_connect',
        'plan': 'plus',
        'expiresAt': '2026-11-28T00:00:00Z',
        'grantedNow': true,
      },
      'junk',
    ]);
    expect(promos.single.code, HaloConnectionPromo.haloFirstConnect);
    expect(promos.single.plan, 'plus');
    expect(promos.single.grantedNow, isTrue);
    expect(promos.single.expiresAt, DateTime.utc(2026, 11, 28));
    expect(HaloConnectionPromo.listFrom(null), isEmpty);
  });

  group('HaloConnectionReporter', () {
    late _FakeDevices devices;
    late String? userId;
    late _MemStorage storage;
    late DateTime now;
    late ProviderContainer container;

    ProviderContainer build() => ProviderContainer(
      overrides: [
        devicesRepositoryProvider.overrideWithValue(devices),
        currentUserIdProvider.overrideWith((ref) => userId),
        appStorageProvider.overrideWithValue(storage),
        connectedBluetoothDeviceProvider.overrideWithValue(null),
        haloReportClockProvider.overrideWithValue(() => now),
      ],
    );

    setUp(() {
      devices = _FakeDevices();
      userId = 'u1';
      storage = _MemStorage();
      now = DateTime(2026, 11, 21, 9);
      container = build();
    });

    tearDown(() => container.dispose());

    HaloConnectionReporter reporter() =>
        container.read(haloConnectionReporterProvider);

    const halo = '2CF7F1A1B2C3D4E5';

    test('once per 6 h per account and Halo, upper-cased', () async {
      await reporter().report(
        eui: '2cf7f1a1b2c3d4e5',
        firmwareVersion: '0.8.28',
      );
      now = now.add(const Duration(hours: 5));
      await reporter().report(eui: halo, firmwareVersion: '0.8.28');
      expect(devices.calls, hasLength(1));
      expect(devices.calls.single.eui, halo);
      expect(devices.calls.single.firmware, '0.8.28');

      // Past the window: the next connection reports again.
      now = now.add(const Duration(hours: 2));
      await reporter().report(eui: halo, firmwareVersion: '0.8.29');
      expect(devices.calls, hasLength(2));
    });

    test('the window survives an app restart', () async {
      await reporter().report(eui: halo, firmwareVersion: '');
      container.dispose();
      container = build();
      now = now.add(const Duration(hours: 1));
      await reporter().report(eui: halo, firmwareVersion: '');
      expect(devices.calls, hasLength(1));
    });

    test('another Halo or another account is sent again', () async {
      await reporter().report(eui: halo, firmwareVersion: '');
      await reporter().report(eui: '2CF7F1000000000A', firmwareVersion: '');
      userId = 'u2';
      container.invalidate(currentUserIdProvider);
      await reporter().report(eui: halo, firmwareVersion: '');
      // u1: both Halos; u2 signing in reports the Halo connected now, then
      // its own connection of the first Halo.
      expect(devices.calls.map((c) => c.eui), [
        halo,
        '2CF7F1000000000A',
        '2CF7F1000000000A',
        halo,
      ]);
    });

    test('a failure is retried on the next connection', () async {
      devices.fail = true;
      await reporter().report(eui: halo, firmwareVersion: '');
      devices.fail = false;
      await reporter().report(eui: halo, firmwareVersion: '');
      await reporter().report(eui: halo, firmwareVersion: '');
      expect(devices.calls, hasLength(2));
    });

    test('a failure is retried later while connected', () {
      fakeAsync((async) {
        devices.fail = true;
        reporter().report(eui: halo, firmwareVersion: '');
        async.flushMicrotasks();
        expect(devices.calls, hasLength(1));
        devices.fail = false;
        async.elapse(const Duration(minutes: 1, seconds: 1));
        expect(devices.calls, hasLength(2));
      });
    });

    test('signing in with a Halo connected reports it', () async {
      userId = null;
      container.invalidate(currentUserIdProvider);
      await reporter().report(eui: halo, firmwareVersion: '');
      expect(devices.calls, isEmpty);
      userId = 'u1';
      container.invalidate(currentUserIdProvider);
      container.read(currentUserIdProvider);
      await Future<void>.delayed(Duration.zero);
      expect(devices.calls, hasLength(1));
    });

    test('no call without an EUI', () async {
      await reporter().report(eui: '', firmwareVersion: '0.8.28');
      await reporter().report(eui: 'not-an-eui', firmwareVersion: '0.8.28');
      expect(devices.calls, isEmpty);
    });
  });
}

/// In-memory app storage (the real one is native).
class _MemStorage implements AppStorage {
  final Map<String, int> ints = {};

  @override
  int? getInt(String key) => ints[key];

  @override
  Future<void> setInt(String key, int value) async => ints[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
