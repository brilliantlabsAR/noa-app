import 'package:noa/features/ai_models/models/pipeline_config.dart';

/// Probe the smart-turn model on a trailing audio window.
typedef SmartTurnProbeFn = Future<double> Function(List<double> window);

/// Knobs for [SmartTurnPolicy] —
/// `TuningParams`. One profile for full on-device and hybrid: the
/// verdict streak alone commits, with no breath floor, post-COMMIT hold or
/// buffer floor. A mid-sentence end is caught by the lexical veto instead.
class SmartTurnConfig {
  const SmartTurnConfig({
    this.eotThreshold = PipelineConfig.smartTurnEotThreshold,
    this.eotConfirmCount = PipelineConfig.smartTurnEotConfirmCount,
    this.eotHighConfidence = PipelineConfig.smartTurnEotHighConfidence,
    this.pauseTriggerMs = PipelineConfig.smartTurnPauseTriggerMs,
    this.reevalIntervalMs = PipelineConfig.smartTurnReevalIntervalMs,
    this.maxSilenceMs = PipelineConfig.smartTurnMaxSilenceMs,
    this.windowMs = 8000,
    this.minSpeechMs = PipelineConfig.smartTurnMinSpeechMs,
    this.minBufferMs = PipelineConfig.smartTurnMinBufferMs,
    this.probeTimeoutMs = PipelineConfig.smartTurnProbeTimeoutMs,
    this.onsetFrames = PipelineConfig.smartTurnOnsetFrames,
    this.adaptiveFloorP = PipelineConfig.smartTurnAdaptiveFloorP,
    this.adaptiveFloorMs = PipelineConfig.smartTurnAdaptiveFloorMs,
    this.lexicalFloorMs =
        PipelineConfig.smartTurnLexicalHoldEnabled &&
            PipelineConfig.smartTurnLexicalPreCommit
        ? PipelineConfig.smartTurnLexicalHoldFloorMs
        : 0,
  });

  final double eotThreshold;
  final int eotConfirmCount;
  final double eotHighConfidence;
  final int pauseTriggerMs;
  final int reevalIntervalMs;

  /// Silence floor: a pause this long is a turn boundary, whatever the model
  /// says.
  final int maxSilenceMs;
  final int windowMs;

  /// Minimum voiced audio before the model is consulted.
  final int minSpeechMs;

  /// Minimum capture before the model is consulted. Silence keeps counting
  /// toward [maxSilenceMs] below it, so a short clip can never hang.
  final int minBufferMs;

  /// A probe slower than this yields no verdict: the policy frees the
  /// single-flight slot so the next checkpoint can launch instead of stalling
  /// the ladder behind one slow inference. The late result is discarded.
  /// `0` disables.
  final int probeTimeoutMs;

  /// Consecutive voiced frames required before speech counts as resumed.
  /// `1` lets a single 32 ms spike reset the silence run; `2` ignores it at
  /// the cost of a 32 ms later reset on genuine resumption.
  final int onsetFrames;

  /// Adaptive floor: while the latest verdict in the current pause is at or
  /// above [adaptiveFloorP], the floor shrinks to [adaptiveFloorMs]. `0`
  /// disables.
  ///
  /// Noa deviation from the SDK (which keys on the pause's highest verdict):
  /// field 2026-09-23 "I am fine, could you please?" scored
  /// 0.12 → 0.64 → 0.64 → 0.03 → 0.01 and was cut at 1.2 s by the early 0.64
  /// although the model had since called it unfinished. A model that changes
  /// its mind now gets the full floor.
  final double adaptiveFloorP;
  final int adaptiveFloorMs;

  /// Pre-commit lexical check: when a verdict (or the
  /// adaptive floor) is about to commit, [SmartTurnPolicy.lexicalCheck] is
  /// consulted; a hold keeps the turn open for this much more silence instead
  /// of committing and re-opening. `0` disables the pre-commit check (the
  /// post-commit veto still applies).
  final int lexicalFloorMs;

  /// `eotHighConfidence >= 1.0` means the single-verdict bypass is disabled.
  /// Must be explicit: the int8 classifier's fp16 sigmoid can saturate to
  /// exactly 1.0, which would otherwise satisfy `prob >= 1.0` and skip the
  /// confirm streak (TheStage AppleSDK voice_assistant fix, 2026-09-14).
  bool get highConfidenceBypassEnabled => eotHighConfidence < 1.0;
}

/// Learned end-of-turn endpointing — TheStage AppleSDK voice_assistant
/// `SmartTurnPolicy` (eaaa928).
///
/// VAD is the cheap gate; the model runs only at a pause, single-flight, with
/// bounded re-eval and a probe timeout. Infer errors do **not** commit.
class SmartTurnPolicy {
  SmartTurnPolicy({
    required SmartTurnProbeFn probe,
    required List<double> Function() windowProvider,
    required SmartTurnConfig Function() config,
    this.frameMs = PipelineConfig.vadFrameMs,
  }) : _probe = probe,
       _windowProvider = windowProvider,
       _config = config;

  /// [lastCommitReason] values.
  static const String reasonVerdict = 'verdict';
  static const String reasonFloor = 'floor';
  static const String reasonAdaptiveFloor = 'adaptive-floor';
  static const String reasonLexicalFloor = 'lexical-floor';

  final SmartTurnProbeFn _probe;
  final List<double> Function() _windowProvider;
  final SmartTurnConfig Function() _config;
  final int frameMs;

  void Function()? onCommit;
  void Function(double prob, bool committed)? onVerdict;

  /// A probe was just handed to the model. Pair with the next [onVerdict]
  /// (single-flight) — [lastInferMs] is set before that callback fires.
  void Function()? onProbeLaunch;

  /// Diagnostics: a probe exceeded [SmartTurnConfig.probeTimeoutMs].
  void Function()? onProbeTimeout;

  /// Pre-commit lexical check. Called at the moment a verdict or the
  /// adaptive floor would commit; returns a hold reason when the transcript
  /// so far cannot be a finished turn (and that transcript is known to cover
  /// the speech end), `null` to let the commit through. The owner is
  /// responsible for "once per turn" and for only answering on text that
  /// covers the pause.
  String? Function()? lexicalCheck;

  /// Fired when [lexicalCheck] held a commit, with its reason.
  void Function(String reason)? onLexicalHold;

  /// Reason of the last pre-commit lexical hold (diagnostics).
  String lastLexicalHoldReason = '';

  /// Why the last [onCommit] fired — one of the `reason*` constants. Set
  /// before the callback runs.
  String lastCommitReason = '';

  /// Trailing silence at the moment of the last commit, in ms.
  int lastCommitSilenceMs = 0;

  /// Probes that timed out since the last [reset].
  int probeTimeouts = 0;

  DateTime? _launchedAt;
  int? _lastInferMs;

  /// Wall time of the most recent probe, launch → verdict (or timeout).
  int? get lastInferMs => _lastInferMs;

  int _silenceRun = 0;
  int _voicedRun = 0;
  int _positiveRun = 0;
  bool _inFlight = false;

  /// A checkpoint fell while a probe was in flight; launch as soon as the
  /// slot frees instead of waiting for the next checkpoint.
  bool _pendingEval = false;
  int _generation = 0;
  bool _committed = false;
  double? _lastProb;

  /// Latest verdict in the current pause (adaptive floor).
  double _pauseLatestProb = 0.0;

  /// After a commit the transcript vetoed ("…fly to"), the turn is re-opened
  /// with probes suppressed — the model would only repeat itself — and a
  /// short floor of its own. Cleared by resumed speech, commit or [reset].
  bool _lexicalHold = false;
  int _lexicalHoldFloorFrames = 0;

  bool get committed => _committed;

  bool get lexicalHoldActive => _lexicalHold;

  double? get lastProb => _lastProb;

  /// Contiguous trailing silence in ms (onset-debounced).
  int get silenceMs => _silenceRun * frameMs;

  void reset() {
    _silenceRun = 0;
    _voicedRun = 0;
    _positiveRun = 0;
    _inFlight = false;
    _pendingEval = false;
    _committed = false;
    _lastProb = null;
    _pauseLatestProb = 0.0;
    _lexicalHold = false;
    probeTimeouts = 0;
    _generation++;
  }

  /// Hold a commit that is about to happen: the transcript says the turn is
  /// not finished. Silence keeps counting from where it is, probes stop (the
  /// model would only repeat itself), and the turn commits on [floorMs] of
  /// FURTHER silence unless speech resumes.
  void _holdLexically(String reason, int floorMs) {
    _lexicalHold = true;
    _lexicalHoldFloorFrames = _silenceRun + _frames(floorMs);
    _positiveRun = 0;
    _pauseLatestProb = 0.0;
    _inFlight = false;
    _pendingEval = false;
    _generation++;
    lastLexicalHoldReason = reason;
    onLexicalHold?.call(reason);
  }

  /// True when the pre-commit check vetoed the commit that was due.
  bool _tryLexicalHold(SmartTurnConfig cfg) {
    if (cfg.lexicalFloorMs <= 0 || _lexicalHold) {
      return false;
    }
    final reason = lexicalCheck?.call();
    if (reason == null) {
      return false;
    }
    _holdLexically(reason, cfg.lexicalFloorMs);
    return true;
  }

  /// Re-open a just-committed turn under a lexical hold: silence counts from
  /// zero, probes are not launched, and the turn commits on [floorMs] of
  /// further silence unless speech resumes (which returns the policy to
  /// normal operation for the continued turn).
  void armLexicalHold({required int floorMs}) {
    _committed = false;
    _lexicalHold = true;
    _lexicalHoldFloorFrames = _frames(floorMs);
    _silenceRun = 0;
    _voicedRun = 0;
    _positiveRun = 0;
    _pauseLatestProb = 0.0;
    _inFlight = false;
    _pendingEval = false;
    _generation++;
  }

  /// Feed one VAD frame. [voiced] is a confident speech frame (SDK:
  /// `prob >= vadThreshold`), so silence counts from the last confident frame.
  void onFrame({
    required bool voiced,
    required int voicedMs,
    required int bufferMs,
    required bool holdOpen,
  }) {
    if (_committed) {
      return;
    }
    final cfg = _config();

    if (voiced) {
      _voicedRun++;
      final onset = cfg.onsetFrames < 1 ? 1 : cfg.onsetFrames;
      if (_voicedRun >= onset) {
        // Resumed speech voids any pause under evaluation.
        if (_silenceRun > 0 || _inFlight) {
          _generation++;
        }
        _positiveRun = 0;
        _silenceRun = 0;
        _pauseLatestProb = 0.0;
        _pendingEval = false;
        _lexicalHold = false;
        return;
      }
      // A one-frame spike below the onset debounce: fall through and treat
      // the frame as silence so the run keeps counting.
    } else {
      _voicedRun = 0;
    }

    // Wake hold / barge grace: this is not a turn boundary yet.
    if (holdOpen) {
      _silenceRun = 0;
      _pendingEval = false;
      return;
    }

    _silenceRun++;

    // Floor first: a pause this long IS a turn boundary, and checking it
    // before the model keeps the model from ever seeing an empty window.
    if (_silenceRun >= _frames(cfg.maxSilenceMs)) {
      _commit(reasonFloor);
      return;
    }
    if (_lexicalHold) {
      if (_silenceRun >= _lexicalHoldFloorFrames) {
        _commit(reasonLexicalFloor);
      }
      return;
    }
    // The model already called this pause "maybe done".
    if (cfg.adaptiveFloorP > 0 &&
        _pauseLatestProb >= cfg.adaptiveFloorP &&
        _silenceRun >= _frames(cfg.adaptiveFloorMs)) {
      if (!_tryLexicalHold(cfg)) {
        _commit(reasonAdaptiveFloor);
      }
      return;
    }
    // Too little audio to trust a probe. Silence keeps counting toward the
    // floor, so a short clip still ends.
    if (bufferMs < cfg.minBufferMs) {
      return;
    }
    if (voicedMs < cfg.minSpeechMs) {
      return;
    }
    if (!_shouldEvalNow(cfg)) {
      return;
    }
    if (_inFlight) {
      // Don't drop the checkpoint; run it the moment the slot frees.
      _pendingEval = true;
      return;
    }
    _launch(cfg);
  }

  bool _shouldEvalNow(SmartTurnConfig cfg) {
    final pastTrigger = _silenceRun - _frames(cfg.pauseTriggerMs);
    if (pastTrigger == 0) {
      return true;
    }
    final reeval = _frames(cfg.reevalIntervalMs, allowZero: true);
    return pastTrigger > 0 && reeval > 0 && pastTrigger % reeval == 0;
  }

  void _launch(SmartTurnConfig cfg) {
    final window = _windowProvider();
    if (window.isEmpty) {
      return;
    }
    _inFlight = true;
    _pendingEval = false;
    final generation = _generation;
    _launchedAt = DateTime.now();
    onProbeLaunch?.call();
    var future = _probe(window);
    if (cfg.probeTimeoutMs > 0) {
      future = future.timeout(
        Duration(milliseconds: cfg.probeTimeoutMs),
        onTimeout: () => double.nan,
      );
    }
    future.then(
      (prob) {
        if (prob.isNaN) {
          _onProbeTimedOut(generation);
          return;
        }
        _onVerdict(prob, generation, cfg);
      },
      onError: (_) {
        _inFlight = false;
        _relaunchIfPending();
      },
    );
  }

  void _stampInferMs() {
    final launched = _launchedAt;
    _lastInferMs = launched == null
        ? null
        : DateTime.now().difference(launched).inMilliseconds;
  }

  void _onProbeTimedOut(int generation) {
    _inFlight = false;
    _stampInferMs();
    probeTimeouts++;
    onProbeTimeout?.call();
    if (generation != _generation || _committed) {
      return;
    }
    _relaunchIfPending();
  }

  void _onVerdict(double prob, int generation, SmartTurnConfig cfg) {
    _inFlight = false;
    _stampInferMs();
    // Stale: the audio context changed, or the turn already ended.
    if (generation != _generation || _committed) {
      return;
    }
    _lastProb = prob;
    _pauseLatestProb = prob;
    if (prob >= cfg.eotThreshold) {
      _positiveRun++;
      // A single verdict suffices only when re-evaluation is disabled —
      // otherwise the confirm streak would be unreachable after one probe.
      final need = cfg.reevalIntervalMs > 0
          ? (cfg.eotConfirmCount < 1 ? 1 : cfg.eotConfirmCount)
          : 1;
      final confident =
          cfg.highConfidenceBypassEnabled && prob >= cfg.eotHighConfidence;
      if (confident || _positiveRun >= need) {
        onVerdict?.call(prob, true);
        if (!_tryLexicalHold(cfg)) {
          _commit(reasonVerdict);
        }
        return;
      }
      onVerdict?.call(prob, false);
    } else {
      _positiveRun = 0;
      onVerdict?.call(prob, false);
    }
    _relaunchIfPending();
  }

  /// A checkpoint that fell while the slot was busy runs now, against the
  /// current (longer) silence.
  void _relaunchIfPending() {
    if (!_pendingEval || _committed || _inFlight) {
      return;
    }
    _launch(_config());
  }

  void _commit(String reason) {
    _committed = true;
    lastCommitReason = reason;
    lastCommitSilenceMs = _silenceRun * frameMs;
    _silenceRun = 0;
    _positiveRun = 0;
    _pauseLatestProb = 0.0;
    _inFlight = false;
    _pendingEval = false;
    _lexicalHold = false;
    _generation++;
    onCommit?.call();
  }

  int _frames(int ms, {bool allowZero = false}) {
    final n = (ms / frameMs).round();
    if (allowZero) {
      return n < 0 ? 0 : n;
    }
    return n < 1 ? 1 : n;
  }
}
