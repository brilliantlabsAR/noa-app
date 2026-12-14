import 'dart:async';

/// Keeps a cinematic bubble on screen long enough to be read.
///
/// A line is protected from the moment it starts typing until it has fully
/// typed and then stayed for [holdAfterTyping]. A sequence that wants the
/// screen waits for that window through [whenReadable]; if several queue up
/// while one line is protected, only the newest runs — the earlier ones are
/// stale by then. [release] drops the protection at once (overlay closed,
/// user-driven reset), so those paths still cut immediately.
///
/// Before this, any newer Genesis step, hatch or naming event bumped the
/// sequence generation at once and the bubble on screen vanished mid-word.
class CinematicLineGate {
  CinematicLineGate({
    this.holdAfterTyping = const Duration(milliseconds: 2500),
  });

  final Duration holdAfterTyping;

  Completer<void>? _protected;
  Timer? _holdTimer;
  int _ticket = 0;

  bool get isProtecting {
    final c = _protected;
    return c != null && !c.isCompleted;
  }

  /// A line started typing.
  void lineStarted() {
    _release();
    _protected = Completer<void>();
  }

  /// The line finished typing: keep it for [holdAfterTyping], then let go.
  void lineTyped() {
    if (!isProtecting) {
      return;
    }
    _holdTimer?.cancel();
    _holdTimer = Timer(holdAfterTyping, _release);
  }

  /// The line is gone (overlay closed, reset, aborted): nothing to protect.
  void release() => _release();

  /// Runs [start] once no line is protected. Only the newest caller runs.
  Future<void> whenReadable(Future<void> Function() start) async {
    final ticket = ++_ticket;
    while (isProtecting) {
      await _protected!.future;
    }
    if (ticket != _ticket) {
      return;
    }
    await start();
  }

  void dispose() => _release();

  void _release() {
    _holdTimer?.cancel();
    _holdTimer = null;
    final c = _protected;
    _protected = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }
}
