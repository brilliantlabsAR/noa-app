import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';

final _log = Logger('SecureTokenStorage');

/// Encrypted token storage for JWT + refresh tokens.
///
/// Uses iOS Keychain / Android Keystore under the hood.
/// Only stores sensitive authentication credentials — all other
/// app preferences use [AppStorage] (MMKV).
class SecureTokenStorage {
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _userIdKey = 'user_id';
  static const _tokenExpiresAtKey = 'token_expires_at';
  static const _realtimeApiKeyKey = 'realtime_api_key';

  final FlutterSecureStorage _storage;

  /// iOS `errSecInteractionNotAllowed` (-25308): the Keychain cannot be read
  /// yet — e.g. a background relaunch (Bluetooth restore, push) before the
  /// first unlock after a reboot. Tokens are still there; never treat this as
  /// "logged out".
  static bool isKeychainUnavailable(Object error) =>
      error is PlatformException && error.toString().contains('-25308');

  /// Logs whether data saved by an older plugin version can still be read.
  ///
  /// Read-only, Android only (other platforms report `unsupportedPlatform`).
  /// Call once at start-up, before the first read: the plugin runs calls in
  /// order, so the check sees the store before a read could reset it.
  static Future<void> logUpgradeStatus() async {
    try {
      final status = await SecureTokenStorage()._storage.checkUpgradeStatus();
      if (status.hasDataLoss) {
        _log.warning('Secure storage upgrade check: $status');
      } else {
        _log.info('Secure storage upgrade check: $status');
      }
    } catch (e) {
      _log.warning('Secure storage upgrade check failed: $e');
    }
  }

  SecureTokenStorage()
    : _storage = const FlutterSecureStorage(
        // Custom ciphers (RSA-OAEP + AES-GCM). No migrateWithBackup: v11 has
        // nothing left to migrate for us, and with it the plugin never writes
        // its cipher markers, so checkUpgradeStatus reports false data loss.
        aOptions: AndroidOptions(migrateOnAlgorithmChange: true),
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
      );

  // ─────────────────────────────────────────────────────────────────────────
  // Write
  // ─────────────────────────────────────────────────────────────────────────

  /// Save both tokens after a successful login or token refresh.
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? expiresAt,
  }) async {
    await Future.wait([
      _storage.write(key: _accessTokenKey, value: accessToken),
      _storage.write(key: _refreshTokenKey, value: refreshToken),
      if (expiresAt != null)
        _storage.write(
          key: _tokenExpiresAtKey,
          value: expiresAt.toUtc().millisecondsSinceEpoch.toString(),
        ),
    ]);
    _log.info('Tokens saved securely');
  }

  /// Save the authenticated user's ID.
  Future<void> saveUserId(String userId) async {
    await _storage.write(key: _userIdKey, value: userId);
  }

  /// Optional BYOK OpenAI / Gemini key for realtime voice (never logged).
  Future<void> saveRealtimeApiKey(String apiKey) async {
    await _storage.write(key: _realtimeApiKeyKey, value: apiKey);
  }

  Future<String?> getRealtimeApiKey() async {
    return _storage.read(key: _realtimeApiKeyKey);
  }

  Future<void> clearRealtimeApiKey() async {
    await _storage.delete(key: _realtimeApiKeyKey);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Read
  // ─────────────────────────────────────────────────────────────────────────

  Future<String?> getAccessToken() async {
    return await _storage.read(key: _accessTokenKey);
  }

  Future<String?> getRefreshToken() async {
    return await _storage.read(key: _refreshTokenKey);
  }

  Future<String?> getUserId() async {
    return await _storage.read(key: _userIdKey);
  }

  Future<DateTime?> getTokenExpiresAt() async {
    final raw = await _storage.read(key: _tokenExpiresAtKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final ms = int.parse(raw);
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Session checks
  // ─────────────────────────────────────────────────────────────────────────

  /// True when a refresh token is stored (user was logged in).
  ///
  /// This is the only gate for cold-start "is logged in". Access token expiry
  /// is handled by [AuthInterceptor] on 401.
  Future<bool> hasSession() async {
    final refresh = await getRefreshToken();
    return refresh != null && refresh.isNotEmpty;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Clear
  // ─────────────────────────────────────────────────────────────────────────

  /// Clear all tokens (logout).
  Future<void> clearTokens() async {
    await Future.wait([
      _storage.delete(key: _accessTokenKey),
      _storage.delete(key: _refreshTokenKey),
      _storage.delete(key: _tokenExpiresAtKey),
      _storage.delete(key: _userIdKey),
      _storage.delete(key: _realtimeApiKeyKey),
    ]);
    _log.info('All secure tokens cleared');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod provider
// ─────────────────────────────────────────────────────────────────────────────

final secureTokenStorageProvider = Provider<SecureTokenStorage>(
  (ref) => SecureTokenStorage(),
);
