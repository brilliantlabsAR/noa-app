import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/ble_gatt_busy_retry.dart';

class _Busy implements Exception {
  @override
  String toString() =>
      'PlatformException(writeCharacteristic, gatt.writeCharacteristic() '
      'returned 201 : ERROR_GATT_WRITE_REQUEST_BUSY, null, null)';
}

void main() {
  group('BleGattBusyRetry', () {
    test('busy then success → returns, one backoff', () async {
      var calls = 0;
      final sleeps = <Duration>[];
      final r = await BleGattBusyRetry.run<int>(() async {
        calls += 1;
        if (calls == 1) {
          throw _Busy();
        }
        return 7;
      }, sleep: (d) async => sleeps.add(d));
      expect(r, 7);
      expect(calls, 2);
      expect(sleeps, [const Duration(milliseconds: 40)]);
    });

    test('exhausts retries → rethrows busy', () async {
      var calls = 0;
      final sleeps = <Duration>[];
      await expectLater(
        BleGattBusyRetry.run<void>(() async {
          calls += 1;
          throw _Busy();
        }, sleep: (d) async => sleeps.add(d)),
        throwsA(isA<_Busy>()),
      );
      expect(calls, BleGattBusyRetry.maxRetries + 1);
      expect(sleeps.length, BleGattBusyRetry.maxRetries);
      expect(sleeps.last, const Duration(milliseconds: 120));
    });

    test('non-busy error is not retried', () async {
      var calls = 0;
      await expectLater(
        BleGattBusyRetry.run<void>(() async {
          calls += 1;
          throw StateError('disconnected');
        }, sleep: (_) async {}),
        throwsStateError,
      );
      expect(calls, 1);
    });

    test('isBusyError matches wrapped exceptions', () {
      expect(
        BleGattBusyRetry.isBusyError(
          Exception('BrilliantBluetoothException: ${_Busy()}'),
        ),
        isTrue,
      );
      expect(BleGattBusyRetry.isBusyError(StateError('x')), isFalse);
    });

    test(
      'Halo 0.8.10 queue-full (ATT 0x11) retries with longer backoff',
      () async {
        var calls = 0;
        final sleeps = <Duration>[];
        final r = await BleGattBusyRetry.run<int>(() async {
          calls += 1;
          if (calls < 3) {
            throw Exception(
              'BrilliantBluetoothException: FlutterBluePlusException | '
              'writeCharacteristic | android-code: 17 | GATT_INSUFFICIENT_RESOURCES',
            );
          }
          return 1;
        }, sleep: (d) async => sleeps.add(d));
        expect(r, 1);
        expect(sleeps, const [
          Duration(milliseconds: 150),
          Duration(milliseconds: 300),
        ]);
      },
    );

    test('isQueueFullError matches iOS code and ignores auth errors', () {
      expect(
        BleGattBusyRetry.isQueueFullError(
          Exception(
            'writeCharacteristic | ios-code: 17 | Insufficient resources',
          ),
        ),
        isTrue,
      );
      expect(
        BleGattBusyRetry.isQueueFullError(
          Exception('android-code: 5 | GATT_INSUFFICIENT_AUTHENTICATION'),
        ),
        isFalse,
      );
    });
  });
}
