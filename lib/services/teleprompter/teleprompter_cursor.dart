import 'package:noa/core/constants/node_enums.dart';

/// The highlighted word of a Teleprompter step.
///
/// [TeleprompterMode.voice] runs two clocks. Fast clock: voice activity frames
/// (~32 ms). While the reader is talking the position advances at their
/// learned pace, never more than [leadWords] past the last word
/// speech-to-text confirmed, and stops within [hangoverMs] of silence. The
/// pace is learned from voiced time only, so any hangover moves it past the
/// voice at every pause; it defaults to 0. [leadWords] covers the
/// speech-to-text lag (~0.5 s, about 1.2 words at 150 wpm); more runs the
/// highlight ahead of the reader. Truth clock: [onConfirmed] from the
/// aligner, ~0.5-1 s behind the voice, which snaps the position forward (or
/// pulls an over-run back to the lead) and teaches the pace.
///
/// [TeleprompterMode.pace] advances on [onTick]; [TeleprompterMode.tap] only
/// moves on [jumpTo]. [paused] freezes the clocks in every mode.
class TeleprompterCursor {
  TeleprompterCursor({
    required this.wordCount,
    required this.mode,
    this.wordsPerSecond = defaultWordsPerSecond,
    this.leadWords = 1.5,
    this.hangoverMs = 0,
  });

  /// ~140 words per minute, a typical speaking pace.
  static const double defaultWordsPerSecond = 2.3;
  static const double minWordsPerSecond = 1.0;
  static const double maxWordsPerSecond = 4.5;
  static const int _paceSampleMinVoicedMs = 1500;
  static const double _paceSmoothing = 0.3;

  final int wordCount;
  final TeleprompterMode mode;
  final double leadWords;
  final int hangoverMs;

  double wordsPerSecond;

  /// Words read, fractional.
  double position = 0;

  /// Words speech-to-text has confirmed.
  int confirmed = 0;

  /// Voiced time since start, for the pace estimate.
  int voicedMs = 0;

  /// How far the fast clock was from the truth at each confirm (diagnostic).
  double lastCorrection = 0;

  bool paused = false;

  int _silenceMs = 0;
  int _paceFromConfirmed = 0;
  int _paceFromVoicedMs = 0;

  /// 1-based current word as the Lua view takes it; `wordCount + 1` = done.
  int get currentWord => (position.floor() + 1).clamp(1, wordCount + 1);

  /// Whole words read.
  int get wordsRead => position.floor().clamp(0, wordCount);

  bool get finished => position >= wordCount;

  /// One voice-activity frame. Returns true when [currentWord] changed.
  bool onVad({required bool voiced, required int frameMs}) {
    if (voiced) {
      voicedMs += frameMs;
      _silenceMs = 0;
    } else {
      _silenceMs += frameMs;
    }
    if (mode != TeleprompterMode.voice || paused) {
      return false;
    }
    if (!voiced && _silenceMs > hangoverMs) {
      return false;
    }
    final before = currentWord;
    final cap = (confirmed + leadWords).clamp(0, wordCount).toDouble();
    if (position < cap) {
      position = (position + wordsPerSecond * frameMs / 1000)
          .clamp(0, cap)
          .toDouble();
    }
    return currentWord != before;
  }

  /// The aligner says [read] words are done. Returns true when
  /// [currentWord] changed.
  bool onConfirmed(int read) {
    final before = currentWord;
    _learnPace(read);
    confirmed = read.clamp(0, wordCount);
    lastCorrection = position - confirmed;
    if (position < confirmed) {
      position = confirmed.toDouble();
    } else if (position > confirmed + leadWords) {
      position = confirmed + leadWords;
    }
    return currentWord != before;
  }

  /// Pace tick. Returns true when [currentWord] changed.
  bool onTick(int elapsedMs) {
    if (mode != TeleprompterMode.pace || paused) {
      return false;
    }
    final before = currentWord;
    position = (position + wordsPerSecond * elapsedMs / 1000)
        .clamp(0, wordCount)
        .toDouble();
    return currentWord != before;
  }

  /// Moves straight to [read] words done (a Halo button press). In voice
  /// mode the confirmed count follows, so the fast clock is not capped back.
  bool jumpTo(int read) {
    final before = currentWord;
    position = read.clamp(0, wordCount).toDouble();
    if (mode == TeleprompterMode.voice && position > confirmed) {
      confirmed = position.floor();
    }
    return currentWord != before;
  }

  void _learnPace(int read) {
    if (mode != TeleprompterMode.voice) {
      return;
    }
    final words = read - _paceFromConfirmed;
    final ms = voicedMs - _paceFromVoicedMs;
    if (words <= 0 || ms < _paceSampleMinVoicedMs) {
      return;
    }
    final sample = (words / (ms / 1000))
        .clamp(minWordsPerSecond, maxWordsPerSecond)
        .toDouble();
    wordsPerSecond =
        wordsPerSecond * (1 - _paceSmoothing) + sample * _paceSmoothing;
    _paceFromConfirmed = read;
    _paceFromVoicedMs = voicedMs;
  }
}
