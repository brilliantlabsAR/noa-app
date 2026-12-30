import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/node_enums.dart';

/// What a running Teleprompter step shows, for the run popup (the only view
/// in Phone mode, a mirror of the glass with Halo).
class TeleprompterLiveState {
  const TeleprompterLiveState({
    required this.words,
    required this.currentWord,
    required this.mode,
    required this.fontPx,
    required this.rows,
    this.paused = false,
    this.onHalo = false,
    this.notice,
    this.closingIn,
  });

  final List<String> words;

  /// 1-based current word; `words.length + 1` when all are read.
  final int currentWord;
  final TeleprompterMode mode;
  final int fontPx;
  final int rows;
  final bool paused;
  final bool onHalo;

  /// One line for the user, e.g. why voice fell back to steady pace.
  final String? notice;

  /// Seconds before the step closes by itself for lack of activity; null
  /// while the reader is active.
  final int? closingIn;

  TeleprompterLiveState copyWith({
    int? currentWord,
    bool? paused,
    int? Function()? closingIn,
  }) {
    return TeleprompterLiveState(
      words: words,
      currentWord: currentWord ?? this.currentWord,
      mode: mode,
      fontPx: fontPx,
      rows: rows,
      paused: paused ?? this.paused,
      onHalo: onHalo,
      notice: notice,
      closingIn: closingIn == null ? this.closingIn : closingIn(),
    );
  }
}

class TeleprompterLiveNotifier extends Notifier<TeleprompterLiveState?> {
  @override
  TeleprompterLiveState? build() => null;

  void start(TeleprompterLiveState value) => state = value;

  void update({int? currentWord, bool? paused}) {
    final current = state;
    if (current == null) {
      return;
    }
    if ((currentWord == null || currentWord == current.currentWord) &&
        (paused == null || paused == current.paused)) {
      return;
    }
    state = current.copyWith(currentWord: currentWord, paused: paused);
  }

  /// [seconds] left before the step closes by itself; null clears it.
  void setClosingIn(int? seconds) {
    final current = state;
    if (current == null || current.closingIn == seconds) {
      return;
    }
    state = current.copyWith(closingIn: () => seconds);
  }

  void clear() => state = null;
}

final teleprompterLiveProvider =
    NotifierProvider<TeleprompterLiveNotifier, TeleprompterLiveState?>(
      TeleprompterLiveNotifier.new,
    );
