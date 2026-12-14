import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';

/// Shared portrait widget. Network loads need [cacheKey] (`avatarId@version`);
/// signed [url] is fetch-only. Shows [NoaAvatarLoader] while fetching;
/// embryo/asset only when there is no URL.
class NoaAvatar extends StatefulWidget {
  const NoaAvatar({
    super.key,
    this.url,
    this.cacheKey,
    this.bytes,
    this.assetPath,
    this.width,
    this.height,
    this.size,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.filterQuality = FilterQuality.none,
    this.clipBehavior = Clip.none,
    this.borderRadius,
    this.onTap,
    this.httpHeaders,
    this.fadeInDuration = const Duration(milliseconds: 180),
    this.errorChild,
    this.loadingChild,
  });

  /// Signed fetch URL.
  final String? url;

  /// Cache key (`avatarId@version`).
  final String? cacheKey;

  /// Preloaded bytes (e.g. Home disk / Halo).
  final Uint8List? bytes;

  /// Fallback asset when no [url]/[bytes].
  final String? assetPath;

  final double? width;
  final double? height;

  /// Square size (sets both width and height).
  final double? size;

  final BoxFit fit;
  final AlignmentGeometry alignment;
  final FilterQuality filterQuality;
  final Clip clipBehavior;
  final BorderRadius? borderRadius;
  final VoidCallback? onTap;
  final Map<String, String>? httpHeaders;
  final Duration fadeInDuration;

  /// Shown instead of the empty box when the image could not be loaded and
  /// there is no [assetPath].
  final Widget? errorChild;

  /// Shown instead of [NoaAvatarLoader] while fetching (e.g. the same
  /// person's previous picture). The fetched image then cross-fades in.
  final Widget? loadingChild;

  @override
  State<NoaAvatar> createState() => _NoaAvatarState();
}

enum _NoaAvatarLoadState { idle, loading, success, failure }

class _NoaAvatarState extends State<NoaAvatar> {
  _NoaAvatarLoadState _state = _NoaAvatarLoadState.idle;
  Uint8List? _bytes;
  String? _loadedKey;
  bool _fadeIn = false;

  double? get _width => widget.size ?? widget.width;
  double? get _height => widget.size ?? widget.height;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(NoaAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bytes != widget.bytes ||
        oldWidget.cacheKey != widget.cacheKey ||
        oldWidget.url != widget.url ||
        oldWidget.assetPath != widget.assetPath) {
      _resolve();
    }
  }

  void _resolve() {
    final direct = widget.bytes;
    if (direct != null && direct.isNotEmpty) {
      final key = widget.cacheKey?.trim();
      if (key != null && key.isNotEmpty) {
        NoaAvatarCache.prime(key, direct);
      }
      setState(() {
        _bytes = direct;
        _state = _NoaAvatarLoadState.success;
        _loadedKey = key;
        _fadeIn = false;
      });
      return;
    }

    final key = widget.cacheKey?.trim();
    final url = widget.url?.trim();
    if (key != null && key.isNotEmpty && url != null && url.isNotEmpty) {
      final cached = NoaAvatarCache.cachedBytes(key);
      if (cached != null && cached.isNotEmpty) {
        setState(() {
          _bytes = cached;
          _state = _NoaAvatarLoadState.success;
          _loadedKey = key;
          _fadeIn = false;
        });
        return;
      }

      setState(() {
        _bytes = null;
        _state = _NoaAvatarLoadState.loading;
        _loadedKey = key;
        _fadeIn = false;
      });
      _fetch(key, url);
      return;
    }

    // No url+cacheKey → asset / empty (don't show loader for missing URL).
    setState(() {
      _bytes = null;
      _state = _NoaAvatarLoadState.failure;
      _loadedKey = null;
      _fadeIn = false;
    });
  }

  Future<void> _fetch(String cacheKey, String url) async {
    final bytes = await NoaAvatarCache.load(
      cacheKey: cacheKey,
      url: url,
      httpHeaders: widget.httpHeaders,
    );
    if (!mounted || _loadedKey != cacheKey) {
      return;
    }
    if (bytes != null && bytes.isNotEmpty) {
      setState(() {
        _bytes = bytes;
        _state = _NoaAvatarLoadState.success;
        _fadeIn = true;
      });
      return;
    }
    setState(() {
      _bytes = null;
      _state = _NoaAvatarLoadState.failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    final bytes = _bytes;
    final hasImage = bytes != null && bytes.isNotEmpty;
    final loadingChild = widget.loadingChild;
    final crossFade =
        loadingChild != null && widget.fadeInDuration > Duration.zero;
    if (hasImage) {
      child = _buildMemoryImage(context, bytes);
      if (_fadeIn && widget.fadeInDuration > Duration.zero && !crossFade) {
        child = TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: widget.fadeInDuration,
          builder: (context, value, c) => Opacity(opacity: value, child: c),
          child: child,
        );
      }
    } else if (_hasNetworkTarget && _state == _NoaAvatarLoadState.loading) {
      child = loadingChild ?? NoaAvatarLoader(width: _width, height: _height);
    } else {
      child = _buildAssetOrEmpty();
    }

    if (crossFade) {
      child = AnimatedSwitcher(
        duration: widget.fadeInDuration,
        child: KeyedSubtree(
          key: ValueKey<String>(
            hasImage ? 'image:$_loadedKey' : 'state:${_state.name}',
          ),
          child: child,
        ),
      );
    }

    child = SizedBox(width: _width, height: _height, child: child);

    if (widget.borderRadius != null) {
      child = ClipRRect(
        borderRadius: widget.borderRadius!,
        clipBehavior: widget.clipBehavior == Clip.none
            ? Clip.antiAlias
            : widget.clipBehavior,
        child: child,
      );
    } else if (widget.clipBehavior != Clip.none) {
      child = ClipRect(clipBehavior: widget.clipBehavior, child: child);
    }

    final onTap = widget.onTap;
    if (onTap != null) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      );
    }

    return child;
  }

  bool get _hasNetworkTarget {
    final key = widget.cacheKey?.trim() ?? '';
    final url = widget.url?.trim() ?? '';
    return key.isNotEmpty && url.isNotEmpty;
  }

  Widget _buildMemoryImage(BuildContext context, Uint8List bytes) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Image.memory(
      bytes,
      width: _width,
      height: _height,
      fit: widget.fit,
      alignment: widget.alignment,
      filterQuality: widget.filterQuality,
      gaplessPlayback: true,
      cacheWidth: _physicalPixels(_width, dpr),
      cacheHeight: _physicalPixels(_height, dpr),
      errorBuilder: (_, _, _) => _buildAssetOrEmpty(),
    );
  }

  Widget _buildAssetOrEmpty() {
    final path = widget.assetPath?.trim();
    if (path != null && path.isNotEmpty) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      return Image.asset(
        path,
        width: _width,
        height: _height,
        // Decode at the drawn size (the embryo art is 2048 px). One side
        // only, so a non-square picture keeps its shape.
        cacheWidth: _physicalPixels(_width, dpr),
        cacheHeight: _width == null ? _physicalPixels(_height, dpr) : null,
        fit: widget.fit,
        alignment: widget.alignment,
        filterQuality: widget.filterQuality,
        errorBuilder: (_, _, _) => SizedBox(width: _width, height: _height),
      );
    }
    // Fetch failed: empty box (not embryo), or the caller's fallback.
    final errorChild = widget.errorChild;
    if (errorChild != null) {
      return errorChild;
    }
    return SizedBox(width: _width, height: _height);
  }
}

int? _physicalPixels(double? logicalSize, double devicePixelRatio) {
  if (logicalSize == null || !logicalSize.isFinite || logicalSize <= 0) {
    return null;
  }
  return (logicalSize * devicePixelRatio).ceil().clamp(1, 1024);
}
