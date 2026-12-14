import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Loader shown while a URL is fetching (not embryo art).
class NoaAvatarLoader extends StatelessWidget {
  const NoaAvatarLoader({super.key, this.width, this.height});

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final w = width;
    final h = height;
    final minSide = switch ((w, h)) {
      (final double a?, final double b?) => a < b ? a : b,
      (final double a?, null) => a,
      (null, final double b?) => b,
      _ => 48.0,
    };

    final spinnerSize = (minSide * 0.4).clamp(10.0, 36.0);
    final stroke = spinnerSize <= 14 ? 1.5 : 2.0;

    return SizedBox(
      width: w,
      height: h,
      child: ColoredBox(
        color: AppColors.primary.withValues(alpha: 0.1),
        child: Center(
          child: SizedBox(
            width: spinnerSize,
            height: spinnerSize,
            child: CircularProgressIndicator(
              strokeWidth: stroke,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

/// [NoaAvatarLoader] that stays empty for [delay] first, so a load that ends
/// quickly (the usual launch, bytes read from disk) never flashes the box.
class DelayedNoaAvatarLoader extends StatefulWidget {
  const DelayedNoaAvatarLoader({
    super.key,
    this.width,
    this.height,
    this.delay = const Duration(seconds: 1),
  });

  final double? width;
  final double? height;
  final Duration delay;

  @override
  State<DelayedNoaAvatarLoader> createState() => _DelayedNoaAvatarLoaderState();
}

class _DelayedNoaAvatarLoaderState extends State<DelayedNoaAvatarLoader> {
  Timer? _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) {
        setState(() => _show = true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: _show
            ? NoaAvatarLoader(width: widget.width, height: widget.height)
            : const SizedBox.shrink(),
      ),
    );
  }
}
