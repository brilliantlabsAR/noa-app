import 'dart:collection';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:logging/logging.dart';

/// Process-wide avatar byte cache (memory LRU + disk).
///
/// Keys are `avatarId@version` (not signed URLs — those rotate hourly).
/// Same-key [load]s share one in-flight future.
abstract final class NoaAvatarCache {
  static final _log = Logger('NoaAvatarCache');

  /// Memory budget for the encoded bytes (not decoded bitmaps). Measured in
  /// bytes, not entries: a full-size avatar is ~4.5 MB, a map face ~20 KB,
  /// so an entry count alone let a few dozen full images hold hundreds of MB.
  static const int _kMaxLruBytes = 32 * 1024 * 1024;

  /// Bounds the index when every entry is a tiny map face.
  static const int _kMaxLruEntries = 512;

  /// One file larger than this stays on disk only, so it can't push out
  /// everything else.
  static const int _kMaxLruEntryBytes = 8 * 1024 * 1024;

  /// Map faces alone can be a few hundred files; with profile pictures and
  /// posts on top, 200 made the disk cache throw faces away and download
  /// them again. Counted in files, not bytes, so kept modest: a few of
  /// them are full-size pictures.
  static const int _kMaxDiskObjects = 400;

  static const String _kCacheManagerKey = 'noaAvatarCacheV1';

  /// Files made from cached pictures (resized map faces, ~50–100 KB each)
  /// live in their own small cache, so they never push originals out.
  static const int _kMaxDerivedObjects = 600;
  static const String _kDerivedCacheManagerKey = 'noaAvatarDerivedV1';

  static final _ImageLruCache _lru = _ImageLruCache(
    maxBytes: _kMaxLruBytes,
    maxEntries: _kMaxLruEntries,
    maxEntryBytes: _kMaxLruEntryBytes,
  );

  /// Coalesces concurrent loads for the same key.
  static final Map<String, Future<Uint8List?>> _inflight =
      <String, Future<Uint8List?>>{};

  static final Dio _dio = Dio(
    BaseOptions(
      responseType: ResponseType.bytes,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  // Invalidation is avatarVersion bump, not TTL.
  static final CacheManager _disk = CacheManager(
    Config(
      _kCacheManagerKey,
      stalePeriod: const Duration(days: 365),
      maxNrOfCacheObjects: _kMaxDiskObjects,
    ),
  );

  static final CacheManager _derivedDisk = CacheManager(
    Config(
      _kDerivedCacheManagerKey,
      stalePeriod: const Duration(days: 60),
      maxNrOfCacheObjects: _kMaxDerivedObjects,
    ),
  );

  /// Memory hit only (no I/O).
  static Uint8List? cachedBytes(String cacheKey) {
    final key = cacheKey.trim();
    if (key.isEmpty) {
      return null;
    }
    return _lru.get(key);
  }

  /// Seed memory for a sync paint on next frame.
  static void prime(String cacheKey, Uint8List bytes) {
    final key = cacheKey.trim();
    if (key.isEmpty || bytes.isEmpty) {
      return;
    }
    _lru.put(key, bytes);
  }

  /// Memory → disk → network. Stored under [cacheKey], not [url].
  static Future<Uint8List?> load({
    required String cacheKey,
    required String url,
    Map<String, String>? httpHeaders,
  }) async {
    final key = cacheKey.trim();
    final fetchUrl = url.trim();
    if (key.isEmpty || fetchUrl.isEmpty) {
      return null;
    }

    final mem = _lru.get(key);
    if (mem != null && mem.isNotEmpty) {
      return mem;
    }

    final pending = _inflight[key];
    if (pending != null) {
      return pending;
    }

    final future = _loadMiss(
      key: key,
      fetchUrl: fetchUrl,
      httpHeaders: httpHeaders,
    );
    _inflight[key] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(key);
    }
  }

  static Future<Uint8List?> _loadMiss({
    required String key,
    required String fetchUrl,
    Map<String, String>? httpHeaders,
  }) async {
    try {
      final fileInfo = await _disk.getFileFromCache(key);
      if (fileInfo != null && await fileInfo.file.exists()) {
        final diskBytes = await fileInfo.file.readAsBytes();
        if (diskBytes.isNotEmpty) {
          final bytes = Uint8List.fromList(diskBytes);
          _lru.put(key, bytes);
          return bytes;
        }
      }
    } catch (_) {}

    final uri = Uri.tryParse(fetchUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      _log.info('[AVATAR_LOAD] $key: not a web address');
      return null;
    }

    try {
      final response = await _dio.getUri<List<int>>(
        uri,
        options: Options(
          headers: httpHeaders,
          responseType: ResponseType.bytes,
          validateStatus: (code) => code != null && code >= 200 && code < 300,
        ),
      );
      final data = response.data;
      if (data == null || data.isEmpty) {
        _log.info('[AVATAR_LOAD] $key: empty body (${response.statusCode})');
        return null;
      }
      final bytes = data is Uint8List ? data : Uint8List.fromList(data);
      _lru.put(key, bytes);
      try {
        await _disk.putFile(key, bytes, fileExtension: 'png');
      } catch (_) {}
      return bytes;
    } on DioException catch (e) {
      // Why a face never arrived. The key only: the URL is signed.
      _log.info(
        '[AVATAR_LOAD] $key: ${e.type.name} '
        'status=${e.response?.statusCode} host=${uri.host}',
      );
      return null;
    } catch (e) {
      _log.info('[AVATAR_LOAD] $key: ${e.runtimeType}');
      return null;
    }
  }

  /// A file made from a cached picture (a resized map face, say), read from
  /// disk under its own [key]. No memory copy (its owner keeps one) and no
  /// download: null when it was never saved.
  static Future<Uint8List?> readDerived(String key) async {
    final k = key.trim();
    if (k.isEmpty) {
      return null;
    }
    try {
      final fileInfo = await _derivedDisk.getFileFromCache(k);
      if (fileInfo == null || !await fileInfo.file.exists()) {
        return null;
      }
      final bytes = await fileInfo.file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  /// Saves [bytes] made from a cached picture under its own [key] (see
  /// [readDerived]), on disk only.
  static Future<void> saveDerived(String key, Uint8List bytes) async {
    final k = key.trim();
    if (k.isEmpty || bytes.isEmpty) {
      return;
    }
    try {
      await _derivedDisk.putFile(k, bytes, fileExtension: 'png');
    } catch (_) {}
  }

  /// Puts the picture saved under [cacheKey] into memory from disk, never
  /// from the network, so a later [cachedBytes] (a profile card opening on
  /// the map's picture) paints at once. Used when the map drew its face
  /// from a [readDerived] file and so never read the original.
  static Future<void> warmFromDisk(String cacheKey) async {
    final key = cacheKey.trim();
    if (key.isEmpty || _lru.get(key) != null) {
      return;
    }
    try {
      final fileInfo = await _disk.getFileFromCache(key);
      if (fileInfo == null || !await fileInfo.file.exists()) {
        return;
      }
      final bytes = await fileInfo.file.readAsBytes();
      if (bytes.isNotEmpty) {
        _lru.put(key, bytes);
      }
    } catch (_) {}
  }

  static Future<void> clear() async {
    _inflight.clear();
    _lru.clear();
    try {
      await _disk.emptyCache();
    } catch (_) {}
    try {
      await _derivedDisk.emptyCache();
    } catch (_) {}
  }

  static void invalidate(String cacheKey) {
    final key = cacheKey.trim();
    if (key.isEmpty) {
      return;
    }
    _inflight.remove(key);
    _lru.invalidate(key);
    try {
      _disk.removeFile(key);
    } catch (_) {}
  }
}

/// Least-recently-used first, bounded by total bytes and by entry count.
final class _ImageLruCache {
  _ImageLruCache({
    required int maxBytes,
    required int maxEntries,
    required int maxEntryBytes,
  }) : _maxBytes = maxBytes,
       _maxEntries = maxEntries,
       _maxEntryBytes = maxEntryBytes,
       _map = LinkedHashMap<String, Uint8List>();

  final int _maxBytes;
  final int _maxEntries;
  final int _maxEntryBytes;
  final LinkedHashMap<String, Uint8List> _map;
  int _bytes = 0;

  Uint8List? get(String key) {
    final value = _map.remove(key);
    if (value == null) {
      return null;
    }
    _map[key] = value;
    return value;
  }

  void put(String key, Uint8List value) {
    _remove(key);
    if (value.lengthInBytes > _maxEntryBytes) {
      return;
    }
    while (_map.isNotEmpty &&
        (_map.length >= _maxEntries ||
            _bytes + value.lengthInBytes > _maxBytes)) {
      _remove(_map.keys.first);
    }
    _map[key] = value;
    _bytes += value.lengthInBytes;
  }

  void invalidate(String key) => _remove(key);

  void clear() {
    _map.clear();
    _bytes = 0;
  }

  void _remove(String key) {
    final old = _map.remove(key);
    if (old != null) {
      _bytes -= old.lengthInBytes;
    }
  }
}
