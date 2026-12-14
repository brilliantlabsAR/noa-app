import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/models/avatar_alignment.dart';
import 'package:noa/features/avatar/models/avatar_source.dart';
import 'package:noa/widgets/noa_avatar.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';
import 'package:noa/widgets/remote_network_image.dart';

// ─── Constants ────────────────────────────────────────────────────────────────

const double _kMinAvatarHeight = 80.0;
const int _kMaxCacheExtent = 1024;

// ─── Fallback enum ────────────────────────────────────────────────────────────

/// Determines what is rendered when [AvatarDisplay.source] is null.
enum AvatarFallbackBehavior {
  /// Show the default asset (embryo.png).
  asset,

  /// Show a small circular progress indicator.
  loader,

  /// Render nothing (zero-size box).
  none,
}

// ─── Widget ───────────────────────────────────────────────────────────────────

/// Pixel-sharp avatar renderer that supports CDN URLs, byte buffers, and assets.
class AvatarDisplay extends ConsumerWidget {
  const AvatarDisplay({
    super.key,
    this.assetPath = 'assets/images/embryo/stage_0.png',
    this.source,
    this.cacheKey,
    this.fallbackBehavior = AvatarFallbackBehavior.asset,
    this.heightFraction = 0.725,
    this.reservedTop = 72.0,
    this.reservedBottom = 88.0,
    this.alignment = AvatarAlignment.center,
    this.nativePxSize,
    this.snapToIntegerScale = true,
    this.bottomBaselinePadding = 16.0,
    this.ignorePointers = true,
    this.httpHeaders,
    this.maxBottomPosition,
    this.previousBytes,
  });

  /// Fallback asset path (default: embryo sprite).
  final String assetPath;

  /// Image source — URL, byte buffer, asset path, or legacy storage file.
  final AvatarSource? source;

  /// Cache key for [NoaAvatar] (`avatarId@version`).
  final String? cacheKey;

  /// Behaviour when [source] is null.
  final AvatarFallbackBehavior fallbackBehavior;

  /// Fraction of the usable vertical space to occupy.
  final double heightFraction;

  /// Vertical space (logical px) reserved above the avatar.
  final double reservedTop;

  /// Vertical space (logical px) reserved below the avatar.
  final double reservedBottom;

  /// How the avatar is aligned within its parent.
  final AvatarAlignment alignment;

  /// Native sprite size; used for integer-scale snapping.
  final Size? nativePxSize;

  /// When true and [nativePxSize] is set, height is snapped to an integer
  /// multiple of the native height for pixel-perfect rendering.
  final bool snapToIntegerScale;

  /// Extra padding applied below the image to keep the bottom baseline stable.
  final double bottomBaselinePadding;

  /// When true, the widget ignores pointer events so overlays can handle them.
  final bool ignorePointers;

  /// Optional HTTP headers for network loads.
  final Map<String, String>? httpHeaders;

  /// Optional cap on the avatar's bottom edge (only effective for [AvatarAlignment.top]).
  final double? maxBottomPosition;

  /// The same person's last shown picture. While a URL [source] loads it
  /// stays on screen instead of the loader, then the new one cross-fades in.
  final Uint8List? previousBytes;

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final drawHeight = _computeDrawHeight(media);

    Widget child = RepaintBoundary(
      child: Align(
        alignment: alignment.alignmentValue,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomBaselinePadding),
          child: _buildImage(ref, drawHeight, context),
        ),
      ),
    );

    if (ignorePointers) {
      child = IgnorePointer(child: child);
    }

    return child;
  }

  // ── Layout helpers ─────────────────────────────────────────────────────────

  double _computeDrawHeight(MediaQueryData media) {
    final usable =
        media.size.height -
        media.padding.top -
        media.padding.bottom -
        reservedTop -
        reservedBottom;
    // clamp(lo, hi) throws when hi < lo — a squeezed layout (keyboard up,
    // first frame at 0×0, split screen) can leave less than the minimum.
    final minHeight = math.min(_kMinAvatarHeight, math.max(usable, 0.0));
    final maxHeight = math.max(usable, minHeight);

    double desired = (usable * heightFraction).clamp(minHeight, maxHeight);

    // Clamp to maxBottomPosition when avatar is top-aligned.
    if (maxBottomPosition != null && alignment == AvatarAlignment.top) {
      final avatarTop = reservedTop + media.padding.top;
      final bottomCap = (maxBottomPosition! - avatarTop).clamp(
        minHeight,
        maxHeight,
      );
      if (desired > bottomCap) {
        desired = bottomCap;
      }
    }

    if (snapToIntegerScale && nativePxSize != null) {
      return _snapToIntegerScale(desired, nativePxSize!.height);
    }
    return desired;
  }

  static double _snapToIntegerScale(double desired, double nativeH) {
    if (nativeH <= 0) {
      return desired;
    }
    final scale = (desired / nativeH).floor().clamp(1, 32);
    return nativeH * scale;
  }

  static int? _cacheExtentFor(double logicalHeight, MediaQueryData media) {
    if (!logicalHeight.isFinite || logicalHeight <= 0) return null;
    return (logicalHeight * media.devicePixelRatio).ceil().clamp(
      1,
      _kMaxCacheExtent,
    );
  }

  // ── Image builders ─────────────────────────────────────────────────────────

  Widget _buildImage(WidgetRef ref, double height, BuildContext context) {
    final media = MediaQuery.of(context);
    final cacheH = _cacheExtentFor(height, media);

    if (source != null) {
      return source!.map(
        storageFile: (_) => _assetImage(assetPath, height),
        url: (s) => _urlImage(s.url, height, cacheH),
        bytes: (s) => _memoryImage(
          s.bytes,
          height,
          cacheH,
          fallback: _assetImage(assetPath, height),
        ),
        asset: (s) => _assetImage(s.assetPath, height),
      );
    }

    return switch (fallbackBehavior) {
      AvatarFallbackBehavior.asset => _assetImage(assetPath, height),
      AvatarFallbackBehavior.loader => _loader(height),
      AvatarFallbackBehavior.none => const SizedBox.shrink(),
    };
  }

  // ── Low-level builders ─────────────────────────────────────────────────────

  static Widget _assetImage(String path, double height) => Image.asset(
    path,
    height: height,
    fit: BoxFit.contain,
    isAntiAlias: false,
    filterQuality: FilterQuality.none,
    alignment: Alignment.bottomCenter,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );

  static Widget _memoryImage(
    Uint8List bytes,
    double height,
    int? cacheH, {
    required Widget fallback,
  }) => Image.memory(
    bytes,
    height: height,
    fit: BoxFit.contain,
    isAntiAlias: false,
    filterQuality: FilterQuality.none,
    alignment: Alignment.bottomCenter,
    cacheHeight: cacheH,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => fallback,
  );

  Widget _urlImage(String url, double height, int? cacheH) {
    final key = cacheKey?.trim() ?? '';
    final trimmedUrl = url.trim();
    if (trimmedUrl.isNotEmpty && key.isNotEmpty) {
      final previous = previousBytes;
      return NoaAvatar(
        url: trimmedUrl,
        cacheKey: key,
        height: height,
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
        httpHeaders: httpHeaders,
        loadingChild: previous != null && previous.isNotEmpty
            ? _memoryImage(
                previous,
                height,
                cacheH,
                fallback: SizedBox(height: height),
              )
            : null,
      );
    }

    // URL but no cacheKey: show loader, not embryo.
    if (trimmedUrl.isNotEmpty) {
      final Widget placeholder = switch (fallbackBehavior) {
        AvatarFallbackBehavior.loader => _loader(height),
        AvatarFallbackBehavior.asset => NoaAvatarLoader(height: height),
        AvatarFallbackBehavior.none => const SizedBox.shrink(),
      };
      return RemoteNetworkImage(
        url: trimmedUrl,
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        alignment: Alignment.bottomCenter,
        httpHeaders: httpHeaders,
        placeholder: placeholder,
        fallback: SizedBox(height: height),
      );
    }

    return switch (fallbackBehavior) {
      AvatarFallbackBehavior.asset => _assetImage(assetPath, height),
      AvatarFallbackBehavior.loader => _loader(height),
      AvatarFallbackBehavior.none => const SizedBox.shrink(),
    };
  }

  static Widget _loader(double height) => SizedBox(
    height: height,
    child: NoaAvatarLoader(height: height),
  );
}
