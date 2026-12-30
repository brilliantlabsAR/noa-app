part of 'live_captions_session.dart';

/// One Live Captions / Live Translator step: listener, caption screen,
/// translation queue, Halo link, controls and the auto-close countdown.
class _LiveCaptionsRun {
  _LiveCaptionsRun(this._ref, this._settings, this._cancelled);

  static final _log = Logger('LiveCaptions');
  static const Duration _poll = Duration(milliseconds: 100);

  /// Recent entries kept for the popup and the screen.
  static const int _keepEntries = 8;

  /// Committed text kept for the captions screen (enough for 8 rows).
  static const int _screenTail = 400;

  static final RegExp _sentenceEnd = RegExp(r'(?<=[.!?])\s+');

  final Ref _ref;
  final LiveCaptionsSettings _settings;
  final bool Function() _cancelled;

  late final TeleprompterGeometry _geometry;
  bool _onHalo = false;
  CaptionsHaloLink? _halo;
  LiveSpeechListener? _listener;
  CaptionTranslator? _translator;
  CaptionTranslationEngine? _engine;
  StreamSubscription<HaloTextControl>? _controls;

  final Stopwatch _clock = Stopwatch();
  Duration _lastVoiced = Duration.zero;
  bool _finishRequested = false;
  bool _warned = false;
  String _endedBy = 'stopped';

  /// Committed text already handed to the translator.
  int _consumed = 0;

  LiveCaptionsLiveNotifier get _live =>
      _ref.read(liveCaptionsLiveProvider.notifier);

  Duration get _idleLimit => Duration(seconds: _settings.idleSeconds);

  /// `auto` = the user's voice language.
  String get _language => _settings.language == 'auto'
      ? _ref.read(currentVoiceLanguageProvider).whisperCode
      : _settings.language;

  Future<Map<String, dynamic>> run() async {
    if (!LiveCaptionsSession.available) {
      throw Exception(GuidedUiStrings.liveCaptionsNoSpeech);
    }
    if (_settings.translate) {
      // Speech is transcribed in the language they speak, so it must be set.
      if (_settings.language == 'auto') {
        throw Exception(GuidedUiStrings.liveTranslatorNeedsLanguage);
      }
      if (_settings.language == _settings.targetLanguage) {
        throw Exception(GuidedUiStrings.liveTranslatorSameLanguage);
      }
    }
    final registry = _ref.read(modelRegistryProvider.notifier);
    await registry.ensureReady(ModelId.vad);
    if (!await registry.ensureWhisperReadyForInference()) {
      throw Exception(GuidedUiStrings.liveCaptionsModelNotReady);
    }

    _clock.start();
    final device = _ref.read(connectedBluetoothDeviceProvider);
    _onHalo = device != null && !_ref.read(glasslessModeNotifierProvider);
    _geometry = TeleprompterGeometry.of(
      fontPx: _settings.fontPx,
      rows: _settings.rows,
    );
    _log.info(
      '[LiveCaptions] start translate=${_settings.translate} '
      'language=$_language size=${_geometry.fontPx}px rows=${_geometry.rows} '
      'idle=${_settings.idleSeconds}s onHalo=$_onHalo',
    );
    _live.start(
      LiveCaptionsLiveState(translator: _settings.translate, onHalo: _onHalo),
    );
    if (_settings.translate) {
      final engine = CaptionTranslationEngine(
        _ref,
        source: _language,
        target: _settings.targetLanguage,
        engine: _settings.engine,
        programId: _settings.programId,
        nodeId: _settings.nodeId,
        onNotice: _live.setNotice,
      );
      _engine = engine;
      _translator = CaptionTranslator(
        translate: engine.translate,
        onChanged: _refresh,
      );
      await engine.choose();
    }
    _controls = _ref.read(haloTextControlProvider).stream.listen(_onControl);

    try {
      if (_onHalo && device != null) {
        final halo = CaptionsHaloLink(_ref, _geometry);
        _halo = halo;
        await halo.open(device);
      }
      final listener = LiveSpeechListener(
        _ref,
        onHalo: _onHalo,
        language: _language,
        onVoiceFrame: _onVoiceFrame,
        onText: (_) => _refresh(),
      );
      _listener = listener;
      await listener.start();
      _lastVoiced = _clock.elapsed;
      await _waitForEnd();
    } finally {
      await _cleanUp();
    }
    return _result();
  }

  void _onVoiceFrame(bool voiced) {
    if (voiced) {
      _lastVoiced = _clock.elapsed;
    }
  }

  /// Rebuilds the screen and the popup from the running text.
  void _refresh() {
    final listener = _listener;
    if (listener == null) {
      return;
    }
    final committed = listener.committedText;
    final partial = listener.partialText.trim();
    final translator = _translator;

    if (translator != null && committed.length > _consumed) {
      translator.add(committed.substring(_consumed));
      _consumed = committed.length;
      if (translator.quotaReached) {
        _live.setNotice(GuidedUiStrings.liveTranslatorQuota);
      }
    }

    final texts = <CaptionText>[];
    final entries = <LiveCaptionEntry>[];
    if (translator == null) {
      final tail = committed.length > _screenTail
          ? committed.substring(committed.length - _screenTail)
          : committed;
      texts.add(CaptionText(CaptionLineKind.done, tail));
      for (final sentence in _recentSentences(committed)) {
        entries.add(LiveCaptionEntry(source: sentence));
      }
    } else {
      final shown = translator.inOrder;
      final recent = shown.length > _keepEntries
          ? shown.sublist(shown.length - _keepEntries)
          : shown;
      for (final entry in recent) {
        if (!entry.settled) {
          texts.add(CaptionText(CaptionLineKind.inProgress, entry.source));
          entries.add(LiveCaptionEntry(source: entry.source));
          continue;
        }
        if (_settings.showOriginal) {
          texts.add(CaptionText(CaptionLineKind.original, entry.source));
        }
        texts.add(
          CaptionText(CaptionLineKind.done, entry.translation ?? entry.source),
        );
        entries.add(
          LiveCaptionEntry(
            source: entry.source,
            translation: entry.translation,
          ),
        );
      }
    }
    texts.add(CaptionText(CaptionLineKind.inProgress, partial));
    _halo?.show(
      CaptionsScreen.build(
        texts,
        _geometry,
        working: translator != null
            ? GuidedUiStrings.liveTranslatorHaloWorking
            : GuidedUiStrings.liveCaptionsHaloWorking,
      ),
    );
    _live.show(entries: entries, inProgress: partial);
  }

  /// The last few committed segments, for the popup. Only the tail is split:
  /// an hour of talk is tens of KB, re-split twice a second otherwise.
  List<String> _recentSentences(String committed) {
    final tail = committed.length > _screenTail * 4
        ? committed.substring(committed.length - _screenTail * 4)
        : committed;
    final parts = tail
        .split(_sentenceEnd)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.length > _keepEntries
        ? parts.sublist(parts.length - _keepEntries)
        : parts;
  }

  void _onControl(HaloTextControl control) {
    switch (control) {
      case HaloTextControl.longPress:
      case HaloTextControl.finish:
        _log.info('[LiveCaptions] finished by the user');
        _finishRequested = true;
      case HaloTextControl.keepGoing:
        _lastVoiced = _clock.elapsed;
      case HaloTextControl.press:
      case HaloTextControl.nextLine:
      case HaloTextControl.togglePause:
        break;
    }
  }

  Future<void> _waitForEnd() async {
    while (!_cancelled() && !_finishRequested) {
      if (_checkIdle(_clock.elapsed)) {
        _endedBy = 'idle';
        return;
      }
      _halo?.follow();
      await Future<void>.delayed(_poll);
    }
    _endedBy = _finishRequested ? 'user' : 'stopped';
  }

  /// Counts down the last [LiveCaptionsSession.idleWarning] of silence in the
  /// popup, with a sound for the glasses wearer. True when time is up.
  bool _checkIdle(Duration now) {
    final left = _idleLimit - (now - _lastVoiced);
    if (left <= Duration.zero) {
      _log.info('[LiveCaptions] closed by itself after a quiet spell');
      _playSound(SoundAssetConstants.micMute);
      return true;
    }
    if (left <= LiveCaptionsSession.idleWarning) {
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
      _log.fine('[LiveCaptions] sound failed: $e');
    }
  }

  Future<void> _cleanUp() async {
    await _controls?.cancel();
    // Hand the last open words to the translator before the mic closes.
    final listener = _listener;
    if (listener != null && _translator != null) {
      final tail = listener.committedText.length > _consumed
          ? listener.committedText.substring(_consumed)
          : '';
      _translator!.add('$tail ${listener.partialText}');
    }
    _transcript =
        '${listener?.committedText ?? ''} ${listener?.partialText ?? ''}'
            .trim();
    await listener?.stop();
    await _settleTranslations();
    await _halo?.close(keepScreen: _settings.end == TeleprompterEnd.keep);
    await _engine?.close();
    _live.clear();
  }

  /// The last sentence's translation is usually still in flight at the end:
  /// wait a little so the step's output has it.
  Future<void> _settleTranslations() async {
    final translator = _translator;
    if (translator == null) {
      return;
    }
    final deadline = _clock.elapsed + const Duration(seconds: 3);
    while (translator.entries.any((e) => !e.settled) &&
        _clock.elapsed < deadline) {
      await Future<void>.delayed(_poll);
    }
  }

  String _transcript = '';

  Map<String, dynamic> _result() {
    final elapsed = _clock.elapsed.inMilliseconds;
    final words = _transcript.isEmpty
        ? 0
        : _transcript.split(RegExp(r'\s+')).length;
    _log.info(
      '[LiveCaptions] end ended=$_endedBy words=$words durationMs=$elapsed',
    );
    final translator = _translator;
    if (translator == null) {
      return {
        'success': true,
        NodeOutputKeys.transcript: _transcript,
        NodeOutputKeys.wordCount: words,
        NodeOutputKeys.durationMs: elapsed,
        NodeOutputKeys.language: _language,
        'endedBy': _endedBy,
      };
    }
    return {
      'success': true,
      NodeOutputKeys.transcript: _transcript,
      NodeOutputKeys.translation: translator.translatedText,
      NodeOutputKeys.sentenceCount: translator.entries.length,
      NodeOutputKeys.durationMs: elapsed,
      NodeOutputKeys.sourceLanguage: _language,
      'endedBy': _endedBy,
    };
  }
}
