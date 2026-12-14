import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/ai_models/services/smart_turn_detector.dart';
import 'package:noa/features/ai_models/services/smart_turn_policy.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_knobs.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_models.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_wav.dart';
import 'package:noa/services/voice/pause_resume_turn_split.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

enum SmartTurnLabPhase { idle, listening, pausing, transcribing }

/// Isolated VAD + Smart Turn + Whisper. No LiveKit / agent / wake word.
class SmartTurnLabEngine extends ChangeNotifier {
  SmartTurnLabEngine({
    required this.registry,
    required this.whisperLanguage,
    required this.isSmartTurnReady,
  });

  static final _log = Logger('SmartTurnLab');
  static const _vadChunk = 512;
  static const _maxSamples = 480000;
  static const _hitchMs = 400;
  static const _postCommitWaitMs = 2500;

  final ModelRegistry registry;
  final String Function() whisperLanguage;
  final bool Function() isSmartTurnReady;

  SmartTurnPolicy? _policy;
  Timer? _uiThrottle;
  bool _processing = false;

  final List<double> _pcm = [];
  final List<double> _vadBuf = [];
  final List<int> _splitAt = [];
  final List<int> _pauseMsList = [];
  final List<String> logLines = [];

  SmartTurnLabPhase phase = SmartTurnLabPhase.idle;
  SmartTurnLabKnob knob = SmartTurnLabKnob.full;
  double lastVad = 0;
  double lastEot = 0;
  int silenceMs = 0;
  int voicedMs = 0;
  int bufferMs = 0;
  bool lastHold = false;
  bool wouldSplit = false;
  String status = 'Idle';
  SmartTurnLabTrial? lastTrial;

  DateTime? _pauseStartedAt;
  int _pauseStartSample = 0;
  bool _hadSpeech = false;
  bool _vadNeedsReset = true;
  bool _commitInFlight = false;
  Timer? _postCommitTimer;
  List<double> _clipA = [];
  int _commitSilenceMs = 0;
  bool _awaitingContinuation = false;
  bool _keptTalkingAfterCommit = false;

  bool get hybridKnobs => knob.isHybrid;

  bool get awaitingContinuation => _awaitingContinuation;

  int get commitSilenceMs => _commitSilenceMs;

  SmartTurnConfig get _config => knob.policyConfig;

  int get _splitMs => hybridKnobs
      ? PipelineConfig.pauseResumeSplitMsHybrid
      : PipelineConfig.pauseResumeSplitMs;

  void setKnob(SmartTurnLabKnob value) {
    if (knob == value) {
      return;
    }
    knob = value;
    _policy = null;
    if (phase == SmartTurnLabPhase.listening ||
        phase == SmartTurnLabPhase.pausing) {
      _ensurePolicy();
    }
    _notifyNow();
  }

  Future<void> prepare() async {
    await registry.ensureReady(ModelId.vad);
    await registry.ensureReady(ModelId.smartTurn);
    await registry.ensureReady(ModelId.whisper);
    final whisperOk = await registry.ensureWhisperReadyForInference();
    if (!whisperOk) {
      throw StateError('Whisper encoder not ready');
    }
  }

  void startListening() {
    _resetTurn(keepTrial: true);
    _ensurePolicy();
    phase = SmartTurnLabPhase.listening;
    status = 'Listening — say a thought, take a breath, keep talking if you were not done';
    _pushLog('LISTEN ${knob.shortLabel} knobs');
    _notifyNow();
  }

  void stop() {
    _postCommitTimer?.cancel();
    _postCommitTimer = null;
    _policy?.reset();
    _pcm.clear();
    _vadBuf.clear();
    _clipA = [];
    _awaitingContinuation = false;
    phase = SmartTurnLabPhase.idle;
    status = 'Idle';
    _notifyNow();
  }

  Future<void> commitNow() async {
    if (phase == SmartTurnLabPhase.idle ||
        phase == SmartTurnLabPhase.transcribing) {
      return;
    }
    await _seal(reason: 'manual');
  }

  void addPcm(List<double> samples) {
    if (phase == SmartTurnLabPhase.idle ||
        phase == SmartTurnLabPhase.transcribing) {
      return;
    }
    if (samples.isEmpty) {
      return;
    }
    _pcm.addAll(samples);
    if (_pcm.length > _maxSamples) {
      _pcm.removeRange(0, _pcm.length - _maxSamples);
    }
    _vadBuf.addAll(samples);
    unawaited(_pumpVad());
  }

  Future<void> _pumpVad() async {
    if (_processing) {
      return;
    }
    _processing = true;
    try {
      while (_vadBuf.length >= _vadChunk &&
          phase != SmartTurnLabPhase.idle &&
          phase != SmartTurnLabPhase.transcribing) {
        final chunk = _vadBuf.sublist(0, _vadChunk);
        _vadBuf.removeRange(0, _vadChunk);
        await _onVadFrame(chunk);
      }
    } finally {
      _processing = false;
    }
  }

  Future<void> _onVadFrame(List<double> chunk) async {
    final input = <String, dynamic>{'audio': qlipInferAudioInput(chunk)};
    if (_vadNeedsReset) {
      input['reset_state'] = true;
      _vadNeedsReset = false;
    }
    var prob = 0.0;
    try {
      final result = await QlipSdk.infer(
        modelName: ModelConstants.vadModelName,
        inputJson: input,
      );
      prob = (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
    } catch (e) {
      _log.warning('VAD infer failed: $e');
    }
    lastVad = prob;

    final isSilence = prob < PipelineConfig.vadNegThreshold;
    final voiced = !isSilence;
    if (voiced && prob >= PipelineConfig.vadThreshold) {
      voicedMs += PipelineConfig.vadFrameMs;
      _hadSpeech = true;
    }

    if (voiced) {
      if (_awaitingContinuation) {
        _keptTalkingAfterCommit = true;
        _postCommitTimer?.cancel();
        _postCommitTimer = null;
        status = 'Kept talking after COMMIT — jumpy. Pause to seal.';
      }
      _onSpeechResume();
      phase = SmartTurnLabPhase.listening;
      _pauseStartedAt = null;
      silenceMs = 0;
    } else if (_hadSpeech) {
      if (_pauseStartedAt == null) {
        _pauseStartedAt = DateTime.now();
        _pauseStartSample = _pcm.length;
      }
      silenceMs = DateTime.now().difference(_pauseStartedAt!).inMilliseconds;
      if (silenceMs >= _hitchMs) {
        phase = SmartTurnLabPhase.pausing;
      }
      _refreshWouldSplit();
      if (_awaitingContinuation) {
        _armPostCommitTimer();
      }
    }

    bufferMs = (_pcm.length * 1000 / SpeakerIdConstants.sampleRate).round();
    _ensurePolicy();
    _policy!.onFrame(
      voiced: voiced,
      voicedMs: voicedMs,
      bufferMs: bufferMs,
      holdOpen: false,
    );
    _notifySoon();
  }

  void _onSpeechResume() {
    final started = _pauseStartedAt;
    if (started == null || !_hadSpeech) {
      return;
    }
    final pauseMs = DateTime.now().difference(started).inMilliseconds;
    if (pauseMs < _hitchMs) {
      return;
    }
    _pauseMsList.add(pauseMs);
    _splitAt.add(_pauseStartSample);
    _refreshWouldSplit();
    _pushLog(
      'RESUME after ${pauseMs}ms · '
      'prodSplit=${wouldSplit ? 'YES' : 'NO'} · HOLD clip still open',
    );
    lastHold = true;
  }

  void _refreshWouldSplit() {
    final pauseMs = _pauseStartedAt == null
        ? (_pauseMsList.isEmpty ? 0 : _pauseMsList.last)
        : DateTime.now().difference(_pauseStartedAt!).inMilliseconds;
    wouldSplit = PauseResumeTurnSplit.shouldSplitOnResume(
      pauseMs: pauseMs,
      splitPauseMs: _splitMs,
      wakeHoldOpen: false,
      hasUtterance:
          _hadSpeech && _pcm.length >= PipelineConfig.minSpeechDurationSamples,
      windowSaturated:
          hybridKnobs && _pcm.length >= PipelineConfig.smartTurnWindowSamples,
      windowFullSplitMs: PipelineConfig.pauseResumeSplitMsHybridWindowFull,
    );
  }

  void _ensurePolicy() {
    if (_policy != null) {
      return;
    }
    _policy = SmartTurnPolicy(
      probe: (window) async {
        final ready = isSmartTurnReady();
        final verdict = await SmartTurnDetector.evaluateEndOfTurn(
          window,
          modelReady: ready,
        );
        if (verdict.vadFallback) {
          throw StateError('smart-turn unavailable');
        }
        final p = verdict.probability;
        if (p == null) {
          throw StateError('smart-turn missing probability');
        }
        return p;
      },
      windowProvider: () {
        const max = PipelineConfig.smartTurnWindowSamples;
        if (_pcm.length <= max) {
          return List<double>.of(_pcm);
        }
        return _pcm.sublist(_pcm.length - max);
      },
      config: () => _config,
    );
    _policy!.onVerdict = (prob, committed) {
      lastEot = prob;
      lastHold = !committed;
      _pushLog(
        '${committed ? 'COMMIT' : 'HOLD'} p=${prob.toStringAsFixed(3)} '
        'silence=${silenceMs}ms buf=${bufferMs}ms',
      );
      _notifyNow();
    };
    _policy!.onCommit = () {
      if (_awaitingContinuation) {
        unawaited(_seal(reason: 'smart-turn'));
        return;
      }
      _beginPostCommitWindow();
    };
  }

  void _beginPostCommitWindow() {
    if (_pcm.length < PipelineConfig.minSpeechDurationSamples) {
      status = 'Too short — keep talking';
      _notifyNow();
      return;
    }
    _clipA = List<double>.of(_pcm);
    _commitSilenceMs = silenceMs;
    _awaitingContinuation = true;
    _keptTalkingAfterCommit = false;
    _pcm.clear();
    _vadBuf.clear();
    _splitAt.add(_clipA.length);
    _policy?.reset();
    _hadSpeech = false;
    _pauseStartedAt = null;
    voicedMs = 0;
    silenceMs = 0;
    lastHold = false;
    phase = SmartTurnLabPhase.listening;
    status =
        'COMMIT ${_commitSilenceMs}ms — Noah would answer clip A now. '
        'Keep talking to prove jumpy.';
    _pushLog('COMMIT window ${_commitSilenceMs}ms — waiting for continuation');
    _armPostCommitTimer();
    _notifyNow();
  }

  void _armPostCommitTimer() {
    if (_postCommitTimer?.isActive ?? false) {
      return;
    }
    _postCommitTimer = Timer(
      const Duration(milliseconds: _postCommitWaitMs),
      () {
        if (!_awaitingContinuation || _commitInFlight) {
          return;
        }
        unawaited(_seal(reason: 'post-commit-quiet'));
      },
    );
  }

  Future<void> _seal({required String reason}) async {
    if (_commitInFlight || phase == SmartTurnLabPhase.transcribing) {
      return;
    }
    _postCommitTimer?.cancel();
    _postCommitTimer = null;
    final clipA = List<double>.of(_clipA);
    final clipB = List<double>.of(_pcm);
    final captured = <double>[...clipA, ...clipB];
    if (!_hadSpeech &&
        clipA.length < PipelineConfig.minSpeechDurationSamples &&
        captured.length < PipelineConfig.minSpeechDurationSamples) {
      status = 'Too short — keep talking';
      _notifyNow();
      return;
    }
    if (captured.length < PipelineConfig.minSpeechDurationSamples) {
      status = 'Too short — keep talking';
      _notifyNow();
      return;
    }
    _commitInFlight = true;
    _awaitingContinuation = false;
    phase = SmartTurnLabPhase.transcribing;
    status = 'Whisper + saving WAV…';
    final splits = List<int>.of(_splitAt);
    final pauses = List<int>.of(_pauseMsList);
    final prodSplit = wouldSplit || pauses.any((ms) => ms >= _splitMs);
    final commitMs = _commitSilenceMs;
    final keptTalking = _keptTalkingAfterCommit;
    _policy?.reset();
    _pcm.clear();
    _vadBuf.clear();
    _clipA = [];
    _notifyNow();

    String? combinedPath;
    try {
      combinedPath = await SmartTurnLabWav.writeWavFile(
        samples: captured,
        fileName:
            'smart-turn-${SmartTurnLabWav.fileStamp(DateTime.now())}-combined.wav',
      );
      status = 'WAV saved — Whisper…';
      _notifyNow();
      final combined = await _whisper(captured) ?? '';
      final ranges = SmartTurnLabClip.ranges(
        totalSamples: captured.length,
        splitAtSamples: splits,
      );
      final parts = <String>[];
      final slices = <SmartTurnLabSlice>[];
      var sliceIndex = 0;
      for (final range in ranges) {
        if (range.length < PipelineConfig.minSpeechDurationSamples) {
          continue;
        }
        final slice = captured.sublist(range.startSample, range.endSample);
        final text = await _whisper(slice);
        if (text != null && text.isNotEmpty) {
          parts.add(text);
        }
        sliceIndex++;
        slices.add(
          SmartTurnLabSlice(
            index: sliceIndex,
            pcm: slice,
            transcript: text ?? '',
            durationMs: (slice.length * 1000 / SpeakerIdConstants.sampleRate)
                .round(),
          ),
        );
      }
      lastTrial = await _trialWithAudio(
        reason: reason,
        combined: combined,
        parts: parts,
        pauses: pauses,
        captured: captured,
        slices: slices,
        prodSplit: prodSplit,
        existingCombinedPath: combinedPath,
        commitSilenceMs: commitMs,
        keptTalkingAfterCommit: keptTalking,
        postCommitTranscript:
            clipB.length >= PipelineConfig.minSpeechDurationSamples
            ? ((await _whisper(clipB)) ?? '')
            : '',
      );
      _pushLog(lastTrial!.shareText.replaceAll('\n', ' · '));
      _resetTurn(keepTrial: true);
      phase = SmartTurnLabPhase.listening;
      status = lastTrial!.wouldJumpIn
          ? 'JUMPY — Noah would have answered clip A'
          : (lastTrial!.diverged
                ? 'Whisper merged the two thoughts — try again'
                : (lastTrial!.mergedOneClip
                      ? 'One clip held across the pause — try again'
                      : 'Sealed — speak another pair'));
    } catch (e, st) {
      _log.warning('seal failed: $e\n$st');
      lastTrial ??= SmartTurnLabTrial(
        reason: reason,
        combinedTranscript: '',
        segmentTranscripts: const [],
        pauseMsList: pauses,
        durationMs: (captured.length * 1000 / SpeakerIdConstants.sampleRate)
            .round(),
        policyHybrid: hybridKnobs,
        wouldProductionSplit: prodSplit,
        combinedPcm: captured,
        combinedWavPath: combinedPath,
        commitSilenceMs: commitMs,
        keptTalkingAfterCommit: keptTalking,
      );
      status = combinedPath != null ? 'Whisper failed — WAV kept' : 'Error: $e';
      phase = SmartTurnLabPhase.listening;
      _resetTurn(keepTrial: true);
    } finally {
      _commitInFlight = false;
      _notifyNow();
    }
  }

  Future<SmartTurnLabTrial> _trialWithAudio({
    required String reason,
    required String combined,
    required List<String> parts,
    required List<int> pauses,
    required List<double> captured,
    required List<SmartTurnLabSlice> slices,
    required bool prodSplit,
    String? existingCombinedPath,
    int commitSilenceMs = 0,
    bool keptTalkingAfterCommit = false,
    String postCommitTranscript = '',
  }) async {
    final durationMs = (captured.length * 1000 / SpeakerIdConstants.sampleRate)
        .round();
    String? combinedPath = existingCombinedPath;
    String? notesPath;
    var savedSlices = slices;
    try {
      final stamp = SmartTurnLabWav.fileStamp(DateTime.now());
      combinedPath ??= await SmartTurnLabWav.writeWavFile(
        samples: captured,
        fileName: 'smart-turn-$stamp-combined.wav',
      );
      savedSlices = <SmartTurnLabSlice>[];
      for (final slice in slices) {
        String? path;
        try {
          path = await SmartTurnLabWav.writeWavFile(
            samples: slice.pcm,
            fileName: 'smart-turn-$stamp-slice-${slice.index}.wav',
          );
        } catch (e) {
          _log.warning('slice wav failed: $e');
        }
        savedSlices.add(
          SmartTurnLabSlice(
            index: slice.index,
            pcm: slice.pcm,
            transcript: slice.transcript,
            durationMs: slice.durationMs,
            wavPath: path,
          ),
        );
      }
      final draft = SmartTurnLabTrial(
        reason: reason,
        combinedTranscript: combined,
        segmentTranscripts: parts,
        pauseMsList: pauses,
        durationMs: durationMs,
        policyHybrid: hybridKnobs,
        wouldProductionSplit: prodSplit,
        combinedPcm: captured,
        combinedWavPath: combinedPath,
        slices: savedSlices,
        commitSilenceMs: commitSilenceMs,
        keptTalkingAfterCommit: keptTalkingAfterCommit,
        postCommitTranscript: postCommitTranscript,
      );
      notesPath = await SmartTurnLabWav.writeTextFile(
        text: draft.shareText,
        fileName: 'smart-turn-$stamp-notes.txt',
      );
    } catch (e) {
      _log.warning('audio save failed: $e');
    }
    return SmartTurnLabTrial(
      reason: reason,
      combinedTranscript: combined,
      segmentTranscripts: parts,
      pauseMsList: pauses,
      durationMs: durationMs,
      policyHybrid: hybridKnobs,
      wouldProductionSplit: prodSplit,
      combinedPcm: captured,
      combinedWavPath: combinedPath,
      slices: savedSlices,
      notesPath: notesPath,
      commitSilenceMs: commitSilenceMs,
      keptTalkingAfterCommit: keptTalkingAfterCommit,
      postCommitTranscript: postCommitTranscript,
    );
  }

  Future<String?> _whisper(List<double> audio) async {
    if (audio.isEmpty) {
      return null;
    }
    final ready = await registry.ensureWhisperReadyForInference();
    if (!ready) {
      throw StateError('Whisper encoder not ready');
    }
    final result = await QlipSdk.infer(
      modelName: ModelConstants.whisperModelName,
      inputJson: <String, dynamic>{
        'audio': qlipInferAudioInput(audio),
        'language': whisperLanguage(),
        'max_new_tokens': PipelineConfig.whisperMaxTokens,
      },
    );
    if (result.isEmpty) {
      return null;
    }
    final text = result.first['transcription'] as String?;
    if (text == null || text.trim().isEmpty) {
      return null;
    }
    return text.trim();
  }

  void _resetTurn({required bool keepTrial}) {
    _policy?.reset();
    _pcm.clear();
    _vadBuf.clear();
    _splitAt.clear();
    _pauseMsList.clear();
    _pauseStartedAt = null;
    _pauseStartSample = 0;
    _hadSpeech = false;
    _vadNeedsReset = true;
    voicedMs = 0;
    silenceMs = 0;
    bufferMs = 0;
    lastHold = false;
    wouldSplit = false;
    lastVad = 0;
    lastEot = 0;
    _postCommitTimer?.cancel();
    _postCommitTimer = null;
    _clipA = [];
    _commitSilenceMs = 0;
    _awaitingContinuation = false;
    _keptTalkingAfterCommit = false;
    if (!keepTrial) {
      lastTrial = null;
    }
  }

  void _pushLog(String line) {
    _log.info(line);
    logLines.insert(0, line);
    if (logLines.length > 20) {
      logLines.removeLast();
    }
  }

  void _notifySoon() {
    if (_uiThrottle?.isActive ?? false) {
      return;
    }
    _uiThrottle = Timer(const Duration(milliseconds: 80), notifyListeners);
  }

  void _notifyNow() {
    _uiThrottle?.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _uiThrottle?.cancel();
    _postCommitTimer?.cancel();
    _policy?.reset();
    super.dispose();
  }
}
