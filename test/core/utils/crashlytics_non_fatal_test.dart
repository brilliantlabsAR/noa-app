import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/crashlytics_non_fatal.dart';

void main() {
  group('crashlyticsErrorIsNonFatal', () {
    test('layout overflow is not a crash', () {
      expect(
        crashlyticsErrorIsNonFatal(
          'A RenderFlex overflowed by 29 pixels on the bottom.',
        ),
        isTrue,
      );
    });

    test('startModel stall timeout is not a crash', () {
      expect(
        crashlyticsErrorIsNonFatal(
          TimeoutException('startModel stalled for ModelId.whisper'),
        ),
        isTrue,
      );
    });

    test('iOS audio session activation failure is not a crash', () {
      expect(
        crashlyticsErrorIsNonFatal(
          PlatformException(
            code: '560557684',
            message: 'Session activation failed',
          ),
        ),
        isTrue,
      );
    });

    test('ticker timeout future not completed is not a crash', () {
      expect(
        crashlyticsErrorIsNonFatal(
          TimeoutException('Future not completed', const Duration(seconds: 2)),
        ),
        isTrue,
      );
    });

    test('keeps existing non-fatal I/O and plugin cases', () {
      expect(
        crashlyticsErrorIsNonFatal(Exception('MissingPluginException')),
        isTrue,
      );
      expect(
        crashlyticsErrorIsNonFatal(Exception('Failed host lookup')),
        isTrue,
      );
    });

    test('qlip Hugging Face download flaps are not a crash', () {
      expect(
        crashlyticsErrorIsNonFatal(
          PlatformException(
            code: 'QLIP_SDK_ERROR',
            message: 'HF download network error: HTTP 206',
          ),
        ),
        isTrue,
      );
    });

    test('Halo BLE ack timeouts are not a crash', () {
      expect(
        crashlyticsErrorIsNonFatal(
          Exception(
            'BrilliantBluetoothException: Timeout waiting for data response',
          ),
        ),
        isTrue,
      );
      expect(
        crashlyticsErrorIsNonFatal(
          Exception(
            'BrilliantBluetoothException: Timeout waiting for string response',
          ),
        ),
        isTrue,
      );
    });

    test('livekit_client internal errors are not a crash', () {
      for (final msg in [
        'Bad state: Future already completed',
        'Unable to RTCPeerConnection::getLocalDescription: Error: '
            'peerConnection not found!',
        'Unable to RTCPeerConnection::setConfiguration: '
            'setConfiguration(): peerConnection is null',
        'LiveKit Exception: [TimeoutException] Timeout',
        'LiveKit Exception: [TimeoutException] Signal request timed out',
        'LiveKit Exception: [NegotiationError] Unable to '
            'RTCPeerConnection::setLocalDescription',
        'LiveKit session cleaned up before completion',
      ]) {
        expect(crashlyticsErrorIsNonFatal(Exception(msg)), isTrue, reason: msg);
      }
    });

    test('unknown errors stay fatal', () {
      expect(crashlyticsErrorIsNonFatal(StateError('boom')), isFalse);
    });
  });

  group('crashlyticsErrorIsOfflineNoise', () {
    test('offline socket errors are skipped', () {
      for (final msg in [
        "WebSocketChannelException: SocketException: Failed host lookup: "
            "'api.example.test' (OS Error: No address associated with "
            'hostname, errno = 7)',
        'WebSocketChannelException: SocketException: Connection failed '
            '(OS Error: No route to host, errno = 65)',
        'WebSocketChannelException: HttpException: Connection reset by peer',
        'WebSocketChannelException: SocketException: Bad file descriptor '
            '(OS Error: Bad file descriptor, errno = 9)',
      ]) {
        expect(
          crashlyticsErrorIsOfflineNoise(Exception(msg)),
          isTrue,
          reason: msg,
        );
      }
    });

    test('other socket errors and non-socket errors are still reported', () {
      expect(
        crashlyticsErrorIsOfflineNoise(
          Exception(
            'WebSocketChannelException: WebSocketException: Connection was '
            'not upgraded to websocket',
          ),
        ),
        isFalse,
      );
      expect(
        crashlyticsErrorIsOfflineNoise(Exception('Connection reset by peer')),
        isFalse,
      );
    });
  });
}
