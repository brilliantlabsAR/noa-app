import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// What the backend answered to a device-key confirm request.
enum DeviceKeyConfirmOutcome {
  /// 200 `{confirmed: true}`: initialize again.
  confirmed,

  /// 400 `invalid` / `platform_not_supported`: never retried this launch.
  invalid,

  /// 401 / 403: the API client's auth handling runs; try again later.
  auth,

  /// 429 `device_limit`: this account has used up its device keys.
  deviceLimit,

  /// 429 `rate_limited` (or any other 429).
  rateLimited,

  /// 502 `thestage_rejected`: TheStage refused; retry on the next launch.
  theStageRejected,

  /// 503 `thestage_unavailable` / `not_configured`, other 5xx.
  unavailable,

  /// No response (offline, timeout).
  network,
}

/// Result of one confirm request.
class DeviceKeyConfirmResult {
  const DeviceKeyConfirmResult(
    this.outcome, {
    this.code,
    this.message,
    this.retryAfter,
  });

  final DeviceKeyConfirmOutcome outcome;

  /// Server `code`, when there was one.
  final String? code;

  /// Server `message` (user-facing), when there was one.
  final String? message;

  /// Server `retry_after` on a 429, when there was one.
  final Duration? retryAfter;

  /// Maps an HTTP status and error body (`{code, detail, errorCode,
  /// message}`) to an outcome. Switches on `code`.
  static DeviceKeyConfirmResult fromResponse(int? status, Object? body) {
    final map = body is Map ? body : const <Object?, Object?>{};
    final code = map['code']?.toString();
    final message = map['message']?.toString();
    final retryRaw = map['retry_after'] ?? map['retryAfter'];
    final retryAfter = retryRaw is num
        ? Duration(seconds: retryRaw.ceil())
        : null;

    DeviceKeyConfirmResult of(DeviceKeyConfirmOutcome o) =>
        DeviceKeyConfirmResult(
          o,
          code: code,
          message: message,
          retryAfter: retryAfter,
        );

    if (status == null) {
      return of(DeviceKeyConfirmOutcome.network);
    }
    if (status >= 200 && status < 300) {
      if (map['confirmed'] == true) {
        return of(DeviceKeyConfirmOutcome.confirmed);
      }
      return of(DeviceKeyConfirmOutcome.invalid);
    }
    if (status == 400) {
      return of(DeviceKeyConfirmOutcome.invalid);
    }
    if (status == 401 || status == 403) {
      return of(DeviceKeyConfirmOutcome.auth);
    }
    if (status == 429) {
      if (code == 'device_limit') {
        return of(DeviceKeyConfirmOutcome.deviceLimit);
      }
      return of(DeviceKeyConfirmOutcome.rateLimited);
    }
    if (status == 502) {
      return of(DeviceKeyConfirmOutcome.theStageRejected);
    }
    if (status >= 500) {
      return of(DeviceKeyConfirmOutcome.unavailable);
    }
    return of(DeviceKeyConfirmOutcome.invalid);
  }
}

/// Device-key setup failed. [retryAt] is when the next attempt may run;
/// null means not again this launch.
class DeviceKeyAuthException implements Exception {
  DeviceKeyAuthException(this.userMessage, {this.retryAt, this.cause});

  /// Safe to show in the model status.
  final String userMessage;

  final DateTime? retryAt;

  /// Server code or SDK exception, for logs.
  final Object? cause;

  @override
  String toString() =>
      'DeviceKeyAuthException: $userMessage (cause: $cause, retryAt: $retryAt)';
}

typedef DeviceKeyInitialize = Future<void> Function();
typedef DeviceKeyRegister = Future<DeviceRegistration> Function();
typedef DeviceKeyConfirm = Future<DeviceKeyConfirmResult> Function(
  DeviceRegistration registration,
);

/// TheStage device-key auth (iOS and Android release builds): `initialize(clientId:)`,
/// and on [DeviceNotRegisteredException] register a key, have our backend
/// confirm it, then initialize once more. Never loops: every failure carries
/// the earliest time it may be tried again.
class TheStageDeviceKeyAuth {
  TheStageDeviceKeyAuth({
    required this.initialize,
    required this.register,
    required this.confirm,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static final _log = Logger('TheStageDeviceKeyAuth');

  static const _baseBackoff = Duration(seconds: 30);
  static const _maxBackoff = Duration(minutes: 10);
  static const _deviceLimitBackoff = Duration(hours: 1);

  static const _genericMessage =
      'On-device AI could not be set up. Check your connection and try again.';
  static const _restartMessage =
      'On-device AI could not be set up. Restart the app to try again.';

  final DeviceKeyInitialize initialize;
  final DeviceKeyRegister register;
  final DeviceKeyConfirm confirm;
  final DateTime Function() _now;

  /// Consecutive retryable failures, for the backoff.
  int _failures = 0;

  /// Apple's `DCError.invalidInput` (DeviceCheck error 2): the SDK still holds
  /// a key id in the keychain, which survives deleting the app, but iOS
  /// deleted the App Attest key itself with the app. TheStageCore before
  /// 96390c9 reported this as a plain error, not
  /// [DeviceNotRegisteredException], so register a new key. Newer SDKs throw
  /// [DeviceNotRegisteredException] instead; this stays as a fallback.
  static bool isMissingDeviceKey(Object error) =>
      error.toString().contains('com.apple.devicecheck.error error 2');

  /// Package name of the Google Play Store installer.
  static const String playStoreInstaller = 'com.android.vending';

  /// Android: register a development key unless Google Play installed this
  /// app. Play installs are signed with Play's app-signing certificate, the
  /// client's one production certificate. Everything else (`flutter run`,
  /// adb, an APK shared by hand) is signed with our upload or debug key,
  /// which TheStage lists as development certificates.
  static bool usesDevelopmentKey(String? installerStore) =>
      installerStore != playStoreInstaller;

  /// Initializes; registers this install first when TheStage asks for it.
  Future<void> initializeWithRegistration() async {
    try {
      await initialize();
      _failures = 0;
      return;
    } on DeviceNotRegisteredException catch (e) {
      _log.info('Device key not registered ($e) — registering');
    } catch (e) {
      if (!isMissingDeviceKey(e)) {
        // e.g. a first launch with no network: try again later.
        throw DeviceKeyAuthException(
          _genericMessage,
          retryAt: _nextBackoff(),
          cause: e,
        );
      }
      _log.info('Saved device key is gone ($e) — registering a new one');
    }
    await registerAndConfirm();
    try {
      await initialize();
    } on DeviceNotRegisteredException catch (e) {
      // Confirmed but still refused: no second round this launch.
      throw DeviceKeyAuthException(_restartMessage, cause: e);
    } catch (e) {
      throw DeviceKeyAuthException(
        _genericMessage,
        retryAt: _nextBackoff(),
        cause: e,
      );
    }
    _failures = 0;
  }

  /// Registers a new device key and has the backend confirm it.
  Future<void> registerAndConfirm() async {
    final DeviceRegistration registration;
    try {
      registration = await register();
    } on DeviceNotSupportedException catch (e) {
      throw DeviceKeyAuthException(
        'On-device AI is not supported on this device.',
        cause: e,
      );
    } on DeviceRegistrationRejectedException catch (e) {
      throw DeviceKeyAuthException(_restartMessage, cause: e);
    } catch (e) {
      // Attestation / network failure inside the SDK.
      throw DeviceKeyAuthException(
        _genericMessage,
        retryAt: _nextBackoff(),
        cause: e,
      );
    }

    final result = await confirm(registration);
    _log.info(
      'Device key confirm: ${result.outcome.name}'
      '${result.code == null ? '' : ' code=${result.code}'}',
    );
    switch (result.outcome) {
      case DeviceKeyConfirmOutcome.confirmed:
        return;
      case DeviceKeyConfirmOutcome.invalid:
        throw DeviceKeyAuthException(_restartMessage, cause: result.code);
      case DeviceKeyConfirmOutcome.theStageRejected:
        throw DeviceKeyAuthException(_restartMessage, cause: result.code);
      case DeviceKeyConfirmOutcome.deviceLimit:
        throw DeviceKeyAuthException(
          _nonEmpty(result.message) ??
              'This account has reached its device limit for on-device AI.',
          retryAt: _now().add(result.retryAfter ?? _deviceLimitBackoff),
          cause: result.code,
        );
      case DeviceKeyConfirmOutcome.rateLimited:
        final backoff = _nextBackoff();
        final retryAfter = result.retryAfter;
        throw DeviceKeyAuthException(
          _genericMessage,
          retryAt: retryAfter == null
              ? backoff
              : _later(backoff, _now().add(retryAfter)),
          cause: result.code,
        );
      case DeviceKeyConfirmOutcome.auth:
      case DeviceKeyConfirmOutcome.unavailable:
      case DeviceKeyConfirmOutcome.network:
        throw DeviceKeyAuthException(
          _genericMessage,
          retryAt: _nextBackoff(),
          cause: result.code ?? result.outcome.name,
        );
    }
  }

  DateTime _nextBackoff() {
    final secs = math.min(
      _baseBackoff.inSeconds * math.pow(2, _failures).toInt(),
      _maxBackoff.inSeconds,
    );
    _failures = math.min(_failures + 1, 10);
    return _now().add(Duration(seconds: secs));
  }

  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  static String? _nonEmpty(String? s) =>
      s == null || s.trim().isEmpty ? null : s;

  /// POSTs [registration] to our backend through [dio] (the app's API
  /// client, so JWT auth and refresh apply).
  static Future<DeviceKeyConfirmResult> confirmWithBackend(
    Dio dio,
    DeviceRegistration registration,
  ) async {
    try {
      final response = await dio.post<Object?>(
        ApiEndpoints.theStageDeviceKeys,
        data: {
          'deviceId': registration.deviceId,
          'keyId': registration.keyId,
          'platform': registration.platform,
        },
      );
      return DeviceKeyConfirmResult.fromResponse(
        response.statusCode,
        response.data,
      );
    } on DioException catch (e) {
      final response = e.response;
      if (response == null) {
        return const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.network);
      }
      return DeviceKeyConfirmResult.fromResponse(
        response.statusCode,
        response.data,
      );
    }
  }
}
