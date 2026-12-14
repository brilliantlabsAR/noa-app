import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_device_bus.dart';

void main() {
  tearDown(HaloAudioTxBridge.endTtsPlaybackHold);

  group('HaloDeviceBus.defersToAudioTx', () {
    test('display and photo yield the GATT pipe to LC3 Audio TX', () {
      expect(
        HaloDeviceBus.defersToAudioTx(BleTrafficClass.displayLight),
        isTrue,
      );
      expect(
        HaloDeviceBus.defersToAudioTx(BleTrafficClass.displayHeavy),
        isTrue,
      );
      expect(HaloDeviceBus.defersToAudioTx(BleTrafficClass.photo), isTrue);
    });

    test('mic and playback control still go through during Audio TX', () {
      expect(HaloDeviceBus.defersToAudioTx(BleTrafficClass.control), isFalse);
    });

    test('speech wave / set layout default to displayLight', () {
      expect(
        HaloDeviceBus.trafficClassForFlag(DeviceProtocolFlags.speechWaveFlag),
        BleTrafficClass.displayLight,
      );
      expect(
        HaloDeviceBus.trafficClassForFlag(DeviceProtocolFlags.setLayoutFlag),
        BleTrafficClass.displayLight,
      );
    });

    test('get_pan yields like display, startPlayback stays control', () {
      expect(
        HaloDeviceBus.trafficClassForTxCode(DeviceProtocolFlags.getPanFlag),
        BleTrafficClass.displayLight,
      );
      expect(
        HaloDeviceBus.trafficClassForTxCode(
          DeviceProtocolFlags.startPlaybackFlag,
        ),
        BleTrafficClass.control,
      );
    });
  });

  group('HaloAudioTxBridge.playbackOwnsGatt', () {
    test('TTS hold owns GATT before native TX starts', () {
      expect(HaloAudioTxBridge.playbackOwnsGatt, isFalse);
      HaloAudioTxBridge.beginTtsPlaybackHold();
      expect(HaloAudioTxBridge.playbackOwnsGatt, isTrue);
      HaloAudioTxBridge.endTtsPlaybackHold();
      expect(HaloAudioTxBridge.playbackOwnsGatt, isFalse);
    });
  });

  // ─── Phase A: gate narrowing ─────────────────────────────────────────────
  //
  // The new _awaitGattTurnOrSkip uses isSpeechTransmitting (real LC3 frames
  // only) not playbackOwnsGatt (thinking-arm + underrun-grace inclusive).
  // These tests verify the distinction so a regression is immediately visible.

  group('HaloAudioTxBridge — thinking-arm vs real-frame distinction', () {
    test('isSpeechTransmitting is false during thinking-arm '
        '(hold set but no frames enqueued)', () {
      // Simulate TTS arming: hold set, but native bridge not bound → no frames.
      HaloAudioTxBridge.beginTtsPlaybackHold();
      // Old gate (playbackOwnsGatt) would have blocked here.
      expect(HaloAudioTxBridge.playbackOwnsGatt, isTrue);
      // New gate (isSpeechTransmitting) does NOT block — safe window.
      expect(HaloAudioTxBridge.isSpeechTransmitting, isFalse);
    });

    test('isSpeechTransmitting is false after endTtsPlaybackHold '
        'with no pending frames', () {
      HaloAudioTxBridge.beginTtsPlaybackHold();
      HaloAudioTxBridge.endTtsPlaybackHold();
      expect(HaloAudioTxBridge.isSpeechTransmitting, isFalse);
      expect(HaloAudioTxBridge.playbackOwnsGatt, isFalse);
    });

    test('neither gate blocks when TTS has never been armed', () {
      expect(HaloAudioTxBridge.playbackOwnsGatt, isFalse);
      expect(HaloAudioTxBridge.isSpeechTransmitting, isFalse);
    });
  });

  group('HaloDeviceBus QoS counters', () {
    ProviderContainer? container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() => container?.dispose());

    test('busSkippedTotal and busSkippedByClass start at zero', () {
      final bus = container!.read(haloDeviceBusProvider.notifier);
      expect(bus.busSkippedTotal, 0);
      expect(bus.busSkippedByClass, isEmpty);
    });

    test('resetBusSkipCounters restores zero state', () {
      final bus = container!.read(haloDeviceBusProvider.notifier);
      bus.resetBusSkipCounters();
      expect(bus.busSkippedTotal, 0);
      expect(bus.busSkippedByClass, isEmpty);
    });

    test('busSkippedByClass is unmodifiable', () {
      final bus = container!.read(haloDeviceBusProvider.notifier);
      expect(
        () => bus.busSkippedByClass[BleTrafficClass.photo] = 99,
        throwsUnsupportedError,
      );
    });
  });
}
