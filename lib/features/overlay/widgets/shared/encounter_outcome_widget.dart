import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/services/encounter_outcome_sound_service.dart';
import 'package:noa/widgets/encounter_cinematic_text.dart';
import 'package:noa/features/overlay/theme/overlay_theme.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_bubble.dart';

/// Victory/Defeat result widget shared by PvE and PvP.
///
/// Sequence:
///   1. Win/Lose badge springs in (600ms elastic bounce) — stays visible
///   2. Outcome sting (win.wav / lose.wav) on the active audio route
///   3. Badge holds 2s
///   4. [npcEndingLine], when given, types in a white PixelBubble, then
///      holds 2s to read
///   5. [onComplete] fires → [EncounterController.exitEncounter]
///
/// [npcEndingLine] is normally null: the badge, art and sound carry the
/// result. The controller sets it only for a match the answer clock ended.
class EncounterOutcomeWidget extends ConsumerStatefulWidget {
  final bool isVictory;

  /// Level result (PvP quiz draw): the "It's a tie" badge, loss sound.
  final bool isDraw;
  final String? npcEndingLine;

  /// No longer rendered here. Passed to [PlayerStatCardOverlay] via
  /// [postFightStatProvider] by [EncounterController.exitEncounter].
  // ignore: unused_field
  final String storyText;

  final VoidCallback? onComplete;
  final double headerBottom;

  const EncounterOutcomeWidget({
    super.key,
    required this.isVictory,
    this.isDraw = false,
    required this.storyText,
    required this.headerBottom,
    this.npcEndingLine,
    this.onComplete,
  });

  @override
  ConsumerState<EncounterOutcomeWidget> createState() =>
      _EncounterOutcomeWidgetState();
}

class _EncounterOutcomeWidgetState extends ConsumerState<EncounterOutcomeWidget>
    with SingleTickerProviderStateMixin {
  // ── Badge spring-in only — stays, never pops out ──────────────────────────
  late AnimationController _scaleInCtrl;
  late Animation<double> _scaleIn;

  Timer? _holdTimer;
  bool _showNpcLine = false;

  @override
  void initState() {
    super.initState();

    _scaleInCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _scaleIn = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _scaleInCtrl, curve: Curves.elasticOut));

    // Spring in → sting → hold 2s → NPC line (+ TTS) → read hold → exit
    _scaleInCtrl.forward().then((_) {
      unawaited(_onBadgeSettled());
    });
  }

  Future<void> _onBadgeSettled() async {
    if (!mounted) {
      return;
    }
    if (widget.isVictory && !widget.isDraw) {
      AppHaptics.success();
    } else {
      AppHaptics.miss();
    }
    // A draw plays the loss sting. The screen only moves on after it, so a
    // sting that never finishes (Halo or audio-session start stuck) must not
    // pin the outcome on screen: cap the wait.
    // On Halo the win/lose image goes out first: sent while the sting plays
    // it is skipped and then dropped when the outcome closes.
    try {
      await ref
          .read(encounterControllerProvider.notifier)
          .outcomeGlassesSettled
          .timeout(_glassesWaitCap);
    } catch (_) {
      // Slow or failed send: play the sting anyway.
    }
    // The header X can close the outcome while this widget is still fading
    // out; the close already stopped the sound, so do not start it now.
    final status = ref.read(encounterControllerProvider).status;
    if (!mounted ||
        (status != EncounterStatus.victory &&
            status != EncounterStatus.defeat)) {
      return;
    }
    try {
      await ref
          .read(encounterOutcomeSoundServiceProvider)
          .play(isVictory: widget.isVictory && !widget.isDraw)
          .timeout(_stingWaitCap);
    } catch (_) {
      // Timed out or failed: carry on without it.
    }
    if (!mounted) {
      return;
    }
    // The sting already held the badge on screen; a short beat is enough.
    _holdTimer = Timer(_holdAfterSting, _showNpcBubble);
  }

  void _showNpcBubble() {
    if (!mounted) {
      return;
    }
    if (widget.npcEndingLine?.trim().isNotEmpty == true) {
      setState(() => _showNpcLine = true);
      // Typing completion is handled by [_onNpcTypingComplete] below.
      return;
    }
    // No line under the badge: the badge, art and sound say it all.
    widget.onComplete?.call();
  }

  void _onNpcTypingComplete() {
    _holdTimer?.cancel();
    _holdTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        widget.onComplete?.call();
      }
    });
  }

  /// Pause after the sting before the screen moves on.
  static const _holdAfterSting = Duration(milliseconds: 500);

  /// Longest the outcome waits for its win/lose sting before moving on.
  static const _stingWaitCap = Duration(seconds: 6);

  /// Longest the sting waits for the outcome image to land on Halo.
  static const _glassesWaitCap = Duration(seconds: 5);

  @override
  void dispose() {
    _holdTimer?.cancel();
    _scaleInCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resultImage = widget.isDraw
        ? 'assets/images/pvc/itsatie.png'
        : widget.isVictory
        ? 'assets/images/pvc/youwin.png'
        : 'assets/images/pvc/youlose.png';

    // The scroll view starts under the header, so the close button keeps its
    // taps; it scrolls when the badge and line are taller than the screen.
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned(
            top: widget.headerBottom,
            left: 0,
            right: 0,
            bottom: 0,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 24),

                  // ── Badge (stays on screen throughout) ────────────────────
                  AnimatedBuilder(
                    animation: _scaleInCtrl,
                    builder: (context, child) =>
                        Transform.scale(scale: _scaleIn.value, child: child),
                    child: Image.asset(
                      resultImage,
                      width: 220,
                      height: 220,
                      fit: BoxFit.contain,
                      isAntiAlias: false,
                      filterQuality: FilterQuality.none,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),

                  // ── Timeout one-liner (below badge, badge stays) ──────────
                  if (_showNpcLine && widget.npcEndingLine != null) ...[
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: _NpcLineBubble(
                          text: widget.npcEndingLine!,
                          onTypingComplete: _onNpcTypingComplete,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// White PixelBubble with typewriter, under the badge.
class _NpcLineBubble extends StatelessWidget {
  const _NpcLineBubble({required this.text, this.onTypingComplete});

  final String text;
  final VoidCallback? onTypingComplete;

  @override
  Widget build(BuildContext context) {
    return PixelBubble(
      child: EncounterCinematicText(
        key: ValueKey('npc_ending_line_$text'),
        text: text,
        typingSyncDuration: EncounterCinematicText.estimateTtsSyncWindow(text),
        style: OverlayTheme.genesisBubble(
          context,
          isBlue: false,
        ).copyWith(fontSize: 11, height: 1.6),
        onTypingComplete: onTypingComplete,
      ),
    );
  }
}
