import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/glassless_session_identity.dart';

void main() {
  group('GlasslessSessionIdentity.resolveVasLoadDevice', () {
    test('phoneMode never falls back to BLE connectedDevice', () {
      expect(
        GlasslessSessionIdentity.resolveVasLoadDevice(
          phoneMode: true,
          liveKitDevice: null,
          bluetoothConnectedDevice: 'ble-halo',
        ),
        isNull,
      );
      expect(
        GlasslessSessionIdentity.resolveVasLoadDevice(
          phoneMode: true,
          liveKitDevice: 'stale-device',
          bluetoothConnectedDevice: 'ble-halo',
        ),
        isNull,
      );
    });

    test('Halo uses liveKit device then bluetooth fallback', () {
      expect(
        GlasslessSessionIdentity.resolveVasLoadDevice(
          phoneMode: false,
          liveKitDevice: 'lk-device',
          bluetoothConnectedDevice: 'ble-halo',
        ),
        'lk-device',
      );
      expect(
        GlasslessSessionIdentity.resolveVasLoadDevice(
          phoneMode: false,
          liveKitDevice: null,
          bluetoothConnectedDevice: 'ble-halo',
        ),
        'ble-halo',
      );
      expect(
        GlasslessSessionIdentity.resolveVasLoadDevice(
          phoneMode: false,
          liveKitDevice: null,
          bluetoothConnectedDevice: null,
        ),
        isNull,
      );
    });
  });

  group('GlasslessSessionIdentity.isGlasslessPhoneSession', () {
    test('true only when phoneMode and device is null', () {
      expect(
        GlasslessSessionIdentity.isGlasslessPhoneSession(
          phoneMode: true,
          device: null,
        ),
        isTrue,
      );
      expect(
        GlasslessSessionIdentity.isGlasslessPhoneSession(
          phoneMode: true,
          device: 'ble-halo',
        ),
        isFalse,
      );
      expect(
        GlasslessSessionIdentity.isGlasslessPhoneSession(
          phoneMode: false,
          device: null,
        ),
        isFalse,
      );
    });
  });
}
