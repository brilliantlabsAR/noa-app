import 'package:noa/core/api/api_response.dart';

/// A realtime query the server refused for going over its rate limit
/// (`game.event.failed` with `code: rate_limited`).
class RateLimitedException implements Exception {
  const RateLimitedException({this.retryAfter});

  /// How long the server asked to wait, when it said.
  final Duration? retryAfter;

  @override
  String toString() => 'RateLimitedException(retryAfter: $retryAfter)';
}

/// Whether [error] is the server saying "too many requests": HTTP 429 or a
/// realtime `rate_limited` failure. Retrying the same thing another way
/// would only use up more of the same limit.
bool isRateLimited(Object error) =>
    error is RateLimitedException ||
    (error is ApiException && error.statusCode == 429);

/// How long to wait before trying again after [error]: the server's
/// `retryAfter` when it gave one (kept between 1 s and 60 s), else 3 s.
Duration rateLimitRetryDelay(Object error) {
  Duration? asked;
  if (error is RateLimitedException) {
    asked = error.retryAfter;
  } else if (error is ApiException) {
    asked = retryAfterFrom(error.errors);
  }
  if (asked == null) {
    return const Duration(seconds: 3);
  }
  if (asked < const Duration(seconds: 1)) {
    return const Duration(seconds: 1);
  }
  if (asked > const Duration(minutes: 1)) {
    return const Duration(minutes: 1);
  }
  return asked;
}

/// `retryAfter` / `retry_after` (seconds) from a server payload, if present.
Duration? retryAfterFrom(Map<String, dynamic>? payload) {
  if (payload == null) {
    return null;
  }
  final raw = payload['retryAfter'] ?? payload['retry_after'];
  final seconds = raw is num ? raw.toDouble() : double.tryParse('$raw');
  if (seconds == null || seconds.isNaN || seconds < 0) {
    return null;
  }
  return Duration(milliseconds: (seconds * 1000).round());
}
