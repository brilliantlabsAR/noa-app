import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/signed_url_expiry.dart';

final _log = Logger('RemoteNetworkImage');

// ─── LRU Cache ────────────────────────────────────────────────────────────────

/// Max entries kept in the in-process image byte cache.
///
/// Sized for map/leaderboard/miniapp portraits sharing one process cache.
const int _kMaxCacheEntries = 48;

/// Global LRU cache: URL → raw compressed bytes (NOT decoded pixels).
final _ImageLruCache _imageCache = _ImageLruCache(_kMaxCacheEntries);

/// Shared Dio for ad-hoc binary fetches (avatars / remote art). Sends a
/// User-Agent on every fetch: some image hosts (Wikimedia) answer 403
/// without one, including when a row re-downloads an evicted picture.
final Dio _imageDio = Dio(
  BaseOptions(
    responseType: ResponseType.bytes,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    headers: {'User-Agent': 'NoaApp (${Platform.operatingSystem})'},
  ),
);

/// Minimal LRU cache backed by [LinkedHashMap] insertion order, bounded by
/// entry count and total bytes (search pictures can be ~5 MB each).
final class _ImageLruCache {
  _ImageLruCache(this._maxEntries) : _map = LinkedHashMap<String, Uint8List>();

  final int _maxEntries;
  final LinkedHashMap<String, Uint8List> _map;

  /// Total compressed bytes kept; the oldest entries go past it.
  static const int maxTotalBytes = 24 * 1024 * 1024;

  /// A single file bigger than this is used once and not kept (search
  /// pictures are capped at 8 MB on download, so they always fit).
  static const int maxEntryBytes = 8 * 1024 * 1024;

  int _totalBytes = 0;

  Uint8List? get(String key) {
    final value = _map.remove(key);
    if (value == null) {
      return null;
    }
    // Re-insert to bump to MRU.
    _map[key] = value;
    return value;
  }

  void put(String key, Uint8List value) {
    invalidate(key);
    if (value.length > maxEntryBytes) {
      return;
    }
    while (_map.isNotEmpty &&
        (_map.length >= _maxEntries ||
            _totalBytes + value.length > maxTotalBytes)) {
      invalidate(_map.keys.first);
    }
    _map[key] = value;
    _totalBytes += value.length;
  }

  void invalidate(String key) {
    final removed = _map.remove(key);
    if (removed != null) {
      _totalBytes -= removed.length;
    }
  }

  void clear() {
    _map.clear();
    _totalBytes = 0;
  }

  int get length => _map.length;
}

int? _physicalPixels(double? logicalSize, double devicePixelRatio) {
  if (logicalSize == null || !logicalSize.isFinite || logicalSize <= 0) {
    return null;
  }
  return (logicalSize * devicePixelRatio).ceil().clamp(1, 1024);
}

/// Fetches and displays a remote image by HTTP/HTTPS URL.
///
/// Uses a process-wide compressed-byte LRU so map / leaderboard / home share
/// one fetch. Cache hits paint synchronously (no placeholder flash).
class RemoteNetworkImage extends ConsumerStatefulWidget {
  /// Clears the process-wide compressed-byte LRU (call on logout / user switch).
  static void clearCache() => _imageCache.clear();

  /// Seeds the LRU so a later [RemoteNetworkImage] paints instantly.
  static void primeCache(String url, Uint8List bytes) {
    final trimmed = url.trim();
    if (trimmed.isEmpty || bytes.isEmpty) {
      return;
    }
    _imageCache.put(imageCacheKey(trimmed), bytes);
  }

  /// Synchronous compressed-byte lookup (does not fetch).
  static Uint8List? cachedBytes(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return _imageCache.get(imageCacheKey(trimmed));
  }

  /// Compressed bytes for [url] from the LRU, else fetched and cached.
  /// Null for a non-http(s) URL or a failed fetch (logged host + path only).
  /// [userAgent]: some hosts (Wikimedia) answer 403 without one.
  /// [retryOnRefusal]: try once more after a 403 or a 429 (Wikimedia answers
  /// 429 for a thumbnail it has not made yet). [timeout]: give up after it.
  /// [maxBytes]: cancel a download (declared or received) larger than this.
  static Future<Uint8List?> fetchBytes(
    String url, {
    String? userAgent,
    bool retryOnRefusal = false,
    Duration? timeout,
    int? maxBytes,
  }) async {
    final trimmed = url.trim();
    final cached = cachedBytes(trimmed);
    if (cached != null) {
      return cached;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    Future<Response<List<int>>> get() async {
      // Cancel the request itself on timeout, so a slow 5 MB download does
      // not keep running (data, memory) after we gave up on it.
      final cancel = CancelToken();
      final timer = timeout == null
          ? null
          : Timer(timeout, () => cancel.cancel('timeout'));
      try {
        return await _imageDio.getUri<List<int>>(
          uri,
          cancelToken: cancel,
          onReceiveProgress: maxBytes == null
              ? null
              : (received, total) {
                  if (received > maxBytes || total > maxBytes) {
                    cancel.cancel('too large');
                  }
                },
          options: Options(
            responseType: ResponseType.bytes,
            maxRedirects: 3,
            headers: userAgent == null ? null : {'User-Agent': userAgent},
            validateStatus: (code) => code != null && code >= 200 && code < 300,
          ),
        );
      } finally {
        timer?.cancel();
      }
    }

    try {
      Response<List<int>> response;
      try {
        response = await get();
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (!retryOnRefusal || (status != 403 && status != 429)) {
          rethrow;
        }
        // A beat for the host to finish making the thumbnail.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        response = await get();
      }
      final data = response.data;
      if (data == null || data.isEmpty) {
        return null;
      }
      final bytes = data is Uint8List ? data : Uint8List.fromList(data);
      _imageCache.put(imageCacheKey(trimmed), bytes);
      return bytes;
    } catch (e) {
      final reason = e is DioException
          ? '${e.type.name} status=${e.response?.statusCode}'
          : e.runtimeType.toString();
      _log.warning('fetchBytes failed: ${uri.host}${uri.path} $reason');
      return null;
    }
  }

  const RemoteNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.contain,
    this.filterQuality = FilterQuality.none,
    this.fallback,
    this.placeholder,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.httpHeaders,
    this.gaplessPlayback = true,
  });

  final String? url;
  final BoxFit fit;
  final FilterQuality filterQuality;
  final Widget? fallback;
  final Widget? placeholder;
  final double? width;
  final double? height;
  final AlignmentGeometry alignment;
  final Map<String, String>? httpHeaders;

  /// When true, keep showing the previous image while a new URL loads.
  final bool gaplessPlayback;

  @override
  ConsumerState<RemoteNetworkImage> createState() => _RemoteNetworkImageState();
}

enum _LoadState { idle, loading, success, failure }

class _RemoteNetworkImageState extends ConsumerState<RemoteNetworkImage> {
  _LoadState _state = _LoadState.idle;
  Uint8List? _bytes;
  String? _loadedUrl;

  @override
  void initState() {
    super.initState();
    _startLoad(widget.url);
  }

  @override
  void didUpdateWidget(RemoteNetworkImage old) {
    super.didUpdateWidget(old);
    if (old.url == widget.url && old.httpHeaders == widget.httpHeaders) {
      return;
    }
    // Same NPC picture re-signed: keep what is on screen, no reload.
    final oldUrl = old.url;
    final newUrl = widget.url;
    if (old.httpHeaders == widget.httpHeaders &&
        oldUrl != null &&
        newUrl != null &&
        _state == _LoadState.success &&
        imageCacheKey(oldUrl) == imageCacheKey(newUrl)) {
      _loadedUrl = newUrl;
      return;
    }
    _startLoad(widget.url);
  }

  void _startLoad(String? url) {
    if (url == null || url.isEmpty) {
      setState(() {
        _bytes = null;
        _state = _LoadState.failure;
        _loadedUrl = url;
      });
      return;
    }

    final cached = _imageCache.get(imageCacheKey(url));
    if (cached != null) {
      setState(() {
        _bytes = cached;
        _state = _LoadState.success;
        _loadedUrl = url;
      });
      return;
    }

    setState(() {
      // Keep prior bytes visible when gapless to avoid embryo/blank flicker.
      if (!widget.gaplessPlayback) {
        _bytes = null;
      }
      _state = _LoadState.loading;
      _loadedUrl = url;
    });
    _fetch(url);
  }

  Future<void> _fetch(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      _log.warning('[AVATAR_IMG] bad url, showing fallback');
      _setFailure(url);
      return;
    }

    try {
      final response = await _imageDio.getUri<List<int>>(
        uri,
        options: Options(
          headers: widget.httpHeaders,
          responseType: ResponseType.bytes,
          validateStatus: (code) => code != null && code >= 200 && code < 300,
        ),
      );
      if (!mounted || _loadedUrl != url) {
        return;
      }

      final data = response.data;
      if (data != null && data.isNotEmpty) {
        final bytes = data is Uint8List ? data : Uint8List.fromList(data);
        _imageCache.put(imageCacheKey(url), bytes);
        setState(() {
          _bytes = bytes;
          _state = _LoadState.success;
        });
        return;
      }
      _log.warning(
        '[AVATAR_IMG] empty body, showing fallback: ${uri.host}${uri.path}',
      );
    } catch (e) {
      // Path only — signed URLs carry credentials in the query.
      final reason = e is DioException
          ? '${e.type.name} status=${e.response?.statusCode}'
          : e.runtimeType.toString();
      _log.warning(
        '[AVATAR_IMG] fetch failed, showing fallback: '
        '${uri.host}${uri.path} $reason',
      );
    }

    _setFailure(url);
  }

  void _setFailure(String url) {
    if (!mounted || _loadedUrl != url) {
      return;
    }
    setState(() {
      if (!widget.gaplessPlayback) {
        _bytes = null;
      }
      _state = _LoadState.failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Prefer showing bytes whenever we have them (gapless + cache hit).
    if (_bytes != null &&
        (_state == _LoadState.success ||
            (_state == _LoadState.loading && widget.gaplessPlayback))) {
      return _buildImage(context);
    }

    return switch (_state) {
      _LoadState.idle ||
      _LoadState.loading => widget.placeholder ?? const SizedBox.shrink(),
      _LoadState.failure => widget.fallback ?? const SizedBox.shrink(),
      _LoadState.success => _buildImage(context),
    };
  }

  Widget _buildImage(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return widget.fallback ?? const SizedBox.shrink();
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Image.memory(
      bytes,
      fit: widget.fit,
      filterQuality: widget.filterQuality,
      alignment: widget.alignment,
      width: widget.width,
      height: widget.height,
      gaplessPlayback: widget.gaplessPlayback,
      cacheWidth: _physicalPixels(widget.width, dpr),
      cacheHeight: _physicalPixels(widget.height, dpr),
      errorBuilder: (_, _, _) => widget.fallback ?? const SizedBox.shrink(),
    );
  }
}
