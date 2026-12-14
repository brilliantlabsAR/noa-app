import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';
import 'package:noa/features/chat/widgets/floating_chat_bubble.dart';
import 'package:noa/widgets/encounter_cinematic_text.dart';
import 'package:noa/widgets/line_reveal_text.dart';

/// Agent reply bubble with Genesis / Encounter-style typewriter reveal.
///
/// During lk.chat streaming the target text grows; revealed length catches up
/// without resetting the animation. When [isStreaming] becomes false the
/// remainder is typed out, then held.
class AgentCinematicReplyBubble extends StatefulWidget {
  const AgentCinematicReplyBubble({
    super.key,
    required this.messageId,
    required this.content,
    required this.isStreaming,
    required this.fontSize,
    this.initialRevealedChars = 0,
    this.onRevealProgress,
  });

  final String messageId;
  final String content;
  final bool isStreaming;
  final double fontSize;
  final int initialRevealedChars;
  final ValueChanged<int>? onRevealProgress;

  @override
  State<AgentCinematicReplyBubble> createState() =>
      _AgentCinematicReplyBubbleState();
}

class _AgentCinematicReplyBubbleState extends State<AgentCinematicReplyBubble> {
  String _target = '';
  String _revealed = '';
  int _charIndex = 0;

  // Grapheme list of [_target], rebuilt only when the target string changes
  // instead of on every typewriter tick.
  String? _targetCharsSource;
  List<String> _targetCharsCache = const [];

  List<String> _targetChars() {
    if (!identical(_targetCharsSource, _target)) {
      _targetCharsSource = _target;
      _targetCharsCache = _target.characters.toList();
    }
    return _targetCharsCache;
  }

  double _opacity = 0.0;
  Timer? _typingTimer;
  String? _activeMessageId;

  /// Characters already revealed before this bubble was rebuilt: shown at
  /// once instead of fading in a second time.
  int _resumedChars = 0;

  static const Duration _fadeInDelay = Duration(milliseconds: 100);
  static const Duration _fadeInDuration = Duration(milliseconds: 300);
  static const Duration _defaultTick = Duration(milliseconds: 55);

  @override
  void initState() {
    super.initState();
    _syncContent(reset: true);
  }

  @override
  void didUpdateWidget(AgentCinematicReplyBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.messageId != oldWidget.messageId) {
      _syncContent(reset: true);
      return;
    }
    if (widget.content != oldWidget.content ||
        widget.isStreaming != oldWidget.isStreaming) {
      _syncContent(reset: false);
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    super.dispose();
  }

  void _syncContent({required bool reset}) {
    _typingTimer?.cancel();
    _activeMessageId = widget.messageId;
    _target = widget.content;

    if (reset) {
      final resumeChars = widget.initialRevealedChars.clamp(
        0,
        widget.content.characters.length,
      );
      _resumedChars = resumeChars;
      if (resumeChars > 0) {
        _charIndex = resumeChars;
        _revealed = widget.content.characters
            .toList()
            .sublist(0, resumeChars)
            .join();
        _opacity = 1.0;
        _ensureTyping();
        return;
      }
      _revealed = '';
      _charIndex = 0;
      _opacity = 0.0;
      unawaited(_beginReveal());
      return;
    }

    if (_target.length < _charIndex) {
      _charIndex = _target.characters.length;
      _revealed = _target;
    }

    if (_charIndex >= _target.characters.length && !widget.isStreaming) {
      _finishReveal();
      return;
    }

    _ensureTyping();
  }

  Future<void> _beginReveal() async {
    if (_target.trim().isEmpty) {
      return;
    }

    await Future<void>.delayed(_fadeInDelay);
    if (!mounted || _activeMessageId != widget.messageId) {
      return;
    }

    setState(() => _opacity = 1.0);
    await Future<void>.delayed(_fadeInDuration);
    if (!mounted || _activeMessageId != widget.messageId) {
      return;
    }

    _ensureTyping();
  }

  void _ensureTyping() {
    if (_typingTimer != null) {
      return;
    }
    if (_target.trim().isEmpty) {
      return;
    }

    final characters = _targetChars();
    if (_charIndex >= characters.length && !widget.isStreaming) {
      _finishReveal();
      return;
    }

    final sync = EncounterCinematicText.estimateTtsSyncWindow(_target);
    final tickMs = characters.isEmpty
        ? _defaultTick.inMilliseconds
        : (sync.inMilliseconds / characters.length).round().clamp(10, 120);

    _typingTimer = Timer.periodic(Duration(milliseconds: tickMs), (timer) {
      if (!mounted || _activeMessageId != widget.messageId) {
        timer.cancel();
        _typingTimer = null;
        return;
      }

      final chars = _targetChars();
      if (_charIndex >= chars.length) {
        if (widget.isStreaming) {
          timer.cancel();
          _typingTimer = null;
          return;
        }
        timer.cancel();
        _typingTimer = null;
        _finishReveal();
        return;
      }

      final end = (_charIndex + 1).clamp(0, chars.length);
      setState(() {
        _revealed = chars.sublist(0, end).join();
        _charIndex = end;
      });
      widget.onRevealProgress?.call(_charIndex);
    });
  }

  void _finishReveal() {
    if (_revealed != _target) {
      setState(() {
        _revealed = _target;
        _charIndex = _target.characters.length;
      });
    }
    widget.onRevealProgress?.call(_charIndex);
  }

  @override
  Widget build(BuildContext context) {
    final bubbleTheme = ChatBubbleTheme.forOverlay(context);

    return AnimatedOpacity(
      opacity: _opacity,
      duration: _opacity == 0.0 ? Duration.zero : _fadeInDuration,
      curve: Curves.easeOut,
      child: FloatingChatBubble(
        message: _revealed,
        onTap: () {},
        isOpen: true,
        maxLines: null,
        fontSize: widget.fontSize,
        showBadge: false,
        showTail: false,
        tailBottomOffset: 0,
        backgroundColor: bubbleTheme.aiBackground,
        textColor: bubbleTheme.aiText,
        borderColor: bubbleTheme.border,
        minHeight: 56.0,
        // Lines fade in as the reveal (paced to the voice) reaches them; the
        // last line waits while the reply is still streaming in.
        customMessageBuilder: (style) {
          return LineRevealText(
            text: _target,
            revealedChars: _charIndex,
            holdLastLine: widget.isStreaming,
            shownChars: _resumedChars,
            style: style,
          );
        },
      ),
    );
  }
}
