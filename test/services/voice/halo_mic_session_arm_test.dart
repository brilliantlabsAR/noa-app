import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/halo_mic_session_arm.dart';

void main() {
  group('HaloMicSessionArm.isGattBusyOrTimeout', () {
    test('detects Android GATT busy', () {
      expect(
        HaloMicSessionArm.isGattBusyOrTimeout(
          Exception(
            'PlatformException(writeCharacteristic, gatt.writeCharacteristic() '
            'returned 201 : ERROR_GATT_WRITE_REQUEST_BUSY, null, null)',
          ),
        ),
        isTrue,
      );
    });

    test('detects Future timeout', () {
      expect(
        HaloMicSessionArm.isGattBusyOrTimeout(
          TimeoutException('Future not completed'),
        ),
        isTrue,
      );
    });

    test('false for unrelated errors', () {
      expect(
        HaloMicSessionArm.isGattBusyOrTimeout(StateError('device null')),
        isFalse,
      );
    });
  });

  group('HaloMicSessionArm.shouldRetryStartListening', () {
    test('retries busy errors within attempt budget', () {
      expect(
        HaloMicSessionArm.shouldRetryStartListening(
          attemptIndex: 0,
          error: Exception('ERROR_GATT_WRITE_REQUEST_BUSY'),
        ),
        isTrue,
      );
      expect(
        HaloMicSessionArm.shouldRetryStartListening(
          attemptIndex: 2,
          error: Exception('ERROR_GATT_WRITE_REQUEST_BUSY'),
        ),
        isFalse,
      );
    });
  });
}
