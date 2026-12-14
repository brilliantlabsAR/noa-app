import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/widgets/line_reveal_text.dart';

/// A reusable cinematic typewriter text widget for encounter overlays.
///
/// Mimics the Genesis questionnaire bubble style:
/// - Fade in (300ms after 100ms delay)
/// - Typewriter pace (1 char per tick by default); each line fades in when
///   the pace reaches it ([LineRevealText]) and the bubble grows with it
/// - [onTypingComplete] waits for the last line's fade (or a longer
///   [holdAfterTyping]), so answers never show before the full text
/// - Stays visible after typing completes
///
/// When [text] changes, the widget resets and replays the animation.
///
/// **TTS sync:** Use [typingSyncDuration] with [PixelBubble.ttsStartDelay]
/// set to [ttsSyncStartDelay] so speech starts when typing starts and both
/// aim to finish together ([estimateTtsSyncWindow] is a coarse duration guess).
class EncounterCinematicText extends StatefulWidget {
  /// Delay before fade-in + fade-in duration — must match [ttsSyncStartDelay]
  /// when pairing with [PixelBubble] TTS.
  static const Duration ttsSyncStartDelay =
      InteractionConstants.bubbleTtsSyncStartDelay;

  /// Rough target for the typewriter-only phase so it ends near TTS playback
  /// end (English-ish pacing; safe clamps).
  static Duration estimateTtsSyncWindow(String text) {
    return InteractionConstants.estimateTtsSyncWindowForLength(
      text.trim().characters.length,
    );
  }

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;
  final VoidCallback? onTypingComplete;
  final VoidCallback? onCharTyped;

  /// Fired once after fade-in, when the bubble is about to type — use to sync Halo.
  final VoidCallback? onPresentationStart;

  /// How long to pause after the last character is typed before firing
  /// [onTypingComplete]. Gives the user time to read the full text.
  final Duration holdAfterTyping;

  /// When non-null and > zero, each character tick is stretched/shrunk so the
  /// full line finishes in about this window (after lead-in). Use
  /// [estimateTtsSyncWindow] with [PixelBubble.ttsStartDelay] =
  /// [ttsSyncStartDelay] for TTS alignment.
  final Duration? typingSyncDuration;

  const EncounterCinematicText({
    super.key,
    required this.text,
    this.style,
    this.textAlign = TextAlign.left,
    this.onTypingComplete,
    this.onCharTyped,
    this.onPresentationStart,
    this.holdAfterTyping = Duration.zero,
    this.typingSyncDuration,
  });

  @override
  State<EncounterCinematicText> createState() => _EncounterCinematicTextState();
}

class _EncounterCinematicTextState extends State<EncounterCinematicText> {
  int _charIndex = 0;
  double _opacity = 0.0;
  Timer? _typingTimer;
  String? _lastText;

  static const int _charsPerTick = 1;
  static const Duration _defaultTickDuration =
      InteractionConstants.bubbleTypingDefaultTick;
  static const Duration _fadeInDuration =
      InteractionConstants.bubbleTypingFadeIn;
  static const Duration _fadeInDelay =
      InteractionConstants.bubbleTypingFadeInDelay;

  @override
  void initState() {
    super.initState();
    _startAnimation(widget.text);
  }

  @override
  void didUpdateWidget(EncounterCinematicText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text) {
      _startAnimation(widget.text);
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    super.dispose();
  }

  Future<void> _startAnimation(String text) async {
    _typingTimer?.cancel();
    _lastText = text;

    setState(() {
      _charIndex = 0;
      _opacity = 0.0;
    });

    // Small delay before fade in
    await Future.delayed(_fadeInDelay);
    if (!mounted || _lastText != text) {
      return;
    }

    // Fade in
    setState(() => _opacity = 1.0);
    await Future.delayed(_fadeInDuration);
    if (!mounted || _lastText != text) {
      return;
    }

    widget.onPresentationStart?.call();

    // Start typewriter
    final characters = text.characters.toList();
    final sync = widget.typingSyncDuration;
    final Duration tickDuration;
    if (sync != null && sync > Duration.zero && characters.isNotEmpty) {
      final ms = (sync.inMilliseconds / characters.length).round().clamp(
        10,
        200,
      );
      tickDuration = Duration(milliseconds: ms);
    } else {
      tickDuration = _defaultTickDuration;
    }

    _typingTimer = Timer.periodic(tickDuration, (timer) {
      if (!mounted || _lastText != text) {
        timer.cancel();
        return;
      }

      final endIndex = (_charIndex + _charsPerTick).clamp(0, characters.length);
      setState(() {
        _charIndex = endIndex;
      });
      widget.onCharTyped?.call();

      if (_charIndex >= characters.length) {
        timer.cancel();
        // The last line may have been reached only now: let it finish
        // fading in before answers or the next step show below it. A
        // longer hold also gives the user time to read the full text.
        final hold = widget.holdAfterTyping > LineRevealText.defaultLineFade
            ? widget.holdAfterTyping
            : LineRevealText.defaultLineFade;
        _typingTimer = Timer(hold, () {
          if (mounted && _lastText == text) {
            widget.onTypingComplete?.call();
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // The typewriter still sets the pace (and the callbacks); each line
    // fades in when the typing reaches it instead of showing letter by
    // letter.
    return AnimatedOpacity(
      opacity: _opacity,
      duration: _opacity == 0.0 ? Duration.zero : _fadeInDuration,
      curve: Curves.easeOut,
      child: LineRevealText(
        text: widget.text,
        revealedChars: _charIndex,
        style: widget.style,
        textAlign: widget.textAlign,
      ),
    );
  }
}
