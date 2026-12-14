import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/constants/realtime_constants.dart';

/// Builds the realtime WebSocket URL from the REST API base.
///
/// No credentials in the URL: query strings end up in proxy logs and in the
/// socket error text Crashlytics records. The access token goes in the
/// upgrade request's `Authorization` header instead
/// ([realtimeWebSocketHeaders]).
Uri buildRealtimeWebSocketUri() {
  final apiBase = NoaEnvConstants.apiBaseUrl.trim();
  return realtimeWebSocketUriFromApiBase(apiBase);
}

/// [buildRealtimeWebSocketUri] for an explicit REST base (testable).
Uri realtimeWebSocketUriFromApiBase(String apiBase) {
  final parsed = Uri.parse(apiBase);
  final scheme = parsed.scheme == 'https' ? 'wss' : 'ws';
  final host = parsed.host;
  final port = parsed.hasPort ? parsed.port : null;

  final path = parsed.path.endsWith('/')
      ? '${parsed.path.substring(0, parsed.path.length - 1)}${RealtimeConstants.realtimePath}'
      : '${parsed.path}${RealtimeConstants.realtimePath}';

  return Uri(scheme: scheme, host: host, port: port, path: path);
}

/// Upgrade-request headers that authenticate the realtime socket, plus this
/// build's `X-App-Build` / `X-App-Platform` ([appBuildHeaders]): without
/// them the server counts the socket (and the map) as an old build.
Map<String, String> realtimeWebSocketHeaders(
  String accessToken, {
  Map<String, String> appBuildHeaders = const {},
}) => {...appBuildHeaders, 'Authorization': 'Bearer $accessToken'};
