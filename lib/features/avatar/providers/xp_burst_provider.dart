import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';

/// What the player just finished — the burst copy and gating differ per source.
enum XpBurstSource { pvp, npc, miniapp, conversation, capture, wear }

extension XpBurstSourceRules on XpBurstSource {
  /// Sources that complete outside an encounter, so the overlay does not wait
  /// for the encounter status to be idle.
  bool get outsideEncounter => switch (this) {
    XpBurstSource.pvp || XpBurstSource.npc => false,
    XpBurstSource.miniapp ||
    XpBurstSource.conversation ||
    XpBurstSource.capture ||
    XpBurstSource.wear => true,
  };
}

/// One-shot "+XP" celebration request. A token bump lets the overlay react
/// exactly once per trigger without animation state living in game logic.
@immutable
class XpBurstSignal {
  const XpBurstSignal({
    required this.token,
    required this.text,
    required this.source,
    required this.createdAtMs,
  });

  final int token;
  final String text;
  final XpBurstSource source;

  /// Unix ms when this burst was requested — stale bursts are dropped so an
  /// old completion never celebrates on a later remount.
  final int createdAtMs;

  static const XpBurstSignal initial = XpBurstSignal(
    token: 0,
    text: '',
    source: XpBurstSource.conversation,
    createdAtMs: 0,
  );

  bool get isPending => token != 0;
}

class XpBurstController extends Notifier<XpBurstSignal> {
  static final _log = Logger('XpBurstController');

  /// A burst older than this is never shown.
  static const staleAfter = Duration(seconds: 8);

  /// Any trigger inside this window after the last shown burst is ignored,
  /// whatever its source: one activity can end two ways at once (an NPC or
  /// note end also ends the Noa conversation), and that must be one coin.
  static const cooldown = Duration(seconds: 4);

  int? _lastTriggerMs;
  XpBurstSource? _lastTriggerSource;

  /// Last token handed out. Never reset by [clear], so a new burst can never
  /// reuse the token of one the overlay already handled (it would be ignored).
  int _tokenSeq = 0;

  /// Earned inside an encounter whose own "+XP" fires when it closes. If the
  /// close never gets there (closing line never finishes typing, another
  /// encounter takes over), [flushOwed] shows it once the encounter is gone.
  XpBurstSource? _owed;

  XpBurstSource? get owed => _owed;

  @override
  XpBurstSignal build() => XpBurstSignal.initial;

  /// The server has just awarded XP for [source]; the burst itself comes
  /// later, when the encounter ends.
  void markOwed(XpBurstSource source) {
    if (!_gameOn) {
      return;
    }
    _owed = source;
  }

  /// Game features off (profile `gameMode`): no growth, so no coin.
  bool get _gameOn => ref.read(appStateManagerProvider).gameMode;

  /// Shows the owed burst, if the normal close path has not already.
  void flushOwed() {
    final source = _owed;
    if (source == null) {
      return;
    }
    trigger(source: source);
  }

  /// A burst raised while the app was in the background: count its age from
  /// now, so returning to the app still shows it.
  void restampPending() {
    if (!state.isPending) {
      return;
    }
    state = XpBurstSignal(
      token: state.token,
      text: state.text,
      source: state.source,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Request a burst. [points] is shown when known ('+12 XP'), else '+XP'.
  void trigger({required XpBurstSource source, int? points}) {
    if (_owed == source) {
      _owed = null;
    }
    if (!_gameOn) {
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = _lastTriggerMs;
    // An encounter's own coin is never swallowed by the Noa conversation
    // burst that its end can raise first; same-kind duplicates still are.
    final encounterAfterConversation =
        !source.outsideEncounter &&
        _lastTriggerSource == XpBurstSource.conversation;
    if (last != null &&
        nowMs - last < cooldown.inMilliseconds &&
        !encounterAfterConversation) {
      _log.info(
        'XP burst ${source.name} skipped — '
        '${_lastTriggerSource?.name} burst ${nowMs - last} ms ago',
      );
      return;
    }
    _lastTriggerMs = nowMs;
    _lastTriggerSource = source;
    final text = points != null && points > 0 ? '+$points XP' : '+XP';
    _log.info('XP burst ${source.name} "$text"');
    _tokenSeq++;
    state = XpBurstSignal(
      token: _tokenSeq,
      text: text,
      source: source,
      createdAtMs: nowMs,
    );
  }

  /// Consume the last burst so it cannot replay on remounts.
  void clear() {
    state = XpBurstSignal.initial;
  }
}

final xpBurstProvider = NotifierProvider<XpBurstController, XpBurstSignal>(
  XpBurstController.new,
);
