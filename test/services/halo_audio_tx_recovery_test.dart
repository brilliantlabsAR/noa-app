import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';

/// Guards the contracts behind the "Halo speaker goes silent mid-session" fix.
///
/// The bound path needs a real Android/iOS binding ([HaloAudioTxBridge
/// .isSupportedPlatform] is false on a host runner), so these cover the
/// unbound side — which is exactly where a false positive would do damage:
/// a stall report on every mic arm would tear down a healthy transport.
void main() {
  group('HaloAudioTxBridge unbound contracts', () {
    test('starts unbound so producers can detect a dead transport', () {
      expect(HaloAudioTxBridge.isBound, isFalse);
    });

    test(
      'waitUntilEmpty reports drained when unbound, never a stall',
      () async {
        await expectLater(
          HaloAudioTxBridge.waitUntilEmpty(),
          completion(isTrue),
        );
      },
    );

    test('reportTransportStalled is inert while unbound', () {
      var linkLostCalls = 0;
      HaloAudioTxBridge.onNativeLinkLost = () => linkLostCalls++;
      addTearDown(() => HaloAudioTxBridge.onNativeLinkLost = null);

      HaloAudioTxBridge.reportTransportStalled('test');

      expect(
        linkLostCalls,
        0,
        reason: 'an unbound transport has nothing to rebind',
      );
    });

    test('reportStallIfQueueStuck never reports while unbound', () async {
      var linkLostCalls = 0;
      HaloAudioTxBridge.onNativeLinkLost = () => linkLostCalls++;
      addTearDown(() => HaloAudioTxBridge.onNativeLinkLost = null);

      final reported = await HaloAudioTxBridge.reportStallIfQueueStuck('test');

      expect(reported, isFalse);
      expect(linkLostCalls, 0);
    });

    test('finish is inert while unbound', () async {
      await HaloAudioTxBridge.finish(reason: 'test');

      expect(HaloAudioTxBridge.isBound, isFalse);
      expect(HaloAudioTxBridge.isTransmitting, isFalse);
    });

    test('nothing is transmitting while unbound', () {
      expect(HaloAudioTxBridge.isTransmitting, isFalse);
      expect(HaloAudioTxBridge.isSpeechTransmitting, isFalse);
    });
  });
}
