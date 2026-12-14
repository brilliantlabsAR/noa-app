import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/realtime/realtime_ws_url.dart';

// Placeholder hosts only: the app reads the real base URL from `.env`
// (DEV_API_BASE_URL / PROD_API_BASE_URL) via NoaEnvConstants.apiBaseUrl.
void main() {
  group('realtime WebSocket URL', () {
    test('https base becomes wss with no query string', () {
      final uri = realtimeWebSocketUriFromApiBase('https://api.example.test/');
      expect(uri.toString(), 'wss://api.example.test/ws/realtime/');
      expect(uri.hasQuery, isFalse);
    });

    test('http base keeps its port and path prefix', () {
      final uri = realtimeWebSocketUriFromApiBase('http://localhost:8000/api/');
      expect(uri.toString(), 'ws://localhost:8000/api/ws/realtime/');
      expect(uri.hasQuery, isFalse);
    });

    test('token travels as a Bearer header', () {
      expect(realtimeWebSocketHeaders('abc.def.ghi'), {
        'Authorization': 'Bearer abc.def.ghi',
      });
    });

    test('build headers ride the handshake next to the token', () {
      expect(
        realtimeWebSocketHeaders(
          'abc.def.ghi',
          appBuildHeaders: const {
            'X-App-Build': '104',
            'X-App-Platform': 'ios',
          },
        ),
        {
          'X-App-Build': '104',
          'X-App-Platform': 'ios',
          'Authorization': 'Bearer abc.def.ghi',
        },
      );
    });
  });
}
