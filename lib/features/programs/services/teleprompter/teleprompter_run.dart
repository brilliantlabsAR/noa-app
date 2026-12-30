part of 'teleprompter_session.dart';

/// One Teleprompter step: cursor, Halo link, listener, controls and the
/// auto-close countdown.
class _TeleprompterRun {
  _TeleprompterRun(this._ref, this._script, this._settings, this._cancelled);

  static final _log = Logger('Teleprompter');
  static const Duration _poll = Duration(milliseconds: 100);
  static const Duration _paceTick = Duration(milliseconds: 50);

  /// Last word read: hold the full screen this long before the step ends.
  static const Duration _endHold = Duration(milliseconds: 800);

  final Ref _ref;
  final TeleprompterScript _script;
  final TeleprompterSettings _settings;
  final bool Function() _cancelled;

  late final TeleprompterMode _mode;
  late final TeleprompterCursor _cursor;
  late final TeleprompterLayout _layout;
  String? _notice;
  bool _onHalo = false;

  TeleprompterHaloLink? _halo;
  TeleprompterAligner? _aligner;
  TeleprompterListener? _listener;
  TeleprompterMic? _voiceHold;
  Timer? _paceTimer;
  StreamSubscription<TeleprompterControl>? _controls;

  bool _finishRequested = false;
  bool _warned = false;
  String _endedBy = 'stopped';
  String _transcript = '';
  final Stopwatch _clock = Stopwatch();
  Duration _lastActive = Duration.zero;

  TeleprompterLiveNotifier get _live =>
      _ref.read(teleprompterLiveProvider.notifier);

  Future<Map<String, dynamic>> run() async {
    _clock.start();
    final device = _ref.read(connectedBluetoothDeviceProvider);
    _onHalo = device != null && !_ref.read(glasslessModeNotifierProvider);
    _mode = await _resolveMode();
    _cursor = TeleprompterCursor(
      wordCount: _script.length,
      mode: _mode,
      wordsPerSecond: _settings.wpm / 60,
    );
    final geometry = TeleprompterGeometry.of(
      fontPx: _settings.fontPx,
      rows: _settings.rows,
    );
    _layout = TeleprompterLayout.of(_script.words, geometry);
    _log.info(
      '[Teleprompter] start words=${_script.length} mode=${_mode.value} '
      'size=${geometry.fontPx}px rows=${geometry.rows} '
      'cols=${geometry.cols} onHalo=$_onHalo',
    );
    _live.start(
      TeleprompterLiveState(
        words: _script.words,
        currentWord: _cursor.currentWord,
        mode: _mode,
        fontPx: geometry.fontPx,
        rows: geometry.rows,
        onHalo: _onHalo,
        notice: _notice,
      ),
    );
    _controls = _ref
        .read(teleprompterControlProvider)
        .stream
        .listen(_onControl);

    var completed = false;
    try {
      if (_onHalo && device != null) {
        final halo = TeleprompterHaloLink(
          _ref,
          script: _script,
          fontPx: geometry.fontPx,
          rows: geometry.rows,
        );
        _halo = halo;
        await halo.open(device, _cursor.currentWord);
      }
      if (_mode == TeleprompterMode.voice) {
        _aligner = TeleprompterAligner(_script);
        final listener = TeleprompterListener(
          _ref,
          onHalo: _onHalo,
          onVoiceFrame: _onVoiceFrame,
          onText: _onText,
        );
        _listener = listener;
        await listener.start();
      } else {
        // Not listening, but "Hey Noa" must not start a turn over the text.
        _voiceHold = TeleprompterMic(_ref)..holdVoice();
        if (_mode == TeleprompterMode.pace) {
          _startPace();
        }
      }
      // Loading the speech model is not the reader's idle time.
      _lastActive = _clock.elapsed;
      completed = await _waitForEnd();
    } finally {
      await _cleanUp(keepScreen: completed);
    }

    final elapsed = _clock.elapsed;
    final read = _cursor.wordsRead;
    _log.info(
      '[Teleprompter] end read=$read/${_script.length} ended=$_endedBy '
      'durationMs=${elapsed.inMilliseconds} mode=${_mode.value} '
      'halo sent=${_halo?.sent ?? 0} skipped=${_halo?.skipped ?? 0} '
      'failed=${_halo?.failed ?? 0}',
    );
    return {
      'success': true,
      NodeOutputKeys.transcript: _transcript,
      NodeOutputKeys.wordsRead: read,
      NodeOutputKeys.totalWords: _script.length,
      NodeOutputKeys.completed: completed,
      NodeOutputKeys.durationMs: elapsed.inMilliseconds,
      NodeOutputKeys.wpm: _wordsPerMinute(read, elapsed),
      'mode': _mode.value,
      'endedBy': _endedBy,
      'notice': ?_notice,
    };
  }

  Future<TeleprompterMode> _resolveMode() async {
    if (_script.length >= TeleprompterScript.defaultMaxWords) {
      _notice = GuidedUiStrings.teleprompterCut(
        TeleprompterScript.defaultMaxWords,
      );
    }
    final asked = _settings.mode;
    if (asked != TeleprompterMode.voice) {
      return asked;
    }
    if (!TeleprompterSession.voiceAvailable) {
      _notice = GuidedUiStrings.teleprompterNoVoiceRun(_settings.wpm);
      return TeleprompterMode.pace;
    }
    final registry = _ref.read(modelRegistryProvider.notifier);
    try {
      await registry.ensureReady(ModelId.vad);
      if (await registry.ensureWhisperReadyForInference()) {
        return TeleprompterMode.voice;
      }
    } catch (e) {
      _log.warning('[Teleprompter] speech models not ready: $e');
    }
    _notice = GuidedUiStrings.teleprompterModelNotReady(_settings.wpm);
    return TeleprompterMode.pace;
  }

  void _startPace() {
    var last = _clock.elapsedMilliseconds;
    _paceTimer = Timer.periodic(_paceTick, (_) {
      final now = _clock.elapsedMilliseconds;
      if (_cursor.onTick(now - last)) {
        _push();
      }
      last = now;
    });
  }

  void _onVoiceFrame(bool voiced) {
    if (voiced) {
      _lastActive = _clock.elapsed;
    }
    if (_cursor.onVad(voiced: voiced, frameMs: TeleprompterListener.frameMs)) {
      _push();
    }
  }

  void _onText(String text) {
    _transcript = text;
    final hit = _aligner?.update(text);
    if (hit != null && _cursor.onConfirmed(hit.read)) {
      _push();
    }
  }

  void _onControl(TeleprompterControl control) {
    _lastActive = _clock.elapsed;
    switch (control) {
      case TeleprompterControl.press:
        if (_mode == TeleprompterMode.pace) {
          _togglePause();
        } else {
          _nextLine();
        }
      case TeleprompterControl.nextLine:
        _nextLine();
      case TeleprompterControl.togglePause:
        _togglePause();
      case TeleprompterControl.longPress:
      case TeleprompterControl.finish:
        _log.info('[Teleprompter] finished by the user');
        _finishRequested = true;
      case TeleprompterControl.keepGoing:
        break;
    }
  }

  void _nextLine() {
    final target = _layout.nextLineStart(_cursor.currentWord, _script.length);
    _aligner?.read = target;
    if (_cursor.jumpTo(target)) {
      _push();
    }
  }

  void _togglePause() {
    _cursor.paused = !_cursor.paused;
    _live.update(paused: _cursor.paused);
  }

  void _push() {
    final word = _cursor.currentWord;
    _halo?.setWord(word);
    _live.update(currentWord: word);
  }

  /// True when the text was read to the end.
  Future<bool> _waitForEnd() async {
    Duration? endedAt;
    while (!_cancelled() && !_finishRequested) {
      final now = _clock.elapsed;
      if (_cursor.finished) {
        endedAt ??= now;
        if (now - endedAt >= _endHold) {
          _endedBy = 'finished';
          return true;
        }
      } else {
        endedAt = null;
      }
      // A running scroll is activity; a paused one is not.
      if (_mode == TeleprompterMode.pace && !_cursor.paused) {
        _lastActive = now;
      }
      if (_checkIdle(now)) {
        _endedBy = 'idle';
        return false;
      }
      await _halo?.follow();
      await Future<void>.delayed(_poll);
    }
    _endedBy = _finishRequested ? 'user' : 'stopped';
    return _cursor.finished;
  }

  /// Counts down the last [TeleprompterSession.idleWarning] of inactivity in
  /// the popup, with a sound for the glasses wearer. True when time is up.
  bool _checkIdle(Duration now) {
    final left = TeleprompterSession.idleLimit - (now - _lastActive);
    if (left <= Duration.zero) {
      _log.info('[Teleprompter] closed by itself after 1 min with no activity');
      _playSound(SoundAssetConstants.micMute);
      return true;
    }
    if (left <= TeleprompterSession.idleWarning) {
      _live.setClosingIn((left.inMilliseconds / 1000).ceil());
      if (!_warned) {
        _warned = true;
        _playSound(SoundAssetConstants.micListenStart);
      }
    } else if (_warned) {
      _warned = false;
      _live.setClosingIn(null);
    }
    return false;
  }

  void _playSound(String asset) {
    try {
      _ref.read(routeAwareSoundServiceProvider).play(asset);
    } catch (e) {
      _log.fine('[Teleprompter] sound failed: $e');
    }
  }

  Future<void> _cleanUp({required bool keepScreen}) async {
    _paceTimer?.cancel();
    await _controls?.cancel();
    await _listener?.stop();
    await _voiceHold?.stop();
    await _halo?.close(
      keepScreen: keepScreen && _settings.end == TeleprompterEnd.keep,
    );
    _live.clear();
  }

  int _wordsPerMinute(int read, Duration elapsed) {
    if (_mode == TeleprompterMode.pace) {
      return _settings.wpm;
    }
    final minutes = _mode == TeleprompterMode.voice
        ? _cursor.voicedMs / 60000
        : elapsed.inMilliseconds / 60000;
    if (minutes <= 0) {
      return 0;
    }
    return (read / minutes).round();
  }
}
