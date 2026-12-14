import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';

/// Pulsing radial-glow hero used across Halo setup, upload, and model prep.
class HaloSetupHeroIcon extends StatefulWidget {
  const HaloSetupHeroIcon({
    super.key,
    this.style = HaloSetupActivityStyle.working,
    this.complete = false,
    this.diameter = 64,
  });

  final HaloSetupActivityStyle style;
  final bool complete;
  final double diameter;

  @override
  State<HaloSetupHeroIcon> createState() => _HaloSetupHeroIconState();
}

class _HaloSetupHeroIconState extends State<HaloSetupHeroIcon>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;
  AnimationController? _rotateController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.94, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _ensureRotateController();
  }

  @override
  void didUpdateWidget(covariant HaloSetupHeroIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style ||
        oldWidget.complete != widget.complete) {
      _ensureRotateController();
    }
  }

  void _ensureRotateController() {
    final needsRotate =
        !widget.complete && widget.style == HaloSetupActivityStyle.upload;
    if (needsRotate && _rotateController == null) {
      _rotateController = AnimationController(
        duration: const Duration(seconds: 3),
        vsync: this,
      )..repeat();
    } else if (!needsRotate && _rotateController != null) {
      _rotateController!.dispose();
      _rotateController = null;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _rotateController?.dispose();
    super.dispose();
  }

  Color _accent() {
    if (widget.complete) {
      return Colors.green.shade600;
    }
    return AppColors.primary;
  }

  IconData _icon() {
    if (widget.complete) {
      return Icons.check_circle_rounded;
    }
    return switch (widget.style) {
      HaloSetupActivityStyle.upload => Icons.cloud_upload_rounded,
      HaloSetupActivityStyle.download => Icons.cloud_download_rounded,
      HaloSetupActivityStyle.working => Icons.memory_rounded,
      HaloSetupActivityStyle.voice => Icons.record_voice_over_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final iconSize = widget.diameter * 0.42;

    return AnimatedBuilder(
      animation: Listenable.merge([_pulseController, ?_rotateController]),
      builder: (context, child) {
        final glowSpread = widget.complete ? 0.0 : _pulse.value * 3;
        final iconChild = Icon(_icon(), size: iconSize, color: accent);

        return Transform.scale(
          scale: widget.complete ? 1.0 : _pulse.value,
          child: Container(
            width: widget.diameter,
            height: widget.diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  accent.withValues(alpha: widget.complete ? 0.28 : 0.32),
                  accent.withValues(alpha: 0.08),
                ],
              ),
              border: Border.all(
                color: accent.withValues(alpha: 0.55),
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 14,
                  spreadRadius: glowSpread,
                ),
              ],
            ),
            child: Center(
              child: _rotateController != null
                  ? RotationTransition(
                      turns: _rotateController!,
                      child: iconChild,
                    )
                  : iconChild,
            ),
          ),
        );
      },
    );
  }
}
