import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/utils/livekit_token.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/services/noa_api.dart';

String _unsignedJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.sig';
}

ConnectionDetails _details(String token) {
  return ConnectionDetails(
    serverUrl: 'wss://example.livekit.cloud',
    roomName: 'room',
    participantName: 'user',
    participantToken: token,
  );
}

void main() {
  final now = DateTime.utc(2026, 8, 30, 12);

  group('isLiveKitTokenUsable', () {
    test('expired token is not usable', () {
      final token = _unsignedJwt({
        'exp':
            now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000,
      });
      expect(isLiveKitTokenUsable(token, now: now), isFalse);
    });

    test('token expiring inside skew is not usable', () {
      final token = _unsignedJwt({
        'exp':
            now.add(const Duration(seconds: 30)).millisecondsSinceEpoch ~/ 1000,
      });
      expect(isLiveKitTokenUsable(token, now: now), isFalse);
    });

    test('token expiring in one hour is usable', () {
      final token = _unsignedJwt({
        'exp': now.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
      });
      expect(isLiveKitTokenUsable(token, now: now), isTrue);
    });

    test('garbage string is not usable', () {
      expect(isLiveKitTokenUsable('not-a-jwt', now: now), isFalse);
    });

    test('wrong part count is not usable', () {
      expect(isLiveKitTokenUsable('only.two', now: now), isFalse);
    });

    test('missing exp is not usable', () {
      final token = _unsignedJwt({'sub': 'user'});
      expect(isLiveKitTokenUsable(token, now: now), isFalse);
    });

    test('empty string is not usable', () {
      expect(isLiveKitTokenUsable('', now: now), isFalse);
    });
  });

  group('liveKitCachedDetailsIfUsable', () {
    test('null cache means fetch', () {
      expect(liveKitCachedDetailsIfUsable(null), isNull);
    });

    test('expired cached token means fetch', () {
      final token = _unsignedJwt({
        'exp':
            now.subtract(const Duration(hours: 11)).millisecondsSinceEpoch ~/
            1000,
      });
      expect(liveKitCachedDetailsIfUsable(_details(token), now: now), isNull);
    });

    test('fresh cached token is returned', () {
      final token = _unsignedJwt({
        'exp': now.add(const Duration(hours: 5)).millisecondsSinceEpoch ~/ 1000,
      });
      final cached = _details(token);
      expect(liveKitCachedDetailsIfUsable(cached, now: now), same(cached));
    });

    test('isTokenUsable is false for a long-expired JWT', () {
      final token = _unsignedJwt({'exp': 1_000_000_000});
      expect(_details(token).isTokenUsable, isFalse);
    });
  });

  group('liveKitTokenIoModesForSession', () {
    test('full on-device seeds text/text', () {
      final io = liveKitTokenIoModesForSession(isFullOnDevice: true);
      expect(io, isNotNull);
      expect(io!.inputMode, 'text');
      expect(io.outputMode, 'text');
      expect(io.inputMode, isNot('audio_webrtc'));
      expect(io.outputMode, isNot('audio_pcm'));
    });

    test('cloud and hybrid omit both fields', () {
      expect(liveKitTokenIoModesForSession(isFullOnDevice: false), isNull);
    });
  });

  group('isUnrecoverableLiveKitTokenError', () {
    test('wrapped 401 from token retry is unrecoverable', () {
      expect(
        isUnrecoverableLiveKitTokenError(
          Exception('Authentication required to get LiveKit connection'),
        ),
        isTrue,
      );
    });

    test('invalid realtime key is unrecoverable', () {
      expect(
        isUnrecoverableLiveKitTokenError(
          const ApiException(
            type: ApiExceptionType.validation,
            message: 'bad key',
            statusCode: 400,
            errorCode: invalidRealtimeKeyErrorCode,
          ),
        ),
        isTrue,
      );
    });

    test('400 validation is unrecoverable', () {
      expect(
        isUnrecoverableLiveKitTokenError(
          ApiException.validation(message: 'bad body', statusCode: 400),
        ),
        isTrue,
      );
    });

    test('generic connect failure is recoverable', () {
      expect(
        isUnrecoverableLiveKitTokenError(Exception('Connection timeout')),
        isFalse,
      );
    });
  });
}
