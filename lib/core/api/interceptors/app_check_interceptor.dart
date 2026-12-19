import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/noa_env_constants.dart';

final _log = Logger('AppCheckInterceptor');

/// Returns the current App Check token, or null when the SDK has none.
typedef AppCheckTokenSource = Future<String?> Function();

/// Sends a Firebase App Check token with every API request, so the server
/// can tell the genuine app on a genuine device from scripts.
///
/// With a token: `X-Firebase-AppCheck: <token>`. Without one, the request
/// still goes out, carrying `X-Firebase-AppCheck-Error: <reason>` instead,
/// so the server can tell a device that cannot attest from an old build
/// that never tries. The server decides what to refuse.
///
/// The SDK caches the token and refreshes it before it expires, so most
/// requests read it from memory. After a failure the same reason is reused
/// for [firstRetryAfterFailure] (a first attestation often fails once and
/// then works), and for [retryAfterFailure] after failures in a row, instead
/// of asking the SDK again on every request.
class AppCheckInterceptor extends Interceptor {
  AppCheckInterceptor({
    AppCheckTokenSource? tokenSource,
    bool? isAndroid,
    bool? usesDebugProvider,
    DateTime Function()? now,
  }) : _tokenSource = tokenSource ?? _firebaseToken,
       _isAndroid = isAndroid ?? Platform.isAndroid,
       _usesDebugProvider = usesDebugProvider ?? _debugProviderInUse,
       _now = now ?? DateTime.now;

  static const String tokenHeader = 'X-Firebase-AppCheck';
  static const String errorHeader = 'X-Firebase-AppCheck-Error';

  /// First attestation on a new install can take a few seconds; after that
  /// the token comes from the SDK's cache.
  static const Duration tokenTimeout = Duration(seconds: 10);
  static const Duration firstRetryAfterFailure = Duration(seconds: 10);
  static const Duration retryAfterFailure = Duration(minutes: 1);

  final AppCheckTokenSource _tokenSource;
  final bool _isAndroid;
  final bool _usesDebugProvider;
  final DateTime Function() _now;

  Future<({String? token, String? error})>? _inFlight;
  String? _lastError;
  DateTime? _lastErrorAt;
  int _failuresInARow = 0;

  static Future<bool>? _activation;

  /// Debug builds, and Android dev builds (sent through Firebase App
  /// Distribution, not Play, so Play Integrity never recognises them), use
  /// the debug provider. Each install's debug token must be registered in
  /// that flavour's Firebase project before it gets valid tokens.
  static bool get _debugProviderInUse =>
      kDebugMode || (Platform.isAndroid && NoaEnvConstants.flavor != 'prod');

  /// Starts App Check. Call once, after `Firebase.initializeApp()` and
  /// before the first API request; later calls return the same result.
  static Future<bool> activate() => _activation ??= _activate();

  static Future<bool> _activate() async {
    final debug = _debugProviderInUse;
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: debug
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        // App Attest only: every iOS version the app supports has it, so
        // the DeviceCheck fallback would never be used.
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleAppAttestProvider(),
      );
      _log.info('App Check active (debug provider: $debug)');
      // Start the first attestation now, so it is done (or has failed once)
      // before the first sign-in. Requests still fetch their own token.
      unawaited(
        FirebaseAppCheck.instance.getToken().then<void>(
          (_) {},
          onError: (Object e) => _log.info('App Check warm-up failed: $e'),
        ),
      );
      return true;
    } catch (e) {
      _log.warning('App Check activation failed: $e');
      return false;
    }
  }

  static Future<String?> _firebaseToken() async {
    if (!await activate()) {
      throw const _AppCheckNotActivated();
    }
    return FirebaseAppCheck.instance.getToken();
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final result = await _current();
    final token = result.token;
    if (token != null) {
      options.headers[tokenHeader] = token;
    } else {
      options.headers[errorHeader] = result.error;
    }
    handler.next(options);
  }

  Future<({String? token, String? error})> _current() {
    final failedAt = _lastErrorAt;
    final wait = _failuresInARow > 1
        ? retryAfterFailure
        : firstRetryAfterFailure;
    if (failedAt != null) {
      final sinceFailure = _now().difference(failedAt);
      // A clock moved backward makes the gap negative: ask again rather than
      // reuse the failure until the clock catches up.
      if (!sinceFailure.isNegative && sinceFailure < wait) {
        return Future.value((token: null, error: _lastError));
      }
    }
    return _inFlight ??= _fetch().whenComplete(() => _inFlight = null);
  }

  Future<({String? token, String? error})> _fetch() async {
    try {
      final token = await _tokenSource().timeout(tokenTimeout);
      if (token == null || token.isEmpty) {
        return _failed('no_token', 'the SDK returned no token');
      }
      _lastError = null;
      _lastErrorAt = null;
      _failuresInARow = 0;
      return (token: token, error: null);
    } catch (e) {
      return _failed(
        reasonFor(
          e,
          isAndroid: _isAndroid,
          usesDebugProvider: _usesDebugProvider,
        ),
        e,
      );
    }
  }

  ({String? token, String? error}) _failed(String reason, Object cause) {
    if (reason != _lastError) {
      _log.warning('No App Check token ($reason): $cause');
    }
    _lastError = reason;
    _lastErrorAt = _now();
    _failuresInARow++;
    return (token: null, error: reason);
  }

  /// Short reason code for [errorHeader]. The server keeps `[a-z0-9_]`, at
  /// most 40 characters.
  @visibleForTesting
  static String reasonFor(
    Object error, {
    required bool isAndroid,
    required bool usesDebugProvider,
  }) {
    if (error is TimeoutException) {
      return 'timeout';
    }
    if (error is _AppCheckNotActivated) {
      return 'not_activated';
    }
    if (error is SocketException) {
      return 'network';
    }
    final text =
        (error is FirebaseException
                ? '${error.code} ${error.message}'
                : error.toString())
            .toLowerCase();
    if (text.contains('network') ||
        text.contains('offline') ||
        text.contains('timed out')) {
      return 'network';
    }
    if (usesDebugProvider) {
      return 'debug_provider_failed';
    }
    if (isAndroid) {
      if (text.contains('play_services') ||
          text.contains('play_store') ||
          text.contains('google play services')) {
        return 'play_services_unavailable';
      }
      return 'play_integrity_failed';
    }
    if (text.contains('not supported') || text.contains('unsupported')) {
      return 'app_attest_unsupported';
    }
    return _appAttestReason(text);
  }

  /// The iOS plugin drops the native error code on the way to Dart, but the
  /// message keeps the SDK's failure reason: Apple's DeviceCheck error name
  /// when the App Attest service failed, or the HTTP status when Firebase
  /// refused the exchange.
  static String _appAttestReason(String text) {
    if (text.contains('dcerrorserverunavailable')) {
      return 'app_attest_server_unavailable';
    }
    if (text.contains('dcerrorinvalidkey')) {
      return 'app_attest_invalid_key';
    }
    if (text.contains('dcerrorinvalidinput')) {
      return 'app_attest_invalid_input';
    }
    if (text.contains('dcerrorunknownsystemfailure')) {
      return 'app_attest_system_failure';
    }
    final status = RegExp(r'http status code: (\d{3})').firstMatch(text);
    if (status != null) {
      return 'app_attest_http_${status.group(1)}';
    }
    if (text.contains('keychain')) {
      return 'app_attest_keychain';
    }
    return 'app_attest_failed';
  }
}

class _AppCheckNotActivated implements Exception {
  const _AppCheckNotActivated();

  @override
  String toString() => 'App Check is not active';
}
