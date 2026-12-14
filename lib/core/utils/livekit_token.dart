import 'dart:convert';

import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/services/noa_api.dart';

/// Treat a token that expires within this window as already unusable.
const Duration liveKitTokenExpirySkew = Duration(seconds: 60);

/// Whether [token] can still be sent to LiveKit `room.connect()`.
///
/// Returns false when the JWT cannot be parsed, [exp] is missing, or
/// expiry minus [now] is inside [skew] (clock-skew / connect-timeout buffer).
bool isLiveKitTokenUsable(
  String token, {
  Duration skew = liveKitTokenExpirySkew,
  DateTime? now,
}) {
  if (token.isEmpty) {
    return false;
  }
  final parts = token.split('.');
  if (parts.length != 3) {
    return false;
  }
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final decoded = jsonDecode(payload);
    if (decoded is! Map) {
      return false;
    }
    final exp = decoded['exp'];
    if (exp is! num) {
      return false;
    }
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      (exp * 1000).round(),
      isUtc: true,
    );
    final clock = (now ?? DateTime.now()).toUtc();
    return expiry.isAfter(clock.add(skew));
  } catch (_) {
    return false;
  }
}

/// Cached details when the JWT is still usable; otherwise null (must refetch).
ConnectionDetails? liveKitCachedDetailsIfUsable(
  ConnectionDetails? cached, {
  DateTime? now,
}) {
  if (cached == null ||
      !isLiveKitTokenUsable(cached.participantToken, now: now)) {
    return null;
  }
  return cached;
}

extension LiveKitConnectionDetailsToken on ConnectionDetails {
  bool get isTokenUsable => isLiveKitTokenUsable(participantToken);
}

/// Optional `inputMode` / `outputMode` for POST `/api/token/livekit/generate/`.
///
/// Wire values are only `"audio"` or `"text"` — never `audio_webrtc`.
class LiveKitTokenIoModes {
  const LiveKitTokenIoModes({
    required this.inputMode,
    required this.outputMode,
  });

  final String inputMode;
  final String outputMode;
}

/// Token I/O fields when they differ from the backend default (audio/audio).
///
/// Null means omit both keys so cloud and hybrid POSTs stay identical to
/// today's body. Full on-device seeds text/text so the agent does not open
/// cloud STT/TTS before the post-join RPC.
LiveKitTokenIoModes? liveKitTokenIoModesForSession({
  required bool isFullOnDevice,
}) {
  if (!isFullOnDevice) {
    return null;
  }
  return const LiveKitTokenIoModes(inputMode: 'text', outputMode: 'text');
}

/// True when a token-generate failure should abort join retries (not ICE/network).
///
/// `_getConnectionDetailsWithRetry` wraps 401 as "Authentication required…".
bool isUnrecoverableLiveKitTokenError(Object error) {
  final errStr = error.toString().toLowerCase();
  if (errStr.contains('401') ||
      errStr.contains('unauthorized') ||
      errStr.contains('authentication required')) {
    return true;
  }
  if (error is ApiException) {
    if (error.errorCode == invalidRealtimeKeyErrorCode) {
      return true;
    }
    if (error.isValidationError && error.statusCode == 400) {
      return true;
    }
  }
  return false;
}
