import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One finished entry in the run popup: a caption, or a translation with
/// its original (null until it arrives, or when translation failed).
class LiveCaptionEntry {
  const LiveCaptionEntry({required this.source, this.translation});

  final String source;
  final String? translation;
}

/// What a running Live Captions / Live Translator step shows in the run
/// popup (the only view in Phone mode, a mirror of the glass with Halo).
/// Full text, any script: Halo itself shows Latin letters only.
class LiveCaptionsLiveState {
  const LiveCaptionsLiveState({
    required this.translator,
    required this.onHalo,
    this.entries = const [],
    this.inProgress = '',
    this.closingIn,
    this.notice,
  });

  final bool translator;
  final bool onHalo;

  /// Newest last; only the recent ones are kept.
  final List<LiveCaptionEntry> entries;

  /// Words still being heard.
  final String inProgress;

  /// Seconds before the step closes by itself; null while people talk.
  final int? closingIn;
  final String? notice;

  LiveCaptionsLiveState copyWith({
    List<LiveCaptionEntry>? entries,
    String? inProgress,
    int? Function()? closingIn,
    String? Function()? notice,
  }) {
    return LiveCaptionsLiveState(
      translator: translator,
      onHalo: onHalo,
      entries: entries ?? this.entries,
      inProgress: inProgress ?? this.inProgress,
      closingIn: closingIn == null ? this.closingIn : closingIn(),
      notice: notice == null ? this.notice : notice(),
    );
  }
}

class LiveCaptionsLiveNotifier extends Notifier<LiveCaptionsLiveState?> {
  @override
  LiveCaptionsLiveState? build() => null;

  void start(LiveCaptionsLiveState value) => state = value;

  void show({
    required List<LiveCaptionEntry> entries,
    required String inProgress,
  }) {
    final current = state;
    if (current == null) {
      return;
    }
    state = current.copyWith(entries: entries, inProgress: inProgress);
  }

  void setClosingIn(int? seconds) {
    final current = state;
    if (current == null || current.closingIn == seconds) {
      return;
    }
    state = current.copyWith(closingIn: () => seconds);
  }

  void setNotice(String? notice) {
    final current = state;
    if (current == null || current.notice == notice) {
      return;
    }
    state = current.copyWith(notice: () => notice);
  }

  void clear() => state = null;
}

final liveCaptionsLiveProvider =
    NotifierProvider<LiveCaptionsLiveNotifier, LiveCaptionsLiveState?>(
      LiveCaptionsLiveNotifier.new,
    );
