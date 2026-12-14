import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'settings_overlay_provider.g.dart';

/// Tracks whether the /tune settings overlay is currently open.
@riverpod
class SettingsOverlayOpen extends _$SettingsOverlayOpen {
  Future<void> Function()? _animateClose;
  double? _openTargetPx; // one-shot target height in px for initial open
  Completer<void>? _openReadyCompleter;
  DateTime? _openRequestedAt;
  bool _animateOpenWhileAlreadyVisible = false;

  @override
  bool build() => false;

  void open() {
    _openTargetPx = _defaultOpenTargetPx;
    _beginOpenReadyWait();
    state = true;
  }

  static const double _defaultOpenTargetPx = 2000;

  /// Registers a callback that performs the close animation.
  /// The overlay widget should call this in initState and unregister in dispose.
  void registerAnimateClose(Future<void> Function()? fn) {
    _animateClose = fn;
  }

  /// Open the overlay and request a specific initial height in pixels.
  /// The overlay will consume this value once and clear it.
  void openWithTargetPx(double px) {
    _openTargetPx = px;
    final wasOpen = state;
    _beginOpenReadyWait();
    state = true;
    if (wasOpen) {
      _animateOpenWhileAlreadyVisible = true;
    }
  }

  void _beginOpenReadyWait() {
    _openRequestedAt = DateTime.now();
    if (_openReadyCompleter != null && !_openReadyCompleter!.isCompleted) {
      _openReadyCompleter!.complete();
    }
    _openReadyCompleter = Completer<void>();
  }

  /// Called by [SettingsOverlayInTree] after the sheet open animation finishes.
  void completeOpenReady() {
    if (_openReadyCompleter != null && !_openReadyCompleter!.isCompleted) {
      _openReadyCompleter!.complete();
    }
  }

  /// Await sheet expand + layout before coach marks measure scan/watch keys.
  Future<void> waitUntilOpenReady() async {
    final completer = _openReadyCompleter;
    if (completer != null) {
      try {
        await completer.future.timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
    const minSettle = Duration(milliseconds: 700);
    final started = _openRequestedAt;
    if (started != null) {
      final elapsed = DateTime.now().difference(started);
      if (elapsed < minSettle) {
        await Future<void>.delayed(minSettle - elapsed);
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }

  /// When settings was already open, run one more expand animation to [takeOpenTargetPx].
  bool takeAnimateOpenWhileAlreadyVisible() {
    final v = _animateOpenWhileAlreadyVisible;
    _animateOpenWhileAlreadyVisible = false;
    return v;
  }

  /// Returns the pending open target px if any, and clears it.
  double? takeOpenTargetPx() {
    final v = _openTargetPx;
    _openTargetPx = null;
    return v;
  }

  /// Requests an animated close. If the overlay registered an animation
  /// callback, it will be awaited before setting state=false.
  Future<void> close() async {
    final fn = _animateClose;
    if (fn != null) {
      try {
        await fn();
      } catch (_) {}
    }
    state = false;
  }

  void set(bool value) => state = value;
}
