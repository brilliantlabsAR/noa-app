import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/storage/secure_token_storage.dart';

final _log = Logger('MmkvCryptKeyStore');

/// The key that encrypts the app's MMKV file, kept in the iOS Keychain /
/// Android Keystore-backed storage (never in MMKV itself).
///
/// Device-only on iOS, so a backup restored to another phone can't open the
/// file; [AppStorage] then starts empty instead of reading garbage.
class MmkvCryptKeyStore {
  static const _keyName = 'mmkv_crypt_key';

  /// AES-256 takes a 32-byte key; [generate] returns 32 ASCII characters.
  static const keyLength = 32;

  /// How long to wait between reads while the iOS Keychain is locked.
  static const _lockedRetryDelay = Duration(seconds: 2);

  final FlutterSecureStorage _storage;

  // Same options as SecureTokenStorage: readable after first unlock, so a
  // background relaunch (Bluetooth restore, push) can open storage.
  MmkvCryptKeyStore()
    : _storage = const FlutterSecureStorage(
        aOptions: AndroidOptions(migrateOnAlgorithmChange: true),
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
      );

  /// The saved key, or null when none was saved yet.
  ///
  /// Before the first unlock after a reboot the iOS Keychain refuses reads
  /// (-25308); the MMKV file can't be read then either, so this waits until
  /// it can instead of treating the key as lost. Other errors are thrown.
  Future<String?> read() async {
    var waiting = false;
    while (true) {
      try {
        final key = await _storage.read(key: _keyName);
        if (waiting) {
          _log.info('Keychain unlocked — opening storage');
        }
        return key;
      } catch (e) {
        if (!SecureTokenStorage.isKeychainUnavailable(e)) {
          rethrow;
        }
        if (!waiting) {
          _log.info('Keychain locked (before first unlock) — waiting');
          waiting = true;
        }
        await Future<void>.delayed(_lockedRetryDelay);
      }
    }
  }

  /// Saves a new key and returns the one now stored, or null if saving
  /// failed. Reading it back means two isolates starting together end up
  /// using the same key.
  Future<String?> create() async {
    try {
      await _storage.write(key: _keyName, value: generate());
      final stored = await _storage.read(key: _keyName);
      if (stored == null || stored.length != keyLength) {
        _log.warning('MMKV key did not read back after saving');
        return null;
      }
      return stored;
    } catch (e) {
      _log.warning('Could not save the MMKV key: $e');
      return null;
    }
  }

  /// 32 URL-safe characters from 24 random bytes (192 bits).
  @visibleForTesting
  static String generate() {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return base64Url.encode(bytes);
  }
}
