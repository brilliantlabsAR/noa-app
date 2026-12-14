import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

enum NoaApiTarget { dev, prod }

class NoaEnvConstants {
  NoaEnvConstants._();

  /// Build flavour (`--flavor dev|prod`, or the Xcode scheme). Same bundle
  /// ID for both; pubspec `default-flavor` makes a plain build `dev`.
  static String get flavor => appFlavor ?? 'dev';

  /// `prod` for the `prod` flavour, `dev` otherwise (no flavour included). The
  /// server itself always comes from `.env`.
  static NoaApiTarget get apiTarget =>
      flavor == 'prod' ? NoaApiTarget.prod : NoaApiTarget.dev;

  /// Loads `.env`: the server URLs and Google sign-in client IDs. It is
  /// bundled into every build, so it holds public build config only.
  static Future<void> load() async {
    await dotenv.load(fileName: '.env');
  }

  /// The value of [key] in `.env`, else the older flavour-prefixed key
  /// ([devKey] / [prodKey]) for this build's flavour.
  static String _flavourEnv(String key, String devKey, String prodKey) {
    final value = dotenv.env[key];
    if (value != null && value.isNotEmpty) {
      return value;
    }
    return _requiredEnv(apiTarget == NoaApiTarget.prod ? prodKey : devKey);
  }

  /// Django REST API base URL for [apiTarget].
  static String get apiBaseUrl => _normalizeBaseUrl(
    _flavourEnv('API_BASE_URL', 'DEV_API_BASE_URL', 'PROD_API_BASE_URL'),
  );

  static String _normalizeBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw StateError('API base URL cannot be empty');
    }
    // Release builds reach the server only over TLS: the JWT, and the
    // realtime socket derived from this URL, must never go in clear.
    if (kReleaseMode && Uri.tryParse(trimmed)?.scheme != 'https') {
      throw StateError('API base URL must use https in release builds');
    }
    return trimmed.endsWith('/') ? trimmed : '$trimmed/';
  }

  static String _requiredEnv(String key) {
    final value = dotenv.env[key];
    if (value == null || value.isEmpty) {
      throw StateError('Missing required environment variable: $key');
    }
    return value;
  }

  static final String googleServerClientId = _requiredEnv(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  static final String googleiOSClientId = _requiredEnv('GOOGLE_IOS_CLIENT_ID');

  /// Public MiniApp Store share origin (`https://<host>/store/<programId>`).
  /// From `.env` (`MINIAPP_SHARE_BASE_URL`), not the Django API host.
  static String get miniappShareBaseUrl => _normalizeShareBaseUrl(
    _flavourEnv(
      'MINIAPP_SHARE_BASE_URL',
      'MINIAPP_SHARE_DEV_BASE_URL',
      'MINIAPP_SHARE_PROD_BASE_URL',
    ),
  );

  /// Host only (no scheme) for Associated Domains / App Links docs & config.
  static String get miniappShareHost {
    final uri = Uri.parse(miniappShareBaseUrl);
    if (uri.host.isEmpty) {
      throw StateError('MiniApp share base URL must include a host');
    }
    return uri.host;
  }

  static String _normalizeShareBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// TheStage public client id for device-key auth (iOS and Android). Public by design:
  /// it only names the app; each install's key is approved by our backend.
  static const String theStageClientId = 'client-3zyxdfkigo8nn0jl';

  /// TheStage API token for debug and Simulator builds only. Prefers the
  /// dev-only token passed with
  /// `--dart-define=THESTAGE_DEV_API_TOKEN=...`, then the shared
  /// `THESTAGE_API_TOKEN` (Android debug builds initialize with it).
  ///
  /// Not read from `.env`: `.env` is bundled into every build, release
  /// included. Behind [kDebugMode] so a release build never carries it even
  /// if the define is passed by mistake.
  static String get theStageDevApiToken {
    const dev = kDebugMode
        ? String.fromEnvironment('THESTAGE_DEV_API_TOKEN')
        : '';
    if (dev.isNotEmpty) {
      return dev;
    }
    return theStageApiToken;
  }

  /// TheStage API token (Android debug builds, and the iOS debug fallback).
  /// Passed with `--dart-define-from-file=secrets.android.json` on Android
  /// builds only, so it is not bundled into iOS builds the way `.env` is.
  /// Release and profile builds use device keys; behind [kDebugMode] so they
  /// never carry the token even if that file is passed by mistake.
  static String get theStageApiToken {
    const token = kDebugMode
        ? String.fromEnvironment('THESTAGE_API_TOKEN')
        : '';
    return token;
  }
}
