import 'dart:async';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:logging/logging.dart';
import 'package:noa/core/api/plain_dio.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/widgets/remote_network_image.dart';

part 'hatch_blast_player.dart';

/// Blast WebP over local/cached avatar (never embryo).
///
/// Plays through Skia's [ui.instantiateImageCodec], with a dart `image`
/// decoder fallback when iOS returns a single still frame.
///
/// The blast is drawn larger than the avatar ([_kBlastScale]) so its cloud
/// hides the avatar completely; the avatar only fades in under the blast
/// once the cloud starts breaking apart ([_kDissipateAt]).
///
/// - If [paintReady]: avatar appears as the blast dissipates, reveal when
///   the loop ends.
/// - If not ready (first hatch): replay blast until avatar pixels arrive.
/// - Soft timeout eventually reveals whatever we have (still no embryo).
class HatchBlastPhase extends StatefulWidget {
  const HatchBlastPhase({
    super.key,
    required this.size,
    required this.paintReady,
    required this.avatar,
    required this.onPrefetch,
    required this.onReveal,
    this.avatarUrl,
    this.loopUntilReady = true,
  });

  final double size;
  final bool paintReady;
  final Widget? avatar;
  final String? avatarUrl;
  final VoidCallback onPrefetch;
  final VoidCallback onReveal;

  /// When true, replay the blast until [paintReady] (first-time hatch).
  final bool loopUntilReady;

  @override
  State<HatchBlastPhase> createState() => _HatchBlastPhaseState();
}

/// Blast size relative to the avatar box. The cloud peaks at ~93% of the
/// WebP canvas, so 1.6× covers the whole avatar with margin.
const double _kBlastScale = 1.6;

/// Fraction of a blast loop after which the cloud breaks up (frame 17 of 23):
/// the avatar starts showing through from here.
const double _kDissipateAt = 0.7;

/// Avatar fade-in under the dissipating cloud (~ the last 7 frames).
const Duration _kAvatarThroughBlast = Duration(milliseconds: 300);

class _HatchBlastPhaseState extends State<HatchBlastPhase> {
  bool _revealed = false;
  bool _avatarShowing = false;
  int _blastGeneration = 0;
  int _loopCount = 0;

  // One extra loop (~2s) if pixels are still fetching — never 40s.
  static const _kMaxLoops = 2;

  bool get _locallyPaintReady {
    if (widget.paintReady) {
      return true;
    }
    final url = widget.avatarUrl?.trim();
    if (url == null || url.isEmpty) {
      return false;
    }
    return RemoteNetworkImage.cachedBytes(url) != null;
  }

  @override
  void initState() {
    super.initState();
    widget.onPrefetch();
    unawaited(_prefetchUrl());
  }

  @override
  void didUpdateWidget(covariant HatchBlastPhase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.paintReady && widget.paintReady) {
      setState(() {});
    }
  }

  Future<void> _prefetchUrl() async {
    final url = widget.avatarUrl?.trim();
    if (url == null || url.isEmpty) {
      return;
    }
    if (RemoteNetworkImage.cachedBytes(url) != null) {
      if (mounted) {
        setState(() {});
      }
      return;
    }
    try {
      final response = await plainDio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          validateStatus: (code) => code != null && code >= 200 && code < 300,
        ),
      );
      final data = response.data;
      if (data == null || data.isEmpty) {
        return;
      }
      final bytes = data is Uint8List ? data : Uint8List.fromList(data);
      RemoteNetworkImage.primeCache(url, bytes);
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      // Prefetch is best-effort; blast still ends via loop cap.
    }
  }

  /// This loop will end in the reveal (same rule as [_onBlastLoopDone]).
  bool get _isFinalLoop =>
      _locallyPaintReady || !widget.loopUntilReady || _loopCount >= _kMaxLoops;

  void _onBlastDissipating() {
    if (!mounted || _revealed || _avatarShowing || !_isFinalLoop) {
      return;
    }
    AppHaptics.celebrate();
    setState(() => _avatarShowing = true);
  }

  void _onBlastLoopDone() {
    if (!mounted || _revealed) {
      return;
    }
    if (_isFinalLoop) {
      _revealed = true;
      widget.onReveal();
      return;
    }

    _loopCount += 1;
    widget.onPrefetch();
    unawaited(_prefetchUrl());
    setState(() => _blastGeneration += 1);
  }

  @override
  Widget build(BuildContext context) {
    final showAvatar =
        widget.avatar != null && _locallyPaintReady && _avatarShowing;
    final blastSize = widget.size * _kBlastScale;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (showAvatar)
            TweenAnimationBuilder<double>(
              key: const ValueKey('blast-avatar-fade'),
              tween: Tween(begin: 0.0, end: 1.0),
              duration: _kAvatarThroughBlast,
              curve: Curves.easeOut,
              builder: (_, t, child) => Opacity(
                opacity: t,
                child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
              ),
              child: widget.avatar,
            ),
          // Larger than the avatar box without changing layout: the parent
          // positions this phase exactly like the avatar it reveals.
          OverflowBox(
            minWidth: blastSize,
            maxWidth: blastSize,
            minHeight: blastSize,
            maxHeight: blastSize,
            child: RepaintBoundary(
              child: _HatchBlastPlayer(
                size: blastSize,
                generation: _blastGeneration,
                onDissipating: _onBlastDissipating,
                onLoopComplete: _onBlastLoopDone,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
