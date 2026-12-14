import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_artwork.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';
import 'package:noa/widgets/components/base_button.dart';

/// Header, status line, message box and button row of the mini-app run popup.

class RunPopupHeader extends StatelessWidget {
  const RunPopupHeader({
    super.key,
    required this.program,
    required this.view,
    required this.startedAt,
    required this.onClose,
    this.heroTag,
  });

  final Program? program;
  final RunPopupView view;
  final DateTime? startedAt;
  final VoidCallback onClose;

  /// Shared with the Library card so the artwork flies into the popup.
  final Object? heroTag;

  static const double _artworkSize = 88;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
          child: Column(
            children: [
              RunPopupArtwork(
                program: program,
                size: _artworkSize,
                heroTag: heroTag,
                live:
                    view.phase == RunPopupPhase.preparing ||
                    view.phase == RunPopupPhase.running,
                succeeded: view.phase == RunPopupPhase.succeeded,
              ),
              const SizedBox(height: 10),
              Text(
                program?.name ?? 'Mini-app',
                style: AppTextStyles.emphasis(
                  context,
                  fontSize: 16,
                ).copyWith(color: ProgramTheme.textPrimary(context)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              RunPopupStatusLine(phase: view.phase, startedAt: startedAt),
            ],
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: Icon(
              Icons.close_rounded,
              color: ProgramTheme.textSecondary(context),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Getting ready…" / "Running · 0:04" / "Done" / "Couldn't finish" /
/// "Stopped". Only this line ticks, once a second, while the run is live.
class RunPopupStatusLine extends StatefulWidget {
  const RunPopupStatusLine({
    super.key,
    required this.phase,
    required this.startedAt,
  });

  final RunPopupPhase phase;
  final DateTime? startedAt;

  @override
  State<RunPopupStatusLine> createState() => _RunPopupStatusLineState();
}

class _RunPopupStatusLineState extends State<RunPopupStatusLine> {
  Timer? _ticker;

  bool get _live =>
      widget.phase == RunPopupPhase.preparing ||
      widget.phase == RunPopupPhase.running;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(RunPopupStatusLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  void _syncTicker() {
    if (_live && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    } else if (!_live) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _elapsed() {
    final startedAt = widget.startedAt;
    if (startedAt == null) {
      return '';
    }
    final secs = DateTime.now().difference(startedAt).inSeconds.clamp(0, 5999);
    final m = secs ~/ 60;
    final s = (secs % 60).toString().padLeft(2, '0');
    return ' · $m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (widget.phase) {
      RunPopupPhase.preparing => ('Getting ready…', ProgramTheme.fabPlay),
      RunPopupPhase.running => ('Running${_elapsed()}', ProgramTheme.fabPlay),
      RunPopupPhase.succeeded => ('Done', ProgramTheme.success),
      RunPopupPhase.failed => ("Couldn't finish", ProgramTheme.errorIcon),
      RunPopupPhase.stopped => ('Stopped', ProgramTheme.textSecondary(context)),
    };
    return AnimatedSwitcher(
      duration: 200.ms,
      child: Text(
        text,
        key: ValueKey(widget.phase),
        style: AppTextStyles.caption(
          context,
          fontSize: 12,
        ).copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class RunPopupMessage extends StatelessWidget {
  const RunPopupMessage({super.key, required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final accent = isError
        ? ProgramTheme.errorIcon
        : ProgramTheme.textSecondary(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.stop_circle_outlined,
            color: accent,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.primary(
                context,
                fontSize: 13,
              ).copyWith(color: ProgramTheme.textPrimary(context)),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 220.ms);
  }
}

class RunPopupFooter extends StatelessWidget {
  const RunPopupFooter({
    super.key,
    required this.phase,
    required this.onClose,
    required this.onStop,
    required this.onRunAgain,
    this.canRetry = true,
  });

  final RunPopupPhase phase;
  final VoidCallback onClose;
  final VoidCallback onStop;
  final VoidCallback onRunAgain;

  /// When false, a failed run shows only Close (Retry would fail again).
  final bool canRetry;

  static const double _buttonHeight = 48;

  @override
  Widget build(BuildContext context) {
    final Widget row = switch (phase) {
      // No run token exists until steps start, so Stop waits for them.
      RunPopupPhase.preparing || RunPopupPhase.running => BaseButton(
        key: const ValueKey('stop'),
        text: 'Stop',
        loading: phase == RunPopupPhase.preparing,
        onPressed: phase == RunPopupPhase.running ? onStop : null,
        primaryColor: ProgramTheme.error,
        width: double.infinity,
        height: _buttonHeight,
      ),
      RunPopupPhase.failed when !canRetry => BaseButton(
        key: const ValueKey('close-only'),
        text: 'Close',
        onPressed: onClose,
        primaryColor: Colors.grey,
        width: double.infinity,
        height: _buttonHeight,
      ),
      RunPopupPhase.succeeded ||
      RunPopupPhase.failed ||
      RunPopupPhase.stopped => Row(
        key: const ValueKey('done'),
        children: [
          Expanded(
            child: BaseButton(
              text: 'Close',
              onPressed: onClose,
              primaryColor: Colors.grey,
              width: double.infinity,
              height: _buttonHeight,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: BaseButton(
              text: phase == RunPopupPhase.failed ? 'Retry' : 'Run again',
              onPressed: onRunAgain,
              primaryColor: phase == RunPopupPhase.failed
                  ? ProgramTheme.fabPlay
                  : ProgramTheme.success,
              width: double.infinity,
              height: _buttonHeight,
            ),
          ),
        ],
      ),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
      ),
      child: AnimatedSwitcher(duration: 220.ms, child: row),
    );
  }
}
