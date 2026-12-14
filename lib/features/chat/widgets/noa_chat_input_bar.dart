import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/input_theme.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/candy/candy.dart';

/// Shared chat / search input row (Talk To Noa, Search Friends, overlay
/// replies).
///
/// This is intentionally UI-only so home and the expanded chat overlay can stay
/// perfectly consistent while still owning their own send logic.
///
/// The candy look of the Lab bar: a cream field on its darker edge, and the
/// send / 👋 control as a candy square beside it (not over it). The field
/// grows up to [maxLines] while the square stays on the bottom row.
class NoaChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final bool isListening;
  final bool isCinematicActive;
  final String hintText;
  final FutureOr<void> Function(String text) onSend;
  final VoidCallback? onStopListening;

  /// When set and the field is empty, the trailing control shows a mic and
  /// calls this instead of send. Typing switches back to the send arrow.
  final VoidCallback? onVoiceTap;

  /// Talk To Noa is live (LiveKit conversing): white mic on the primary disc.
  /// Form STT listening keeps the stop glyph.
  final bool voiceConversing;

  /// Mic-initiated connect in progress (spinner on trailing control).
  final bool micConnecting;

  /// Mic-initiated connect failed (red trailing control).
  final bool micError;

  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;

  /// Max lines for the text field. Defaults to 1. Pass a value > 1 for an
  /// auto-expanding multiline input.
  final int? maxLines;

  const NoaChatInputBar({
    super.key,
    required this.controller,
    required this.isSending,
    this.isListening = false,
    this.isCinematicActive = false,
    required this.hintText,
    required this.onSend,
    this.onStopListening,
    this.onVoiceTap,
    this.voiceConversing = false,
    this.micConnecting = false,
    this.micError = false,
    this.focusNode,
    this.onChanged,
    this.onTap,
    this.maxLines = 1,
  });

  static const double _gap = 8;

  /// Field face + edge on one line, and the square's: the row's height.
  static const double height = CandyStyle.faceHeight + CandyStyle.edge;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final isEmpty = value.text.trim().isEmpty;
        // Typed text can always be sent, also while the mic is live.
        final isEnabled = !isEmpty && !isSending && !isCinematicActive;

        final trailing = _TrailingControl(
          isSending: isSending,
          isListening: isListening,
          isCinematicActive: isCinematicActive,
          isEmpty: isEmpty,
          isEnabled: isEnabled,
          voiceConversing: voiceConversing,
          micConnecting: micConnecting,
          micError: micError,
          onTap: isEnabled ? () => onSend(controller.text) : null,
          onStopListening: onStopListening,
          onVoiceTap: onVoiceTap,
        );

        final lines = maxLines ?? 1;
        // A fixed-height face caps large text so one line never overflows
        // (same cap as the Lab field); a multi-line one grows instead.
        final field = MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: CandyFieldFace(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: CandyStyle.faceHeight - 2 * CandyStyle.outline,
              ),
              child: Center(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: lines,
                  textInputAction: TextInputAction.send,
                  cursorColor: AppColors.primary,
                  style: InputTheme.text(context)
                      .copyWith(color: AppColors.textOnLightIsland),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: AppTypography.structuralLabel(hintText),
                    hintStyle: InputTheme.hint(context)
                        .copyWith(color: AppColors.textSecondaryLight),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                  ),
                  onChanged: onChanged,
                  onSubmitted: isEnabled ? (v) => onSend(v) : null,
                  onTap: onTap,
                ),
              ),
            ),
          ),
        );

        // The square counts as part of the field, so tapping it does not
        // trigger the app-wide tap-outside unfocus (keyboard stays up).
        return TextFieldTapRegion(
          child: Row(
            // A growing field keeps the square on its bottom line.
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: field),
              const SizedBox(width: _gap),
              trailing,
            ],
          ),
        );
      },
    );
  }
}

/// The 👋 talk disc on its own (the Home dock), with the same states as the
/// bar's: pink idle, black while connecting / listening, red on error, a
/// spinner while a cinematic owns the screen.
class NoaTalkDisc extends StatelessWidget {
  const NoaTalkDisc({
    super.key,
    required this.onVoiceTap,
    this.onStopListening,
    this.isListening = false,
    this.voiceConversing = false,
    this.micConnecting = false,
    this.micError = false,
    this.busy = false,
  });

  final VoidCallback onVoiceTap;
  final VoidCallback? onStopListening;
  final bool isListening;
  final bool voiceConversing;
  final bool micConnecting;
  final bool micError;
  final bool busy;

  static const double size = NoaChatInputBar.height;

  @override
  Widget build(BuildContext context) {
    return _TrailingControl(
      isSending: false,
      isListening: isListening,
      isCinematicActive: busy,
      isEmpty: true,
      isEnabled: false,
      voiceConversing: voiceConversing,
      micConnecting: micConnecting,
      micError: micError,
      onTap: null,
      onStopListening: onStopListening,
      onVoiceTap: onVoiceTap,
    );
  }
}

class _TrailingControl extends StatelessWidget {
  final bool isSending;
  final bool isListening;
  final bool isCinematicActive;
  final bool isEmpty;
  final bool isEnabled;
  final bool voiceConversing;
  final bool micConnecting;
  final bool micError;
  final VoidCallback? onTap;
  final VoidCallback? onStopListening;
  final VoidCallback? onVoiceTap;

  const _TrailingControl({
    required this.isSending,
    required this.isListening,
    required this.isCinematicActive,
    required this.isEmpty,
    required this.isEnabled,
    required this.voiceConversing,
    required this.micConnecting,
    required this.micError,
    required this.onTap,
    this.onStopListening,
    this.onVoiceTap,
  });

  @override
  Widget build(BuildContext context) {
    // Priority: stop/conversing → mic connect spinner → mic error → mic → send.
    // Typed text wins over the live mic: the disc becomes Send.
    final showStop = isListening && onStopListening != null && isEmpty;
    final showMicConnecting = !showStop && micConnecting;
    final showMicError = !showStop && !showMicConnecting && micError;
    final showSpinner =
        !showStop &&
        !showMicConnecting &&
        !showMicError &&
        (isSending || isCinematicActive);
    final showMic =
        !showStop &&
        !showMicConnecting &&
        !showMicError &&
        !showSpinner &&
        isEmpty &&
        onVoiceTap != null;
    final showSend =
        !showStop &&
        !showMicConnecting &&
        !showMicError &&
        !showSpinner &&
        !showMic;

    // The wave disc: pink while idle so it pops against the blue map, black
    // once tapped (connecting / listening). Send and error keep their own.
    final showWave = showMic || showMicConnecting || showStop;
    final Color bg;
    if (showMicError) {
      bg = AppColors.micError;
    } else if (showMic) {
      bg = AppColors.micPink;
    } else if (showWave) {
      bg = Colors.black;
    } else {
      // Always solid — an empty field only disables the tap.
      bg = AppColors.primary;
    }

    final Widget glyph;
    if (showWave) {
      glyph = const Text(
        '👋',
        softWrap: false,
        textAlign: TextAlign.center,
        textHeightBehavior: TextHeightBehavior(
          applyHeightToFirstAscent: false,
          applyHeightToLastDescent: false,
        ),
        style: TextStyle(fontSize: 26, height: 1),
      );
    } else if (showSpinner) {
      glyph = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    } else if (showMicError) {
      glyph = const Icon(
        Icons.error_outline_rounded,
        color: Colors.white,
        size: 28,
      );
    } else if (showSend) {
      glyph = const Icon(Icons.arrow_upward, color: Colors.white, size: 30);
    } else {
      glyph = const SizedBox.shrink();
    }

    final String label;
    if (showStop) {
      label = 'Stop';
    } else if (showMicConnecting || showMic || showMicError) {
      label = 'Talk to Noa';
    } else {
      label = 'Send';
    }
    final tappable =
        showStop ||
        showMicConnecting ||
        showMicError ||
        showMic ||
        onTap != null;
    return CandyButton(
      color: bg,
      width: CandyStyle.faceHeight,
      semanticLabel: label,
      // An empty field's send: shown, faded, not tappable.
      dimmed: showSend && onTap == null,
      haptic: false,
      onTap: !tappable
          ? null
          : () {
              if (showStop) {
                HapticFeedback.mediumImpact();
                onStopListening?.call();
                return;
              }
              if (showMicConnecting) {
                // Allow second tap to cancel/restart via onVoiceTap.
                HapticFeedback.selectionClick();
                onVoiceTap?.call();
                return;
              }
              if (showMicError || showMic) {
                HapticFeedback.mediumImpact();
                onVoiceTap?.call();
                return;
              }
              HapticFeedback.selectionClick();
              onTap?.call();
            },
      child: glyph,
    );
  }
}
