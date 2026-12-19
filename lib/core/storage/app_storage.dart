import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:mmkv/mmkv.dart';
import 'package:noa/core/storage/mmkv_crypt_key_store.dart';

final _log = Logger('AppStorage');

/// Centralized MMKV-backed local storage.
/// Usage:
/// ```dart
/// final storage = AppStorage.instance;
/// storage.setString('key', 'value');
/// final value = storage.getString('key');
/// ```
class AppStorage {
  static AppStorage? _instance;
  late final MMKV _mmkv;

  AppStorage._();

  /// Returns the singleton instance.
  ///
  /// Must call [init] before first access.
  static AppStorage get instance {
    if (_instance == null) {
      throw StateError(
        'AppStorage not initialized. Call AppStorage.init() first.',
      );
    }
    return _instance!;
  }

  /// Whether [init] has finished (false in widget tests).
  static bool get isReady => _instance != null;

  /// Initialize MMKV. Call once at app startup before runApp().
  /// Shared so concurrent callers (main + an early FCM push) await one init
  /// instead of both passing the null check and initializing MMKV twice.
  static Future<void>? _initFuture;

  static Future<void> init() {
    if (_instance != null) {
      return Future<void>.value();
    }
    return _initFuture ??= _init().catchError((Object e, StackTrace st) {
      // Let a later caller retry after a failed init.
      _initFuture = null;
      Error.throwWithStackTrace(e, st);
    });
  }

  static Future<void> _init() async {
    final rootDir = await MMKV.initialize();
    _log.info('MMKV initialized at: $rootDir');
    final storage = AppStorage._();
    storage._mmkv = await _openDefaultEncrypted();
    _instance = storage;
    storage._pruneStaleQueueBlobs();
    if (kDebugMode) {
      storage.logDebugStats(reason: 'init');
    }
  }

  /// MMKV's id for [MMKV.defaultMMKV] (its file name under the root dir).
  static const _defaultMmapId = 'mmkv.default';

  /// Small plaintext instance that records whether the default file is
  /// encrypted. Holds no user data.
  static const _metaMmapId = 'noa_storage_meta';
  static const _metaEncryptedKey = 'default_encrypted';

  /// Plaintext stand-in for one launch when the key store errors while the
  /// default file is encrypted. Wiped on every such use.
  static const _scratchMmapId = 'noa_storage_scratch';

  /// Opens the default instance encrypted.
  ///
  /// Builds before this kept it in plaintext: the first launch after the
  /// update encrypts that file in place ([MMKV.reKey]), so users keep their
  /// login and history. If the key store fails, the app still starts on the
  /// plaintext file and tries again next launch.
  static Future<MMKV> _openDefaultEncrypted() async {
    final keyStore = MmkvCryptKeyStore();
    String? key;
    var keyStoreFailed = false;
    try {
      key = await keyStore.read();
    } catch (e) {
      keyStoreFailed = true;
      _log.warning('MMKV key could not be read: $e');
    }

    final meta = MMKV(_metaMmapId);
    if (meta.decodeBool(_metaEncryptedKey)) {
      if (key != null) {
        return MMKV.defaultMMKV(cryptKey: key, aes256: true);
      }
      if (keyStoreFailed) {
        // The key store errored, which does not mean the key is gone: keep
        // the encrypted file for the next launch and run this one on an
        // empty scratch instance.
        _log.warning('MMKV key unreadable this launch — using scratch store');
        final scratch = MMKV(_scratchMmapId);
        scratch.clearAll();
        return scratch;
      }
      // Encrypted, but the key is gone (e.g. data moved to another device):
      // the file can never be read, so start empty.
      _log.warning('MMKV is encrypted but its key is missing — starting empty');
      MMKV.removeStorage(_defaultMmapId);
      meta.encodeBool(_metaEncryptedKey, false);
    }

    final mmkv = MMKV.defaultMMKV();
    if (keyStoreFailed) {
      return mmkv;
    }
    key ??= await keyStore.create();
    if (key == null) {
      return mmkv;
    }
    if (!mmkv.reKey(key, aes256: true)) {
      _log.warning('MMKV encryption failed — staying plaintext this launch');
      return mmkv;
    }
    meta.encodeBool(_metaEncryptedKey, true);
    _log.info('MMKV encrypted in place');
    return mmkv;
  }

  /// Drop legacy unused queue blobs if present (no writers in current app).
  void _pruneStaleQueueBlobs() {
    const stale = ['sync_queue_v3', 'api_request_queue'];
    var dropped = 0;
    for (final key in stale) {
      if (!_mmkv.containsKey(key)) {
        continue;
      }
      _mmkv.removeValue(key);
      dropped++;
    }
    if (dropped > 0) {
      _log.fine('MMKV pruned stale queue blobs count=$dropped');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // String
  // ─────────────────────────────────────────────────────────────────────────

  String? getString(String key) {
    return _decodeStringSafe(key);
  }

  String getStringOrDefault(String key, {required String fallback}) {
    return _decodeStringSafe(key) ?? fallback;
  }

  /// Decodes a string key; returns null (and drops the key) on corrupt blobs.
  String? _decodeStringSafe(String key) {
    try {
      return _mmkv.decodeString(key);
    } catch (e) {
      // Binary / truncated values throw FormatException inside mmkv → UTF-8.
      _log.warning('Corrupt MMKV string key="$key"; removing ($e)');
      try {
        _mmkv.removeValue(key);
      } catch (_) {}
      return null;
    }
  }

  Future<void> setString(String key, String value) async {
    _mmkv.encodeString(key, value);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Int
  // ─────────────────────────────────────────────────────────────────────────

  int? getInt(String key) {
    if (!_mmkv.containsKey(key)) {
      return null;
    }
    return _mmkv.decodeInt(key);
  }

  int getIntOrDefault(String key, {required int fallback}) {
    if (!_mmkv.containsKey(key)) {
      return fallback;
    }
    return _mmkv.decodeInt(key);
  }

  Future<void> setInt(String key, int value) async {
    _mmkv.encodeInt(key, value);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Bool
  // ─────────────────────────────────────────────────────────────────────────

  bool? getBool(String key) {
    if (!_mmkv.containsKey(key)) {
      return null;
    }
    return _mmkv.decodeBool(key);
  }

  bool getBoolOrDefault(String key, {required bool fallback}) {
    if (!_mmkv.containsKey(key)) {
      return fallback;
    }
    return _mmkv.decodeBool(key);
  }

  Future<void> setBool(String key, bool value) async {
    _mmkv.encodeBool(key, value);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Double
  // ─────────────────────────────────────────────────────────────────────────

  double? getDouble(String key) {
    if (!_mmkv.containsKey(key)) {
      return null;
    }
    return _mmkv.decodeDouble(key);
  }

  double getDoubleOrDefault(String key, {required double fallback}) {
    if (!_mmkv.containsKey(key)) {
      return fallback;
    }
    return _mmkv.decodeDouble(key);
  }

  Future<void> setDouble(String key, double value) async {
    _mmkv.encodeDouble(key, value);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // JSON helpers
  // ─────────────────────────────────────────────────────────────────────────

  /// Decode a JSON-encoded string into a Map.
  Map<String, dynamic>? getJson(String key) {
    final raw = getString(key);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return json.decode(raw) as Map<String, dynamic>;
    } catch (e) {
      _log.warning('Failed to decode JSON for key "$key": $e');
      return null;
    }
  }

  /// Encode a Map as JSON and store it.
  Future<void> setJson(String key, Map<String, dynamic> value) async {
    await setString(key, json.encode(value));
  }

  /// Decode a JSON-encoded string into a List.
  List<dynamic>? getJsonList(String key) {
    final raw = getString(key);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return json.decode(raw) as List<dynamic>;
    } catch (e) {
      _log.warning('Failed to decode JSON list for key "$key": $e');
      return null;
    }
  }

  /// Encode a List as JSON and store it.
  Future<void> setJsonList(String key, List<dynamic> value) async {
    await setString(key, json.encode(value));
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Key management
  // ─────────────────────────────────────────────────────────────────────────

  bool containsKey(String key) {
    return _mmkv.containsKey(key);
  }

  /// Remove a single key.
  Future<void> delete(String key) async {
    _mmkv.removeValue(key);
  }

  /// Remove multiple keys matching a prefix.
  Future<void> deleteByPrefix(String prefix) async {
    final allKeys = _mmkv.allKeys;
    for (final key in allKeys) {
      if (key.startsWith(prefix)) {
        _mmkv.removeValue(key);
      }
    }
  }

  /// Returns all stored keys.
  Set<String> getAllKeys() {
    return Set<String>.from(_mmkv.allKeys);
  }

  /// Debug-only footprint snapshot (key counts only — never decode values).
  ///
  /// Decoding every key with [MMKV.decodeString] throws [FormatException] on
  /// binary/truncated blobs and was reported to Crashlytics during init.
  void logDebugStats({String reason = ''}) {
    if (!kDebugMode) {
      return;
    }
    try {
      final keys = _mmkv.allKeys;
      var presenceKeys = 0;
      for (final key in keys) {
        if (key.startsWith('map_presence_')) {
          presenceKeys++;
        }
      }
      _log.fine(
        'MMKV stats reason=${reason.isEmpty ? '-' : reason} '
        'keys=${keys.length} presenceKeys=$presenceKeys',
      );
    } catch (e, st) {
      _log.warning('MMKV stats failed reason=$reason: $e', e, st);
    }
  }

  /// Remove all stored data.
  Future<void> deleteAll() async {
    _mmkv.clearAll();
    _log.info('All MMKV data cleared');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod provider
// ─────────────────────────────────────────────────────────────────────────────

final appStorageProvider = Provider<AppStorage>((ref) => AppStorage.instance);
