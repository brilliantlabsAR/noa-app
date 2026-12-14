import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/ai_models/providers/model_download_ring_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_progress.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Compact circular progress in [GlobalPageHeader] for on-device model
/// downloads: voice (everyone), then vision (Halo, after connect). Once
/// vision joins, the ring is two segments sized by model count and the
/// number is overall progress — the same one the AI Models screen shows.
/// When everything is done it shows a ✓ for a moment, then hides.
/// Tap shows a text status.
class ModelDownloadHeaderIndicator extends ConsumerStatefulWidget {
  const ModelDownloadHeaderIndicator({
    super.key,
    required this.allowVoicePhase,
  });

  /// False while Halo / the voice session is connected: the connect screen in
  /// Settings shows voice progress itself. Vision still shows.
  final bool allowVoicePhase;

  @override
  ConsumerState<ModelDownloadHeaderIndicator> createState() =>
      _ModelDownloadHeaderIndicatorState();
}

class _ModelDownloadHeaderIndicatorState
    extends ConsumerState<ModelDownloadHeaderIndicator> {
  static const Duration _checkFor = Duration(seconds: 2);

  /// Vision downloads one model after another; between two of them nothing
  /// is loading for a moment. Keep the ring up through that gap.
  static const Duration _visionGapGrace = Duration(seconds: 3);

  ModelDownloadRingPhase _lastShown = ModelDownloadRingPhase.none;
  Timer? _checkTimer;
  bool _showCheck = false;
  Timer? _visionGraceTimer;

  @override
  void dispose() {
    _checkTimer?.cancel();
    _visionGraceTimer?.cancel();
    super.dispose();
  }

  ModelDownloadRingPhase _visiblePhase(ModelPrefetchUiState ui) {
    final phase = ui.ringPhase;
    if (phase == ModelDownloadRingPhase.voice && !widget.allowVoicePhase) {
      return ModelDownloadRingPhase.none;
    }
    if (phase == ModelDownloadRingPhase.vision) {
      _visionGraceTimer?.cancel();
      _visionGraceTimer = null;
      return phase;
    }
    // Vision paused between two models: hold the ring briefly.
    if (phase == ModelDownloadRingPhase.none &&
        _lastShown == ModelDownloadRingPhase.vision &&
        !ui.visionDone) {
      _visionGraceTimer ??= Timer(_visionGapGrace, () {
        if (mounted) {
          setState(() {});
        }
      });
      if (_visionGraceTimer!.isActive) {
        return ModelDownloadRingPhase.vision;
      }
    }
    // Grace used up (or not needed): the next gap gets a fresh one.
    _visionGraceTimer = null;
    return phase;
  }

  /// A ring that was on screen went away because its phase finished (not
  /// because it was hidden for another reason): show ✓ for a moment. Voice
  /// handing over to vision is not an end, so no ✓ there.
  void _noteTransition(ModelPrefetchUiState ui, ModelDownloadRingPhase now) {
    final was = _lastShown;
    _lastShown = now;
    if (was == ModelDownloadRingPhase.none ||
        now != ModelDownloadRingPhase.none) {
      return;
    }
    final finished = switch (was) {
      ModelDownloadRingPhase.voice => ui.voiceDone,
      ModelDownloadRingPhase.vision => ui.visionDone,
      ModelDownloadRingPhase.none => false,
    };
    if (!finished) {
      return;
    }
    // Set during build on purpose: this frame already draws the ✓.
    _showCheck = true;
    _checkTimer?.cancel();
    _checkTimer = Timer(_checkFor, () {
      if (mounted) {
        setState(() => _showCheck = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(modelPrefetchUiProvider);
    final phase = _visiblePhase(ui);
    _noteTransition(ui, phase);

    final Widget content;
    if (_showCheck) {
      content = const _DoneCheck(key: ValueKey('done'));
    } else if (phase == ModelDownloadRingPhase.none) {
      content = const SizedBox.shrink(key: ValueKey('none'));
    } else {
      final detail = phase == ModelDownloadRingPhase.voice
          ? ui.voiceDetail
          : ui.visionDetail;
      final ring = ref.watch(modelDownloadRingProvider);
      content = Tooltip(
        key: ValueKey(phase),
        message: _statusMessage(phase, detail, ring.percent),
        triggerMode: TooltipTriggerMode.tap,
        preferBelow: true,
        child: _DownloadPillVisual(percent: ring.percent, split: ring.split),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: content,
    );
  }

  /// e.g. "Getting my voice ready: 45% — 120 MB left". [percent] is the
  /// ring's number; MB left counts the current phase only.
  String _statusMessage(
    ModelDownloadRingPhase phase,
    PrefetchProgressDetail detail,
    int percent,
  ) {
    final subject = phase == ModelDownloadRingPhase.voice
        ? 'Getting my voice ready: $percent%'
        : 'Voice ready · Getting my vision ready: $percent% overall';
    final remainingBytes = detail.totalBytes > 0
        ? detail.totalBytes - detail.downloadedBytes
        : 0;
    if (remainingBytes <= 0) {
      return subject;
    }
    final mbLeft = (remainingBytes / (1024 * 1024)).round();
    return '$subject — $mbLeft MB left';
  }
}

/// The pill's visuals: a ring around the percent. With vision in play the
/// ring is two segments — voice, then vision.
class _DownloadPillVisual extends StatelessWidget {
  const _DownloadPillVisual({required this.percent, required this.split});

  final int percent;
  final ConnectUiSplit split;

  static const Color _fillColor = Color(0xFF4eaef9);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: split.overall > 0
                ? CustomPaint(
                    painter: _SplitRingPainter(
                      split: split,
                      fillColor: _fillColor,
                      trackColor: Colors.white24,
                    ),
                  )
                : const CircularProgressIndicator(
                    strokeWidth: 3,
                    backgroundColor: Colors.white24,
                    valueColor: AlwaysStoppedAnimation<Color>(_fillColor),
                  ),
          ),
          Text(
            '$percent',
            style: SharedWidgetTheme.agentManagementSubtitle(context).copyWith(
              fontSize: 9,
              color: SharedWidgetTheme.agentAccentLight,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws [ConnectUiSplit] clockwise from 12 o'clock: the voice segment,
/// a small gap, then the vision segment. Voice alone is one full ring.
class _SplitRingPainter extends CustomPainter {
  const _SplitRingPainter({
    required this.split,
    required this.fillColor,
    required this.trackColor,
  });

  final ConnectUiSplit split;
  final Color fillColor;
  final Color trackColor;

  static const double _strokeWidth = 3;

  /// Space between the two segments, in radians.
  static const double _gap = 0.22;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      _strokeWidth / 2,
      _strokeWidth / 2,
      size.width - _strokeWidth,
      size.height - _strokeWidth,
    );
    const full = 2 * math.pi;
    const top = -math.pi / 2;
    if (!split.hasVision) {
      _segment(canvas, rect, top, full, split.voiceFill);
      return;
    }
    final voiceSweep = full * split.voiceShare;
    _segment(canvas, rect, top + _gap / 2, voiceSweep - _gap, split.voiceFill);
    _segment(
      canvas,
      rect,
      top + voiceSweep + _gap / 2,
      full - voiceSweep - _gap,
      split.visionFill,
    );
  }

  void _segment(
    Canvas canvas,
    Rect rect,
    double start,
    double sweep,
    double fill,
  ) {
    if (sweep <= 0) {
      return;
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    canvas.drawArc(rect, start, sweep, false, paint..color = trackColor);
    final done = sweep * fill.clamp(0.0, 1.0);
    if (done > 0) {
      canvas.drawArc(rect, start, done, false, paint..color = fillColor);
    }
  }

  @override
  bool shouldRepaint(_SplitRingPainter old) {
    return old.split.voiceShare != split.voiceShare ||
        old.split.voiceFill != split.voiceFill ||
        old.split.visionFill != split.visionFill ||
        old.fillColor != fillColor ||
        old.trackColor != trackColor;
  }
}

/// Full ring with a check: the phase just finished.
class _DoneCheck extends StatelessWidget {
  const _DoneCheck({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Download finished',
      child: const SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                value: 1,
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.success),
              ),
            ),
            Icon(Icons.check_rounded, size: 18, color: AppColors.success),
          ],
        ),
      ),
    );
  }
}
