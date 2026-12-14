import 'dart:async';

import 'package:flutter/widgets.dart';

/// Distinguishes true backgrounding from overlay blips (permission, IME,
/// Samsung Smart Clip) that emit [AppLifecycleState.inactive] / brief
/// [AppLifecycleState.paused] without the user leaving the app.
abstract final class AppLifecycleForegroundGate {
  /// Wait this long in [AppLifecycleState.paused] / [AppLifecycleState.hidden]
  /// before treating the app as background. Typical permission overlays last
  /// 1–3s; a real Home-button background lasts longer.
  static const Duration backgroundCommitDelay = Duration(milliseconds: 2800);

  /// After a committed pause, skip heavy resume work (profile stampede,
  /// LiveKit rejoin) if the pause started this recently.
  static const Duration shortOverlayResumeSkip = Duration(seconds: 5);

  static bool isTrueBackgroundTransition(AppLifecycleState state) {
    return state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden;
  }

  /// Heavy resume (profile refresh, LiveKit [onAppResumed]) should not run
  /// for overlay blips that never committed background, or that lasted less
  /// than [overlayWindow].
  static bool shouldSkipHeavyResumeWork({
    required bool backgroundWasCommitted,
    required DateTime? pauseBeganAt,
    required DateTime now,
    Duration overlayWindow = shortOverlayResumeSkip,
  }) {
    if (!backgroundWasCommitted) {
      return true;
    }
    if (pauseBeganAt == null) {
      return false;
    }
    return now.difference(pauseBeganAt) < overlayWindow;
  }
}

/// Owns the debounce timer that maps raw lifecycle events to foreground
/// status + committed-background callbacks.
class AppLifecycleForegroundController {
  AppLifecycleForegroundController({
    required this.onForegroundChanged,
    required this.onBackgroundCommitted,
    this.backgroundCommitDelay =
        AppLifecycleForegroundGate.backgroundCommitDelay,
    this.shortOverlayResumeSkip =
        AppLifecycleForegroundGate.shortOverlayResumeSkip,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final void Function(bool isForeground) onForegroundChanged;
  final void Function(AppLifecycleState state) onBackgroundCommitted;
  final Duration backgroundCommitDelay;
  final Duration shortOverlayResumeSkip;
  final DateTime Function() _clock;

  Timer? _backgroundCommitTimer;
  bool _isForeground = true;
  bool _backgroundCommitted = false;
  DateTime? _pauseBeganAt;
  AppLifecycleState? _pendingBackgroundState;

  bool get isForeground => _isForeground;

  void dispose() {
    _backgroundCommitTimer?.cancel();
    _backgroundCommitTimer = null;
  }

  /// Apply a lifecycle event.
  ///
  /// Returns `true` only on [AppLifecycleState.resumed] when heavy resume
  /// work should run. Foreground is restored before this returns.
  bool handle(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        return _handleResumed();
      case AppLifecycleState.inactive:
        _backgroundCommitTimer?.cancel();
        _backgroundCommitTimer = null;
        return false;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _scheduleBackgroundCommit(state);
        return false;
      case AppLifecycleState.detached:
        return false;
    }
  }

  void _scheduleBackgroundCommit(AppLifecycleState state) {
    _pauseBeganAt ??= _clock();
    _pendingBackgroundState = state;
    _backgroundCommitTimer?.cancel();
    _backgroundCommitTimer = Timer(backgroundCommitDelay, () {
      _backgroundCommitTimer = null;
      if (_isForeground) {
        _isForeground = false;
        _backgroundCommitted = true;
        onForegroundChanged(false);
      }
      final committed = _pendingBackgroundState ?? state;
      onBackgroundCommitted(committed);
    });
  }

  bool _handleResumed() {
    _backgroundCommitTimer?.cancel();
    _backgroundCommitTimer = null;
    final skipHeavy = AppLifecycleForegroundGate.shouldSkipHeavyResumeWork(
      backgroundWasCommitted: _backgroundCommitted,
      pauseBeganAt: _pauseBeganAt,
      now: _clock(),
      overlayWindow: shortOverlayResumeSkip,
    );
    _pauseBeganAt = null;
    _pendingBackgroundState = null;
    _backgroundCommitted = false;
    if (!_isForeground) {
      _isForeground = true;
      onForegroundChanged(true);
    }
    return !skipHeavy;
  }
}
