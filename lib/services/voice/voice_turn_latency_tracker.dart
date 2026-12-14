import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/features/ai_models/services/turn_patience.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

final _log = Logger('VoiceTurnLatency');

/// Under 1 second: milliseconds. 1 second and up: seconds (one decimal if needed).
String formatVoiceLatencyDuration(int ms) {
  final absMs = ms.abs();
  if (absMs < 1000) {
    return '$ms ms';
  }
  final seconds = ms / 1000.0;
  final tenths = (seconds * 10).round() / 10;
  if (tenths == tenths.roundToDouble()) {
    return '${tenths.toStringAsFixed(0)} s';
  }
  return '${tenths.toStringAsFixed(1)} s';
}

int? _nonNegativeDeltaMs(DateTime? start, DateTime? end) {
  if (start == null || end == null) {
    return null;
  }
  final ms = end.difference(start).inMilliseconds;
  if (ms < 0) {
    return null;
  }
  return ms;
}

/// One row of the voice latency ladder. The ASCII box and the Developer Tools
/// panel both render [VoiceTurnLatencyRecord.voiceRows], so a label, value or
/// note can never differ between the two.
@immutable
class VoiceLatencyRow {
  const VoiceLatencyRow(
    this.label,
    this.ms, {
    this.note = '',
    this.section = false,
  });

  final String label;
  final int? ms;
  final String note;

  /// First row of a new stage (the panel draws a divider above it).
  final bool section;
}

/// Milestone timestamps and calculated latency breakdown for a single voice turn.
@immutable
/// How the user's side of the turn arrived.
enum VoiceTurnInput { voice, text }

class VoiceTurnLatencyRecord {
  const VoiceTurnLatencyRecord({
    required this.turnIndex,
    required this.startedAt,
    required this.mode,
    required this.device,
    required this.route,
    this.inputKind = VoiceTurnInput.voice,
    this.userInputAt,
    this.userSpeechStartAt,
    this.userSpeechEndEotAt,
    this.lastVoicedAt,
    this.silenceStartedAt,
    this.vadSilenceConfirmedAt,
    this.smartTurnLaunchAts = const [],
    this.smartTurnInferMs = const [],
    this.whisperSnapshotStartAt,
    this.whisperSnapshotEndAt,
    this.smartTurnVerdictAts = const [],
    this.smartTurnVerdicts = const [],
    this.smartTurnSealedOnVerdict = false,
    this.eotClassifiedAt,
    this.eotCommitSilenceMs,
    this.eotPolicyReason,
    this.eotPatienceLevel,
    this.smartTurnProbeTimeouts = 0,
    this.policySpeechProb,
    this.commitVetoes = 0,
    this.lastVetoKind,
    this.vetoCarriedSamples = 0,
    this.splitAt,
    this.splitPauseMs,
    this.splitSoftTailMs,
    this.heldTextReadyAt,
    this.hybridCommitSentAt,
    this.hybridCommitAckAt,
    this.eotReason = 'unknown',
    this.sttFinishCalledAt,
    this.sttInferStartAt,
    this.sttInferEndAt,
    this.sttServedFromSnapshot = false,
    this.sttSource,
    this.sttPath,
    this.sttStreamedSamples,
    this.whisperSnapshotSkipReason,
    this.sttPromptText,
    this.sttAudioSamples,
    this.chatDispatchedAt,
    this.agentAckAt,
    this.agentFirstTokenAt,
    this.agentFirstTokenText,
    this.agentReplyDoneAt,
    this.serverLlmTtftMs,
    this.serverLlmTtltMs,
    this.serverReplyTtfbMs,
    this.serverReplyTtlbMs,
    this.ttsInferStartAt,
    this.ttsFirstChunkAt,
    this.ttsFirstChunkSamples,
    this.hardwarePlayoutStartAt,
    this.playbackCompleteAt,
    this.playbackTotalSamples,
    this.playbackTokSec,
  });

  final int turnIndex;
  final DateTime startedAt;
  final VoiceSessionMode mode;
  final String device;
  final String route;

  /// Voice turns run the whole mic → EOT → Whisper ladder; typed turns start
  /// at the chat box and skip straight to the cloud rows.
  final VoiceTurnInput inputKind;

  /// Typed turns: when the user submitted the text (chat box → sendChatText).
  final DateTime? userInputAt;

  bool get isTextTurn => inputKind == VoiceTurnInput.text;

  // Milestone timestamps
  final DateTime? userSpeechStartAt;

  /// When the turn ended (the finish started), not when the user stopped
  /// talking — the whole EOT decision has already elapsed here.
  final DateTime? userSpeechEndEotAt;

  /// The policy's last confident speech frame ([policySpeechProb] and above,
  /// onset-debounced) — the user's last word on the clock the decision used.
  /// [userSpeechEndEotAt] minus this is what the EOT decision cost.
  final DateTime? lastVoicedAt;

  /// First frame of the policy silence run that ended the turn.
  final DateTime? silenceStartedAt;

  /// The silence run reached 4 frames (128 ms nominal after
  /// [silenceStartedAt]; the difference is VAD queue lag).
  final DateTime? vadSilenceConfirmedAt;

  /// Every Smart Turn probe launch this turn.
  final List<DateTime> smartTurnLaunchAts;

  /// Per verdict (parallel to [smartTurnVerdicts]): that probe's
  /// launch → verdict ms, null when the policy could not pair it.
  final List<int?> smartTurnInferMs;

  /// The Whisper pass taken after speech ended (runs during the silence
  /// wait, concurrent with Smart Turn — not on the ladder's critical path).
  final DateTime? whisperSnapshotStartAt;
  final DateTime? whisperSnapshotEndAt;

  /// Every Smart Turn probe result this turn: when it landed (not launch)
  /// and its probability, parallel lists. Rows 5/6 use only the results of
  /// the silence run that ended the turn — see [smartTurnFinalRunVerdicts].
  final List<DateTime> smartTurnVerdictAts;
  final List<double> smartTurnVerdicts;

  /// True when the sealing verdict itself committed; false when COMMIT came
  /// from the silence floor catching up or the ceiling.
  final bool smartTurnSealedOnVerdict;

  /// The Smart Turn policy said COMMIT (null when a fallback ended the turn).
  final DateTime? eotClassifiedAt;

  /// Policy silence run at COMMIT, and which rule sealed it (`verdict`,
  /// `floor`, `adaptive-floor`, `lexical-floor`).
  final int? eotCommitSilenceMs;
  final String? eotPolicyReason;

  /// Developer Tools "Turn patience" level the policy ran at.
  final int? eotPatienceLevel;

  /// Probes that exceeded the probe timeout this turn.
  final int smartTurnProbeTimeouts;

  /// Speech bar the policy counted silence against (0.8 phone, 0.5 Halo).
  final double? policySpeechProb;

  /// Times a COMMIT was vetoed and the turn reopened, and the last rule
  /// (`lexical` / `wake-phrase`). [vetoCarriedSamples] is the audio
  /// transcribed before the veto, so the utterance length stays whole.
  final int commitVetoes;
  final String? lastVetoKind;
  final int vetoCarriedSamples;

  /// Pause-resume split (full on-device): when it fired and what it saw.
  final DateTime? splitAt;
  final int? splitPauseMs;
  final int? splitSoftTailMs;

  /// Clip A transcribed and held.
  final DateTime? heldTextReadyAt;

  /// Hybrid `commit_turn` RPC.
  final DateTime? hybridCommitSentAt;
  final DateTime? hybridCommitAckAt;

  final String eotReason;

  /// `finishTranscribeAndSend` entered (past its guards). COMMIT → this is the
  /// true dispatch cost; this → [sttInferStartAt] is finish waiting on an
  /// in-flight pause snapshot.
  final DateTime? sttFinishCalledAt;
  final DateTime? sttInferStartAt;
  final DateTime? sttInferEndAt;

  /// Finish served the pause-snapshot text — no Whisper ran after COMMIT.
  final bool sttServedFromSnapshot;

  /// Where the final text came from: `stream`, `stream-timeout`, `snapshot`,
  /// `cached`, `inflight`, `fresh`, `fresh-after-stream`.
  final String? sttSource;

  /// How Whisper ran during the turn: `stream` or `speculative` (null on
  /// hybrid — cloud STT).
  final String? sttPath;

  /// Samples the live Whisper stream received before COMMIT.
  final int? sttStreamedSamples;

  /// Why the pause snapshot did not run, when it did not.
  final String? whisperSnapshotSkipReason;
  final String? sttPromptText;
  final int? sttAudioSamples;
  final DateTime? chatDispatchedAt;

  /// `lk.agent.state` flipped to `thinking` — the agent has picked up the
  /// turn. Everything before this is transport plus whatever the agent was
  /// doing before it looked at our message.
  final DateTime? agentAckAt;
  final DateTime? agentFirstTokenAt;
  final String? agentFirstTokenText;

  /// `lk.chat` final — the whole reply has landed.
  final DateTime? agentReplyDoneAt;

  /// Server-reported `turn_metrics`, in ms. Measured on the agent from its own
  /// turn start, so they do not include transport in either direction.
  final int? serverLlmTtftMs;
  final int? serverLlmTtltMs;
  final int? serverReplyTtfbMs;
  final int? serverReplyTtlbMs;
  final DateTime? ttsInferStartAt;
  final DateTime? ttsFirstChunkAt;
  final int? ttsFirstChunkSamples;
  final DateTime? hardwarePlayoutStartAt;
  final DateTime? playbackCompleteAt;
  final int? playbackTotalSamples;
  final double? playbackTokSec;

  static const int _pcmSampleRateHz = 16000;

  /// Clock vs Whisper PCM: if wall-clock utterance is this much longer than
  /// the clip, the start timestamp leaked from an earlier capturing/WW onset.
  static const int _utteranceClockSlackMs = 2000;

  /// Clock under 1/4 of the Whisper clip means T0 was stamped late.
  static const int _utteranceClockShortRatio = 4;

  /// True once this turn has already been sent to the agent — the next user
  /// utterance must open a new [VoiceTurnLatencyRecord].
  bool get isSealedForNextUtterance {
    return chatDispatchedAt != null ||
        agentFirstTokenAt != null ||
        ttsInferStartAt != null;
  }

  // ── Calculated Deltas (in ms) ──────────────────────────────────────────────

  /// Whisper clip length at 16 kHz (the audio actually transcribed).
  int? get userSpeechDurationFromPcmMs {
    final samples = sttAudioSamples;
    if (samples == null || samples <= 0) {
      return null;
    }
    return (samples / _pcmSampleRateHz * 1000).round();
  }

  /// Duration of user speech from onset to EOT.
  ///
  /// Prefers PCM when wall-clock is wildly longer than the Whisper clip
  /// (capturing WW onset reused as T0, or a turn that was never reset).
  int? get userSpeechDurationMs {
    final fromPcm = userSpeechDurationFromPcmMs;
    // Measure to the last voiced frame, not to COMMIT — otherwise the EOT
    // ladder is counted as if the user were still talking.
    final fromClock = _nonNegativeDeltaMs(
      userSpeechStartAt,
      lastVoicedAt ?? userSpeechEndEotAt,
    );
    if (fromPcm != null &&
        fromClock != null &&
        fromClock > fromPcm + _utteranceClockSlackMs) {
      return fromPcm;
    }
    // Barge-seeded turn: T0 is stamped at barge accept, after the user already
    // spoke into the prefill clip, so the clock reads 2–50 ms on a 2 s clip.
    if (fromPcm != null &&
        fromClock != null &&
        fromClock * _utteranceClockShortRatio < fromPcm) {
      return fromPcm;
    }
    return fromClock ?? fromPcm;
  }

  /// What the EOT decision cost: last word → turn ended. This is the slice
  /// [turnaroundLatencyMs] cannot see, because EOT is stamped after it.
  int? get eotLadderMs => _nonNegativeDeltaMs(lastVoicedAt, userSpeechEndEotAt);

  // ── [eotLadderMs] split into its real pieces ────────────────────────────

  /// Last confident frame → first frame of the silence run: one frame plus
  /// VAD queue lag.
  int? get lastWordToSilenceMs =>
      _nonNegativeDeltaMs(lastVoicedAt, silenceStartedAt);

  /// Silence run start → 4 silent frames (nominal 128 ms).
  int? get vadSilenceToConfirmedMs =>
      _nonNegativeDeltaMs(silenceStartedAt, vadSilenceConfirmedAt);

  /// Silence run start → COMMIT: how long the decision itself waited. Uses
  /// the turn end when a fallback (cap, watchdog, stale) sealed it.
  int? get silenceToCommitMs => _nonNegativeDeltaMs(
    silenceStartedAt,
    eotClassifiedAt ?? userSpeechEndEotAt,
  );

  /// First probe launched in the silence run that ended the turn.
  DateTime? get smartTurnFirstLaunchAt {
    final start = silenceStartedAt;
    for (final t in smartTurnLaunchAts) {
      if (start == null || !t.isBefore(start)) {
        return t;
      }
    }
    return null;
  }

  /// Index of the first verdict from the silence run that ended the turn:
  /// the first one landing at or after [smartTurnFirstLaunchAt]. Probes from
  /// an earlier hitch in the same utterance are dropped. No launch data at
  /// all keeps every verdict (hand-built fixtures).
  int get _finalRunVerdictStart {
    if (smartTurnLaunchAts.isEmpty || smartTurnVerdictAts.isEmpty) {
      return 0;
    }
    final launch = smartTurnFirstLaunchAt;
    if (launch == null) {
      return smartTurnVerdictAts.length;
    }
    for (var i = 0; i < smartTurnVerdictAts.length; i++) {
      if (!smartTurnVerdictAts[i].isBefore(launch)) {
        return i;
      }
    }
    return smartTurnVerdictAts.length;
  }

  /// Verdicts from the final silence run only (see [_finalRunVerdictStart]).
  List<DateTime> get smartTurnFinalRunVerdictAts =>
      smartTurnVerdictAts.skip(_finalRunVerdictStart).toList();
  List<double> get smartTurnFinalRunVerdicts =>
      smartTurnVerdicts.skip(_finalRunVerdictStart).toList();
  List<int> get smartTurnFinalRunInferMs =>
      smartTurnInferMs.skip(_finalRunVerdictStart).whereType<int>().toList();

  DateTime? get smartTurnFirstVerdictAt =>
      smartTurnFinalRunVerdictAts.firstOrNull;
  DateTime? get smartTurnLastVerdictAt =>
      smartTurnFinalRunVerdictAts.lastOrNull;

  /// Silence run start → Smart Turn first launched (nominal 256 ms trigger).
  int? get vadToSmartTurnLaunchMs =>
      _nonNegativeDeltaMs(silenceStartedAt, smartTurnFirstLaunchAt);

  /// First launch → first verdict: one inference.
  int? get smartTurnFirstInferMs =>
      _nonNegativeDeltaMs(smartTurnFirstLaunchAt, smartTurnFirstVerdictAt);

  int? get smartTurnAvgInferMs {
    final ms = smartTurnFinalRunInferMs;
    if (ms.isEmpty) {
      return null;
    }
    return (ms.reduce((a, b) => a + b) / ms.length).round();
  }

  /// Silence run start → first Smart Turn result (pause trigger + inference).
  int? get silenceToFirstVerdictMs =>
      _nonNegativeDeltaMs(silenceStartedAt, smartTurnFirstVerdictAt);

  /// The pause snapshot counts only when it ran in the silence run that
  /// ended the turn, or when finish actually served its text. A snapshot
  /// from an earlier hitch in the same utterance is not row 9.
  bool get _snapshotInFinalRun {
    final start = whisperSnapshotStartAt;
    if (start == null) {
      return false;
    }
    if (sttServedFromSnapshot) {
      return true;
    }
    final silence = silenceStartedAt;
    return silence == null || !start.isBefore(silence);
  }

  /// Whisper pause snapshot: when it started after silence, and how long.
  int? get whisperSnapshotOffsetMs => _snapshotInFinalRun
      ? _nonNegativeDeltaMs(silenceStartedAt, whisperSnapshotStartAt)
      : null;
  int? get whisperSnapshotMs => _snapshotInFinalRun
      ? _nonNegativeDeltaMs(whisperSnapshotStartAt, whisperSnapshotEndAt)
      : null;

  /// First → last Smart Turn result: probes spent before it made up its mind.
  int? get smartTurnDeliberationMs =>
      _nonNegativeDeltaMs(smartTurnFirstVerdictAt, smartTurnLastVerdictAt);

  /// Last result → COMMIT classified: the silence floor (or ceiling) wait.
  int? get verdictToClassifiedMs =>
      _nonNegativeDeltaMs(smartTurnLastVerdictAt, eotClassifiedAt);

  /// COMMIT classified → the turn actually ended: async dispatch only (there
  /// is no post-COMMIT hold).
  int? get classifiedToEotMs =>
      _nonNegativeDeltaMs(eotClassifiedAt, userSpeechEndEotAt);

  /// The split that belongs to the silence run that ended the turn. A split
  /// the user talked through (clip B resumed) is an earlier hitch, not
  /// rows 10–12 of this turn.
  DateTime? get _finalRunSplitAt {
    final split = splitAt;
    final silence = silenceStartedAt;
    if (split == null || (silence != null && split.isBefore(silence))) {
      return null;
    }
    return split;
  }

  /// Silence run start → pause-resume split fired.
  int? get silenceToSplitMs =>
      _nonNegativeDeltaMs(silenceStartedAt, _finalRunSplitAt);

  /// Split → clip A text held (Whisper, or the pause snapshot).
  int? get splitToHeldTextMs =>
      _nonNegativeDeltaMs(_finalRunSplitAt, heldTextReadyAt);

  /// Clip A held → turn ended (the held-clip early commit).
  int? get heldTextToCommitMs => _finalRunSplitAt == null
      ? null
      : _nonNegativeDeltaMs(heldTextReadyAt, userSpeechEndEotAt);

  /// Hybrid: turn ended → `commit_turn` sent (manual-turn sync + uplink
  /// flush). Not part of the RPC round trip below.
  int? get hybridCommitDispatchMs =>
      _nonNegativeDeltaMs(userSpeechEndEotAt, hybridCommitSentAt);

  /// Hybrid `commit_turn` round trip.
  int? get hybridCommitTurnMs =>
      _nonNegativeDeltaMs(hybridCommitSentAt, hybridCommitAckAt);

  double? get smartTurnSealProb => smartTurnFinalRunVerdicts.lastOrNull;

  /// Dispatch overhead only: COMMIT → Whisper inference start. Near zero by
  /// construction — a large value means the STT finish path was blocked.
  int? get eotToSttDispatchMs {
    return _nonNegativeDeltaMs(
      userSpeechEndEotAt,
      sttFinishCalledAt ?? sttInferStartAt,
    );
  }

  /// Finish entered → text decided: the wait for an in-flight pause snapshot
  /// (zero when nothing was in flight).
  int? get sttAwaitSnapshotMs =>
      _nonNegativeDeltaMs(sttFinishCalledAt, sttInferStartAt);

  /// On-device Whisper execution time.
  int? get sttDurationMs {
    return _nonNegativeDeltaMs(sttInferStartAt, sttInferEndAt);
  }

  /// Local dispatch overhead: Whisper finished → lk.chat actually published.
  ///
  /// Covers `ensureAttention` (a no-op when the agent is already conversing)
  /// and the publish itself. Near zero normally; seconds here means the
  /// transport was down and `ensure` sat in its 3 s wait — which would
  /// otherwise be misread as the cloud being slow.
  int? get webRtcDispatchMs {
    return _nonNegativeDeltaMs(sttInferEndAt, chatDispatchedAt);
  }

  /// Cloud time to first token: lk.chat on the wire → first reply token.
  ///
  /// Network transit + agent pipeline + generation. Not generation alone.
  int? get cloudLlmTtftMs {
    final start = chatDispatchedAt ?? sttInferEndAt;
    return _nonNegativeDeltaMs(start, agentFirstTokenAt);
  }

  // ── Typed turns ─────────────────────────────────────────────────────────

  /// Chat box submit → lk.chat on the wire: attention ack + output mode +
  /// publish. Local overhead before the cloud sees anything.
  int? get typedToDispatchMs =>
      _nonNegativeDeltaMs(userInputAt, chatDispatchedAt);

  /// Submit → first reply token: what the user waits before text appears.
  int? get typedToFirstTokenMs =>
      _nonNegativeDeltaMs(userInputAt, agentFirstTokenAt);

  /// Submit → complete reply.
  int? get typedToReplyDoneMs =>
      _nonNegativeDeltaMs(userInputAt, agentReplyDoneAt);

  // ── [cloudLlmTtftMs] split into its real pieces ─────────────────────────

  /// lk.chat on the wire → agent flips to `thinking`. Uplink plus whatever
  /// the agent finishes first (in the field this tracked `set_output_mode`
  /// completing to within 8 ms on every turn).
  int? get dispatchToAgentAckMs =>
      _nonNegativeDeltaMs(chatDispatchedAt, agentAckAt);

  /// Agent-side: first LLM token → first reply byte published. Time the agent
  /// spends *after* the model has started answering and before it lets us
  /// have any of it. Zero means it streamed immediately.
  int? get serverPostLlmMs {
    final ttft = serverLlmTtftMs;
    final ttfb = serverReplyTtfbMs;
    if (ttft == null || ttfb == null) {
      return null;
    }
    return ttfb - ttft < 0 ? 0 : ttfb - ttft;
  }

  /// What is left of [cloudLlmTtftMs] once the ack and the server's own
  /// reply_ttfb are removed: downlink transit plus clock skew between the
  /// `thinking` attribute and the agent's real turn start. Can only be
  /// derived when all three are present.
  int? get replyTransitMs {
    final total = cloudLlmTtftMs;
    final ack = dispatchToAgentAckMs;
    final ttfb = serverReplyTtfbMs;
    if (total == null || ack == null || ttfb == null) {
      return null;
    }
    final rest = total - ack - ttfb;
    return rest < 0 ? 0 : rest;
  }

  /// First reply token → first sentence handed to on-device TTS. The streamer
  /// buffers to a sentence boundary; seconds here means a boundary never
  /// came and the tail flush timer fired instead.
  int? get firstTokenToTtsStartMs =>
      _nonNegativeDeltaMs(agentFirstTokenAt, ttsInferStartAt);

  /// First reply token → `lk.chat` final.
  int? get replyStreamMs =>
      _nonNegativeDeltaMs(agentFirstTokenAt, agentReplyDoneAt);

  /// On-device TTS time to synthesize the first audio chunk.
  int? get ttsFirstChunkMs {
    return _nonNegativeDeltaMs(ttsInferStartAt, ttsFirstChunkAt);
  }

  /// Hardware playout delay (time from first synthesized chunk to hardware buffer write/BLE transmission).
  int? get hardwarePlayoutDelayMs {
    return _nonNegativeDeltaMs(ttsFirstChunkAt, hardwarePlayoutStartAt);
  }

  /// ★ THE GOLD STANDARD METRIC:
  /// Turnaround Latency = Elapsed time from user stopping speech (EOT) to hearing speech out of speaker.
  int? get turnaroundLatencyMs {
    final eot = userSpeechEndEotAt;
    final playout = hardwarePlayoutStartAt ?? ttsFirstChunkAt;
    return _nonNegativeDeltaMs(eot, playout);
  }

  /// ★ What the user actually experiences: last word → first audio.
  ///
  /// [turnaroundLatencyMs] starts at COMMIT and so under-reports by the whole
  /// EOT ladder. Prefer this number when judging perceived latency.
  int? get trueTurnaroundMs {
    final playout = hardwarePlayoutStartAt ?? ttsFirstChunkAt;
    return _nonNegativeDeltaMs(lastVoicedAt, playout);
  }

  /// Total spoken agent audio playback duration.
  int? get agentPlaybackDurationMs {
    if (hardwarePlayoutStartAt == null || playbackCompleteAt == null) {
      if (playbackTotalSamples != null && playbackTotalSamples! > 0) {
        return (playbackTotalSamples! / _pcmSampleRateHz * 1000).round();
      }
      return null;
    }
    return playbackCompleteAt!
        .difference(hardwarePlayoutStartAt!)
        .inMilliseconds;
  }

  VoiceTurnLatencyRecord copyWith({
    DateTime? userSpeechStartAt,
    DateTime? userSpeechEndEotAt,
    DateTime? lastVoicedAt,
    DateTime? silenceStartedAt,
    DateTime? vadSilenceConfirmedAt,
    List<DateTime>? smartTurnLaunchAts,
    List<int?>? smartTurnInferMs,
    DateTime? whisperSnapshotStartAt,
    DateTime? whisperSnapshotEndAt,
    List<DateTime>? smartTurnVerdictAts,
    List<double>? smartTurnVerdicts,
    bool? smartTurnSealedOnVerdict,
    DateTime? eotClassifiedAt,
    int? eotCommitSilenceMs,
    String? eotPolicyReason,
    int? eotPatienceLevel,
    int? smartTurnProbeTimeouts,
    double? policySpeechProb,
    DateTime? splitAt,
    int? splitPauseMs,
    int? splitSoftTailMs,
    DateTime? heldTextReadyAt,
    DateTime? hybridCommitSentAt,
    DateTime? hybridCommitAckAt,
    String? eotReason,
    DateTime? sttFinishCalledAt,
    DateTime? sttInferStartAt,
    DateTime? sttInferEndAt,
    bool? sttServedFromSnapshot,
    String? sttSource,
    String? sttPath,
    int? sttStreamedSamples,
    String? whisperSnapshotSkipReason,
    String? sttPromptText,
    int? sttAudioSamples,
    DateTime? chatDispatchedAt,
    DateTime? agentAckAt,
    DateTime? agentFirstTokenAt,
    String? agentFirstTokenText,
    DateTime? agentReplyDoneAt,
    int? serverLlmTtftMs,
    int? serverLlmTtltMs,
    int? serverReplyTtfbMs,
    int? serverReplyTtlbMs,
    DateTime? ttsInferStartAt,
    DateTime? ttsFirstChunkAt,
    int? ttsFirstChunkSamples,
    DateTime? hardwarePlayoutStartAt,
    DateTime? playbackCompleteAt,
    int? playbackTotalSamples,
    double? playbackTokSec,
  }) {
    return VoiceTurnLatencyRecord(
      turnIndex: turnIndex,
      startedAt: startedAt,
      mode: mode,
      device: device,
      route: route,
      inputKind: inputKind,
      userInputAt: userInputAt,
      userSpeechStartAt: userSpeechStartAt ?? this.userSpeechStartAt,
      userSpeechEndEotAt: userSpeechEndEotAt ?? this.userSpeechEndEotAt,
      lastVoicedAt: lastVoicedAt ?? this.lastVoicedAt,
      silenceStartedAt: silenceStartedAt ?? this.silenceStartedAt,
      vadSilenceConfirmedAt:
          vadSilenceConfirmedAt ?? this.vadSilenceConfirmedAt,
      smartTurnLaunchAts: smartTurnLaunchAts ?? this.smartTurnLaunchAts,
      smartTurnInferMs: smartTurnInferMs ?? this.smartTurnInferMs,
      whisperSnapshotStartAt:
          whisperSnapshotStartAt ?? this.whisperSnapshotStartAt,
      whisperSnapshotEndAt: whisperSnapshotEndAt ?? this.whisperSnapshotEndAt,
      smartTurnVerdictAts: smartTurnVerdictAts ?? this.smartTurnVerdictAts,
      smartTurnVerdicts: smartTurnVerdicts ?? this.smartTurnVerdicts,
      smartTurnSealedOnVerdict:
          smartTurnSealedOnVerdict ?? this.smartTurnSealedOnVerdict,
      eotClassifiedAt: eotClassifiedAt ?? this.eotClassifiedAt,
      eotCommitSilenceMs: eotCommitSilenceMs ?? this.eotCommitSilenceMs,
      eotPolicyReason: eotPolicyReason ?? this.eotPolicyReason,
      eotPatienceLevel: eotPatienceLevel ?? this.eotPatienceLevel,
      smartTurnProbeTimeouts:
          smartTurnProbeTimeouts ?? this.smartTurnProbeTimeouts,
      policySpeechProb: policySpeechProb ?? this.policySpeechProb,
      commitVetoes: commitVetoes,
      lastVetoKind: lastVetoKind,
      vetoCarriedSamples: vetoCarriedSamples,
      splitAt: splitAt ?? this.splitAt,
      splitPauseMs: splitPauseMs ?? this.splitPauseMs,
      splitSoftTailMs: splitSoftTailMs ?? this.splitSoftTailMs,
      heldTextReadyAt: heldTextReadyAt ?? this.heldTextReadyAt,
      hybridCommitSentAt: hybridCommitSentAt ?? this.hybridCommitSentAt,
      hybridCommitAckAt: hybridCommitAckAt ?? this.hybridCommitAckAt,
      eotReason: eotReason ?? this.eotReason,
      sttFinishCalledAt: sttFinishCalledAt ?? this.sttFinishCalledAt,
      sttInferStartAt: sttInferStartAt ?? this.sttInferStartAt,
      sttInferEndAt: sttInferEndAt ?? this.sttInferEndAt,
      sttServedFromSnapshot:
          sttServedFromSnapshot ?? this.sttServedFromSnapshot,
      sttSource: sttSource ?? this.sttSource,
      sttPath: sttPath ?? this.sttPath,
      sttStreamedSamples: sttStreamedSamples ?? this.sttStreamedSamples,
      whisperSnapshotSkipReason:
          whisperSnapshotSkipReason ?? this.whisperSnapshotSkipReason,
      sttPromptText: sttPromptText ?? this.sttPromptText,
      sttAudioSamples: sttAudioSamples ?? this.sttAudioSamples,
      chatDispatchedAt: chatDispatchedAt ?? this.chatDispatchedAt,
      agentAckAt: agentAckAt ?? this.agentAckAt,
      agentFirstTokenAt: agentFirstTokenAt ?? this.agentFirstTokenAt,
      agentFirstTokenText: agentFirstTokenText ?? this.agentFirstTokenText,
      agentReplyDoneAt: agentReplyDoneAt ?? this.agentReplyDoneAt,
      serverLlmTtftMs: serverLlmTtftMs ?? this.serverLlmTtftMs,
      serverLlmTtltMs: serverLlmTtltMs ?? this.serverLlmTtltMs,
      serverReplyTtfbMs: serverReplyTtfbMs ?? this.serverReplyTtfbMs,
      serverReplyTtlbMs: serverReplyTtlbMs ?? this.serverReplyTtlbMs,
      ttsInferStartAt: ttsInferStartAt ?? this.ttsInferStartAt,
      ttsFirstChunkAt: ttsFirstChunkAt ?? this.ttsFirstChunkAt,
      ttsFirstChunkSamples: ttsFirstChunkSamples ?? this.ttsFirstChunkSamples,
      hardwarePlayoutStartAt:
          hardwarePlayoutStartAt ?? this.hardwarePlayoutStartAt,
      playbackCompleteAt: playbackCompleteAt ?? this.playbackCompleteAt,
      playbackTotalSamples: playbackTotalSamples ?? this.playbackTotalSamples,
      playbackTokSec: playbackTokSec ?? this.playbackTokSec,
    );
  }

  /// The COMMIT did not end the turn after all (a commit veto, barge grace,
  /// or agent audio still live). Every EOT and STT stamp is cleared so the
  /// real end records cleanly; what the user said so far is kept. [vetoKind]
  /// counts a veto and carries its transcribed audio into the utterance.
  VoiceTurnLatencyRecord reopened({String? vetoKind}) {
    final vetoed = vetoKind != null;
    return VoiceTurnLatencyRecord(
      turnIndex: turnIndex,
      startedAt: startedAt,
      mode: mode,
      device: device,
      route: route,
      inputKind: inputKind,
      userInputAt: userInputAt,
      userSpeechStartAt: userSpeechStartAt,
      vadSilenceConfirmedAt: vadSilenceConfirmedAt,
      smartTurnLaunchAts: smartTurnLaunchAts,
      smartTurnInferMs: smartTurnInferMs,
      whisperSnapshotStartAt: whisperSnapshotStartAt,
      whisperSnapshotEndAt: whisperSnapshotEndAt,
      smartTurnVerdictAts: smartTurnVerdictAts,
      smartTurnVerdicts: smartTurnVerdicts,
      smartTurnProbeTimeouts: smartTurnProbeTimeouts,
      splitAt: splitAt,
      splitPauseMs: splitPauseMs,
      splitSoftTailMs: splitSoftTailMs,
      heldTextReadyAt: heldTextReadyAt,
      whisperSnapshotSkipReason: whisperSnapshotSkipReason,
      sttPath: sttPath,
      commitVetoes: commitVetoes + (vetoed ? 1 : 0),
      lastVetoKind: vetoed ? vetoKind : lastVetoKind,
      vetoCarriedSamples: vetoed
          ? (sttAudioSamples ?? vetoCarriedSamples)
          : vetoCarriedSamples,
    );
  }

  static String _policyReasonLabel(String reason) {
    switch (reason) {
      case 'verdict':
        return 'verdict streak';
      case 'floor':
        return 'silence floor';
      case 'adaptive-floor':
        return 'adaptive floor';
      case 'lexical-floor':
        return 'lexical floor';
      default:
        return reason;
    }
  }

  /// The voice ladder, row by row, in pipeline order. Rendered by both the
  /// ASCII box and the Developer Tools panel.
  List<VoiceLatencyRow> voiceRows() {
    final hybrid = mode == VoiceSessionMode.hybridListening;
    final streaming = sttPath == 'stream';

    final bar = policySpeechProb;
    final confirmedNote = hybrid
        ? '(4 frames)'
        : streaming
        ? '(4 frames; stream keeps feeding)'
        : '(4 frames; spec Whisper paused)';

    final commitSilence = eotCommitSilenceMs;
    final policyReason = eotPolicyReason;
    final decisionNote = policyReason != null
        ? '(${_policyReasonLabel(policyReason)}'
              '${commitSilence != null ? ' at $commitSilence ms' : ''}'
              '${eotPatienceLevel != null ? ', patience L$eotPatienceLevel' : ''})'
        : '($eotReason)';

    final verdicts = smartTurnFinalRunVerdicts;
    final timeouts = smartTurnProbeTimeouts;
    final probs = verdicts.take(6).map((p) => p.toStringAsFixed(2)).join(' ');
    final avg = smartTurnAvgInferMs;
    final probeNote = verdicts.isEmpty
        ? (timeouts > 0 ? '(no verdicts; $timeouts timed out)' : '(no probes)')
        : '(${verdicts.length}× $probs'
              '${verdicts.length > 6 ? ' …' : ''}'
              '${smartTurnSealedOnVerdict ? ' ✓' : ''}'
              '${avg != null ? ' ~${avg}ms' : ''}'
              '${timeouts > 0 ? '; $timeouts timed out' : ''})';

    final VoiceLatencyRow whisperRow;
    if (hybrid) {
      whisperRow = const VoiceLatencyRow(
        '9. Whisper pause snapshot',
        null,
        note: '(cloud STT)',
        section: true,
      );
    } else if (streaming) {
      final streamed = sttStreamedSamples;
      whisperRow = VoiceLatencyRow(
        '9. Whisper stream (live)',
        null,
        note: streamed == null
            ? '(no snapshot needed)'
            : '(${formatVoiceLatencyDuration(streamed ~/ 16)} of audio '
                  'streamed live)',
        section: true,
      );
    } else {
      final offset = whisperSnapshotOffsetMs;
      final snapNote = offset != null
          ? '(+$offset ms after silence, bg)'
          : whisperSnapshotMs != null
          ? '(bg)'
          : whisperSnapshotSkipReason != null
          ? '(not run: $whisperSnapshotSkipReason)'
          : '(not run)';
      whisperRow = VoiceLatencyRow(
        '9. Whisper pause snapshot',
        whisperSnapshotMs,
        note: snapNote,
        section: true,
      );
    }

    final splitNote = streaming
        ? '(off while streaming)'
        : splitPauseMs != null && silenceToSplitMs != null
        ? '(pause $splitPauseMs ms, tail ${splitSoftTailMs ?? 0} ms)'
        : '';
    final vetoNote = commitVetoes > 0
        ? ', $commitVetoes veto: ${lastVetoKind ?? 'lexical'}'
        : '';
    final awaitNote = sttSource == 'inflight'
        ? '(waited for in-flight pass)'
        : sttServedFromSnapshot
        ? '(waited for in-flight snapshot)'
        : '';

    final prompt = sttPromptText;
    final promptSnippet = prompt != null && prompt.isNotEmpty
        ? '("${prompt.length > 20 ? '${prompt.substring(0, 18)}…' : prompt}")'
        : '';
    int? whisperMs = sttDurationMs;
    final String whisperNote;
    if (hybrid) {
      whisperMs = null;
      whisperNote = '(cloud STT)';
    } else if (sttServedFromSnapshot) {
      // Report the run that produced the text, and how much of it landed
      // after COMMIT — "0 ms" would hide a pass that merely started early.
      whisperMs = whisperSnapshotMs;
      whisperNote =
          '(in silence; ${sttAwaitSnapshotMs ?? 0} ms after COMMIT) '
          '$promptSnippet';
    } else {
      final source = switch (sttSource) {
        'stream' => '(stream flush after COMMIT)',
        'stream-timeout' => '(stream timed out → committed text)',
        'cached' => '(cached speculative pass)',
        'inflight' => '(in-flight speculative pass)',
        'fresh-after-stream' => '(stream failed → full pass after COMMIT)',
        _ => '(after COMMIT)',
      };
      whisperNote = '$source $promptSnippet';
    }

    final playoutDesc = device.toLowerCase().contains('halo')
        ? 'BLE LC3 queue'
        : 'speaker write';
    final firstToken = agentFirstTokenText;
    final firstTokSnippet = firstToken != null && firstToken.isNotEmpty
        ? '(first token: "${firstToken.trim()}")'
        : '';

    return [
      VoiceLatencyRow(
        '1. User Utterance Duration',
        userSpeechDurationMs,
        note: '(${(sttAudioSamples ?? 0).toString().padLeft(6)} samples)',
      ),
      VoiceLatencyRow(
        '2. Last word → silence run',
        lastWordToSilenceMs,
        note: bar != null
            ? '(last p≥${bar.toStringAsFixed(2)} frame)'
            : '(last speech frame)',
        section: true,
      ),
      VoiceLatencyRow(
        '3. Silence confirmed',
        vadSilenceToConfirmedMs,
        note: confirmedNote,
      ),
      VoiceLatencyRow(
        '3b. Silence → COMMIT',
        silenceToCommitMs,
        note: decisionNote,
      ),
      VoiceLatencyRow(
        '4. Silence → probe launched',
        vadToSmartTurnLaunchMs,
        note:
            '(trigger ${TurnPatience.configFor(eotPatienceLevel ?? TurnPatience.defaultLevel).pauseTriggerMs} ms)',
      ),
      VoiceLatencyRow(
        '5. Smart Turn 1st inference',
        smartTurnFirstInferMs,
        note: '(launch → verdict)',
      ),
      VoiceLatencyRow(
        '6. Smart Turn deliberation',
        smartTurnDeliberationMs,
        note: probeNote,
      ),
      VoiceLatencyRow(
        '7. Last verdict → COMMIT',
        verdictToClassifiedMs,
        note: decisionNote,
      ),
      VoiceLatencyRow(
        '8. COMMIT → turn ended',
        classifiedToEotMs,
        note: '(dispatch; no hold)',
      ),
      whisperRow,
      VoiceLatencyRow(
        '10. Silence → split fired',
        silenceToSplitMs,
        note: splitNote,
      ),
      VoiceLatencyRow(
        '11. Split → clip A text held',
        splitToHeldTextMs,
        note: hybrid ? '(cloud: no clip A text)' : '(Whisper clip A)',
      ),
      VoiceLatencyRow('12. Clip A held → COMMIT', heldTextToCommitMs),
      VoiceLatencyRow(
        '= EOT ladder (word→COMMIT)',
        eotLadderMs,
        note: '(reason: $eotReason$vetoNote)',
        section: true,
      ),
      VoiceLatencyRow(
        '13. COMMIT → STT finish',
        eotToSttDispatchMs,
        section: true,
      ),
      VoiceLatencyRow(
        '13b. Finish → text decided',
        sttAwaitSnapshotMs,
        note: awaitNote,
      ),
      VoiceLatencyRow(
        '14. Whisper STT (total run)',
        whisperMs,
        note: whisperNote,
      ),
      VoiceLatencyRow('15. Dispatch to lk.chat Send', webRtcDispatchMs),
      VoiceLatencyRow(
        '16. COMMIT → commit_turn',
        hybridCommitDispatchMs,
        note: hybrid ? '(manual-turn sync + uplink flush)' : '',
        section: true,
      ),
      VoiceLatencyRow('16b. commit_turn round trip', hybridCommitTurnMs),
      VoiceLatencyRow(
        '17. Cloud send → 1st token',
        cloudLlmTtftMs,
        note: firstTokSnippet,
        section: true,
      ),
      VoiceLatencyRow(
        '   17a lk.chat → agent ack',
        dispatchToAgentAckMs,
        note: '(lk.agent.state=thinking)',
      ),
      VoiceLatencyRow(
        '   17b agent LLM 1st token',
        serverLlmTtftMs,
        note: '(server llm_ttft)',
      ),
      VoiceLatencyRow(
        '   17c agent post-LLM → reply',
        serverPostLlmMs,
        note: '(server reply_ttfb − llm_ttft)',
      ),
      VoiceLatencyRow(
        '   17d reply → client',
        replyTransitMs,
        note: '(transit)',
      ),
      VoiceLatencyRow(
        '18. 1st token → voice start',
        firstTokenToTtsStartMs,
        note: '(sentence buffer)',
        section: true,
      ),
      VoiceLatencyRow(
        '19. On-Device voice first',
        ttsFirstChunkMs,
        note: '(voice chunk 1)',
      ),
      VoiceLatencyRow(
        '20. Hardware Playout Start',
        hardwarePlayoutDelayMs,
        note: '($playoutDesc)',
      ),
    ];
  }

  /// Typed turn: no mic, no EOT, no Whisper — chat box → cloud → text back.
  void _writeTypedRows(StringBuffer buf, String Function(String) line) {
    String cell(int? ms, [String note = '']) => ms != null
        ? '${formatVoiceLatencyDuration(ms).padLeft(8)}  $note'
        : '       —         $note';
    String row(String label, String value) =>
        line('${label.padRight(29)}: $value');

    buf.writeln(
      row(
        '1. Typed → lk.chat sent',
        cell(typedToDispatchMs, '(attention ack + output mode)'),
      ),
    );
    final firstTokSnippet =
        agentFirstTokenText != null && agentFirstTokenText!.isNotEmpty
        ? '(first token: "${agentFirstTokenText!.trim()}")'
        : '';
    buf.writeln(
      row('2. Cloud send → 1st token', cell(cloudLlmTtftMs, firstTokSnippet)),
    );
    buf.writeln(
      row(
        '   2a lk.chat → agent ack',
        cell(dispatchToAgentAckMs, '(lk.agent.state=thinking)'),
      ),
    );
    buf.writeln(
      row(
        '   2b agent LLM 1st token',
        cell(serverLlmTtftMs, '(server llm_ttft)'),
      ),
    );
    buf.writeln(
      row(
        '   2c agent post-LLM → reply',
        cell(serverPostLlmMs, '(server reply_ttfb − llm_ttft)'),
      ),
    );
    buf.writeln(row('   2d reply → client', cell(replyTransitMs, '(transit)')));
    buf.writeln(
      row(
        '3. Reply stream (1st → final)',
        cell(replyStreamMs, '(lk.chat final)'),
      ),
    );
    buf.writeln(
      '├──────────────────────────────────────────────────────────────────────────┤',
    );
    buf.writeln(row('★ TYPED → 1st token', cell(typedToFirstTokenMs)));
    buf.writeln(row('  TYPED → reply complete', cell(typedToReplyDoneMs)));
  }

  /// Produces a human-readable ASCII summary box for developer logs and clipboard.
  String formatAsciiBox() {
    final buf = StringBuffer();
    String line(String content) =>
        '│ ${content.length > 74 ? content.substring(0, 74) : content.padRight(74)} │';

    final turnHeader = isTextTurn
        ? 'Turn #$turnIndex  •  TYPED  •  Mode: ${mode.name}  •  Device: $device'
        : 'Turn #$turnIndex  •  Mode: ${mode.name}  •  Device: $device  •  Route: $route';
    buf.writeln(
      '┌────────────────────────── [VOICE TURN LATENCY] ──────────────────────────┐',
    );
    buf.writeln(line(turnHeader));
    buf.writeln(
      '├──────────────────────────────────────────────────────────────────────────┤',
    );

    if (isTextTurn) {
      _writeTypedRows(buf, line);
      buf.writeln(
        '└──────────────────────────────────────────────────────────────────────────┘',
      );
      return buf.toString();
    }

    String cell(int? ms, [String note = '']) => ms != null
        ? '${formatVoiceLatencyDuration(ms).padLeft(8)}  $note'
        : '       —         $note';
    String row(String label, String value) =>
        line('${label.padRight(29)}: $value');

    for (final r in voiceRows()) {
      buf.writeln(row(r.label, cell(r.ms, r.note)));
    }

    buf.writeln(
      '├──────────────────────────────────────────────────────────────────────────┤',
    );

    final turnaround = turnaroundLatencyMs;
    final turnaroundStr = turnaround != null
        ? formatVoiceLatencyDuration(turnaround)
        : '—';
    buf.writeln(line('  TURNAROUND (COMMIT to Heard)      : $turnaroundStr'));

    final trueMs = trueTurnaroundMs;
    final trueStr = trueMs != null
        ? formatVoiceLatencyDuration(trueMs)
        : '— (no last-voiced mark)';
    buf.writeln(line('★ TRUE LATENCY (Last word to Heard) : $trueStr'));

    final playbackMs = agentPlaybackDurationMs;
    final tokSecStr = playbackTokSec != null
        ? ' @ ${playbackTokSec!.toStringAsFixed(1)} tok/s'
        : '';
    final playStr = playbackMs != null
        ? '${formatVoiceLatencyDuration(playbackMs)}$tokSecStr'
        : '—';
    buf.writeln(line('  Total Agent Audio Duration        : $playStr'));

    buf.writeln(
      '└──────────────────────────────────────────────────────────────────────────┘',
    );
    return buf.toString();
  }
}

/// State holding the active turn, the latest completed turn, and rolling history.
@immutable
class VoiceTurnLatencyState {
  const VoiceTurnLatencyState({
    this.currentTurn,
    this.lastCompletedTurn,
    this.history = const [],
  });

  final VoiceTurnLatencyRecord? currentTurn;
  final VoiceTurnLatencyRecord? lastCompletedTurn;
  final List<VoiceTurnLatencyRecord> history;

  VoiceTurnLatencyState copyWith({
    VoiceTurnLatencyRecord? currentTurn,
    VoiceTurnLatencyRecord? lastCompletedTurn,
    List<VoiceTurnLatencyRecord>? history,
    bool clearCurrentTurn = false,
  }) {
    return VoiceTurnLatencyState(
      currentTurn: clearCurrentTurn ? null : (currentTurn ?? this.currentTurn),
      lastCompletedTurn: lastCompletedTurn ?? this.lastCompletedTurn,
      history: history ?? this.history,
    );
  }
}

/// Notifier tracking latency across all turn stages, in builds that can open
/// Dev Tools (debug, `dev` flavour).
class VoiceTurnLatencyTracker extends Notifier<VoiceTurnLatencyState> {
  /// Only builds that can open Dev Tools (debug, `dev` flavour) track;
  /// store builds can neither show nor log this, so they skip the work.
  static bool get _tracking => developerModeAllowed;

  int _turnCounter = 0;
  bool _loggedTurnSummary = false;

  @override
  VoiceTurnLatencyState build() {
    return const VoiceTurnLatencyState();
  }

  /// Begins tracking a new voice turn.
  void startTurn({
    required VoiceSessionMode mode,
    required String device,
    required String route,
    VoiceTurnInput inputKind = VoiceTurnInput.voice,
    DateTime? userInputAt,
  }) {
    if (!_tracking) {
      return;
    }
    final prev = state.currentTurn;
    if (prev != null) {
      _checkLogTurnSummary(prev);
    }
    _turnCounter++;
    _loggedTurnSummary = false;
    final record = VoiceTurnLatencyRecord(
      turnIndex: _turnCounter,
      startedAt: DateTime.now(),
      mode: mode,
      device: device,
      route: route,
      inputKind: inputKind,
      userInputAt: userInputAt,
    );
    if (prev != null) {
      final history = [prev, ...state.history].take(10).toList();
      state = state.copyWith(
        currentTurn: record,
        lastCompletedTurn: prev,
        history: history,
      );
      return;
    }
    state = state.copyWith(currentTurn: record);
  }

  /// Drops an in-progress turn that ended without dispatching anything
  /// (cancelled STT), so the next utterance opens a fresh turn instead of
  /// inheriting its start time (tens-of-seconds "turnaround" rows).
  void abandonUndispatchedTurn({required String reason}) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.isSealedForNextUtterance) {
      return;
    }
    _log.info(
      '[VOICE TURN LATENCY] Turn #${cur.turnIndex} abandoned ($reason) — '
      'nothing dispatched',
    );
    state = state.copyWith(clearCurrentTurn: true);
  }

  /// Opens a new turn when none is in progress, or the current one already
  /// dispatched chat / received a token / started TTS (follow-up or barge).
  void ensureOpenUtteranceTurn({
    required VoiceSessionMode mode,
    required String device,
    required String route,
  }) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur != null && !cur.isSealedForNextUtterance) {
      return;
    }
    startTurn(mode: mode, device: device, route: route);
  }

  /// A typed chat message. Always a fresh turn — a typed message while a
  /// voice turn is mid-flight is its own request, not the same one.
  void startTextTurn({
    required VoiceSessionMode mode,
    required String device,
    required String route,
    required DateTime submittedAt,
  }) {
    if (!_tracking) {
      return;
    }
    startTurn(
      mode: mode,
      device: device,
      route: route,
      inputKind: VoiceTurnInput.text,
      userInputAt: submittedAt,
    );
  }

  /// T0: Record when the user started speaking (onset confirmed).
  void recordUserSpeechStart() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechStartAt != null) {
      return;
    }
    state = state.copyWith(
      currentTurn: cur.copyWith(userSpeechStartAt: DateTime.now()),
    );
  }

  /// T1: Record when user speech ended and EOT was confirmed.
  /// T1: the smart-turn ladder committed.
  ///
  /// [lastVoicedAt] is the user's actual last word — pass it so the ladder cost
  /// is visible, otherwise the box silently under-reports the turn.
  void recordUserSpeechEndEot({
    required String reason,
    DateTime? lastVoicedAt,
    DateTime? silenceStartedAt,
    double? speechProb,
  }) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        userSpeechEndEotAt: DateTime.now(),
        lastVoicedAt: lastVoicedAt,
        silenceStartedAt: silenceStartedAt,
        policySpeechProb: speechProb,
        eotReason: reason,
      ),
    );
  }

  /// The COMMIT did not end the turn (commit veto, barge grace, live agent
  /// audio). Clears the EOT / STT stamps so the real end records; [vetoKind]
  /// counts a veto. See [VoiceTurnLatencyRecord.reopened].
  void recordEotReopened({String? vetoKind}) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.isSealedForNextUtterance) return;
    state = state.copyWith(currentTurn: cur.reopened(vetoKind: vetoKind));
  }

  /// A Smart Turn probe exceeded the probe timeout.
  void recordSmartTurnProbeTimeout() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        smartTurnProbeTimeouts: cur.smartTurnProbeTimeouts + 1,
      ),
    );
  }

  /// How Whisper runs this turn (`stream` / `speculative`). Latest wins: a
  /// stream that fails mid-turn falls back to `speculative`.
  void recordSttPath(String path) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.sttPath == path) return;
    state = state.copyWith(currentTurn: cur.copyWith(sttPath: path));
  }

  /// VAD counted enough silent frames to call it a pause. Latest run wins
  /// until the turn ends, so the stamp belongs to the silence that ended it.
  void recordVadSilenceConfirmed() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(vadSilenceConfirmedAt: DateTime.now()),
    );
  }

  /// A Smart Turn probe was handed to the model.
  void recordSmartTurnProbeLaunched() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        smartTurnLaunchAts: [...cur.smartTurnLaunchAts, DateTime.now()],
      ),
    );
  }

  /// One Smart Turn probe result. [committed] is true on the verdict that
  /// sealed the turn by itself; [inferMs] is that probe's launch → verdict.
  void recordSmartTurnVerdict({
    required double prob,
    required bool committed,
    int? inferMs,
  }) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    final now = DateTime.now();
    state = state.copyWith(
      currentTurn: cur.copyWith(
        smartTurnVerdictAts: [...cur.smartTurnVerdictAts, now],
        smartTurnVerdicts: [...cur.smartTurnVerdicts, prob],
        smartTurnInferMs: [...cur.smartTurnInferMs, inferMs],
        smartTurnSealedOnVerdict: committed || cur.smartTurnSealedOnVerdict,
      ),
    );
  }

  /// Whisper pause snapshot launched / landed. Latest wins until EOT.
  void recordWhisperSnapshotStart() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(whisperSnapshotStartAt: DateTime.now()),
    );
  }

  void recordWhisperSnapshotEnd() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.whisperSnapshotStartAt == null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(whisperSnapshotEndAt: DateTime.now()),
    );
  }

  /// The Smart Turn policy classified COMMIT after [commitSilenceMs] of
  /// silence, by [policyReason].
  void recordEotClassified({
    required int commitSilenceMs,
    String? policyReason,
    int? patienceLevel,
  }) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null ||
        cur.eotClassifiedAt != null ||
        cur.userSpeechEndEotAt != null) {
      return;
    }
    state = state.copyWith(
      currentTurn: cur.copyWith(
        eotClassifiedAt: DateTime.now(),
        eotCommitSilenceMs: commitSilenceMs,
        eotPolicyReason: policyReason,
        eotPatienceLevel: patienceLevel,
      ),
    );
  }

  /// Pause-resume split sealed clip A. Latest wins until EOT: a split the
  /// user talked through is superseded by the one in the final silence.
  void recordPauseResumeSplit({required int pauseMs, required int softTailMs}) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        splitAt: DateTime.now(),
        splitPauseMs: pauseMs,
        splitSoftTailMs: softTailMs,
      ),
    );
  }

  /// Clip A transcribed and held. Latest wins until EOT (pairs with the
  /// latest split).
  void recordHeldTextReady() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.userSpeechEndEotAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(heldTextReadyAt: DateTime.now()),
    );
  }

  void recordHybridCommitTurnSent() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.hybridCommitSentAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(hybridCommitSentAt: DateTime.now()),
    );
  }

  void recordHybridCommitTurnAcked() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.hybridCommitAckAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(hybridCommitAckAt: DateTime.now()),
    );
  }

  /// finishTranscribeAndSend entered past its guards. Latest wins until the
  /// turn ends: a pause-resume split finishes clip A before COMMIT, and
  /// that stamp must not pair with the final clip's Whisper run.
  void recordSttFinishCalled() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null) return;
    final prev = cur.sttFinishCalledAt;
    final eot = cur.userSpeechEndEotAt;
    if (prev != null && eot != null && !prev.isBefore(eot)) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(sttFinishCalledAt: DateTime.now()),
    );
  }

  /// The pause snapshot could not run; say why so the row is never blank.
  void recordWhisperSnapshotSkipped(String reason) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.whisperSnapshotStartAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(whisperSnapshotSkipReason: reason),
    );
  }

  /// T2: Whisper inference started.
  void recordSttInferStart() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(sttInferStartAt: DateTime.now()),
    );
  }

  /// T3: final text decided. [source] says where it came from (see
  /// [VoiceTurnLatencyRecord.sttSource]); [samples] adds any audio already
  /// transcribed before a commit veto.
  void recordSttInferEnd({
    String? text,
    int? samples,
    String? source,
    int? streamedSamples,
  }) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        sttInferEndAt: DateTime.now(),
        sttPromptText: text,
        sttAudioSamples: samples == null
            ? null
            : samples + cur.vetoCarriedSamples,
        sttServedFromSnapshot: source == 'snapshot',
        sttSource: source,
        sttStreamedSamples: streamedSamples,
      ),
    );
  }

  /// T3+: lk.chat dispatched over WebRTC data channel.
  void recordChatDispatched() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(chatDispatchedAt: DateTime.now()),
    );
  }

  /// T3++: agent flipped `lk.agent.state` to `thinking` — it has our turn.
  void recordAgentAck() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.agentAckAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(agentAckAt: DateTime.now()),
    );
  }

  /// Server `turn_metrics` (seconds on the wire; stored as ms).
  void recordServerTurnMetrics({
    double? llmTtftSec,
    double? llmTtltSec,
    double? replyTtfbSec,
    double? replyTtlbSec,
  }) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null) return;
    int? ms(double? s) => s == null ? null : (s * 1000).round();
    final updated = cur.copyWith(
      serverLlmTtftMs: ms(llmTtftSec),
      serverLlmTtltMs: ms(llmTtltSec),
      serverReplyTtfbMs: ms(replyTtfbSec),
      serverReplyTtlbMs: ms(replyTtlbSec),
    );
    state = state.copyWith(currentTurn: updated);
    // Metrics usually land ~150 ms after first audio — print the box now so
    // rows 17b–17d are filled in the one print this turn gets.
    if (updated.hardwarePlayoutStartAt != null) {
      _checkLogTurnSummary(updated);
    }
  }

  /// T4+: `lk.chat` final — the complete reply text has arrived.
  ///
  /// A typed turn ends here: output mode is `text`, so no TTS or playout
  /// will ever stamp it. Log and roll it into history now.
  void recordAgentReplyDone() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.agentReplyDoneAt != null) return;
    final updated = cur.copyWith(agentReplyDoneAt: DateTime.now());
    if (!updated.isTextTurn) {
      state = state.copyWith(currentTurn: updated);
      return;
    }
    _checkLogTurnSummary(updated);
    final history = [updated, ...state.history].take(10).toList();
    state = state.copyWith(
      lastCompletedTurn: updated,
      history: history,
      clearCurrentTurn: true,
    );
  }

  /// T4: First streaming text token received from cloud agent (TTFT).
  void recordAgentFirstToken({String? text}) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.agentFirstTokenAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        agentFirstTokenAt: DateTime.now(),
        agentFirstTokenText: text,
      ),
    );
  }

  /// T5: First sentence started TTS inference.
  void recordTtsInferStart() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.ttsInferStartAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(ttsInferStartAt: DateTime.now()),
    );
  }

  /// T5+: First TTS audio frame yielded.
  void recordTtsFirstChunk({int? samples}) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.ttsFirstChunkAt != null) return;
    state = state.copyWith(
      currentTurn: cur.copyWith(
        ttsFirstChunkAt: DateTime.now(),
        ttsFirstChunkSamples: samples,
      ),
    );
  }

  /// T6: Playout began on speaker / first BLE packet sent to Halo.
  /// First chunk handed to the audio sink. A playout with no TTS chunk on
  /// this turn is the previous reply still streaming over a fresh turn.
  void recordPlayoutStart() {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null ||
        cur.hardwarePlayoutStartAt != null ||
        cur.ttsFirstChunkAt == null) {
      return;
    }
    final updated = cur.copyWith(hardwarePlayoutStartAt: DateTime.now());
    state = state.copyWith(currentTurn: updated);
    // Wait for server turn_metrics (see [recordServerTurnMetrics]) unless they
    // already arrived; completion / next turn print it if they never do.
    if (updated.serverReplyTtfbMs != null) {
      _checkLogTurnSummary(updated);
    }
  }

  /// T7: All audio playback finished.
  /// Reply audio drained. Only closes a turn that started playing a reply;
  /// a previous reply draining over a fresh turn must not close it empty.
  void recordPlaybackComplete({int? totalSamples, double? tokSec}) {
    if (!_tracking) {
      return;
    }
    final cur = state.currentTurn;
    if (cur == null || cur.hardwarePlayoutStartAt == null) return;
    final updated = cur.copyWith(
      playbackCompleteAt: DateTime.now(),
      playbackTotalSamples: totalSamples,
      playbackTokSec: tokSec,
    );

    if (_loggedTurnSummary) {
      final playbackMs = updated.agentPlaybackDurationMs;
      if (playbackMs != null) {
        _log.info(
          '[VOICE TURN LATENCY] Turn #${updated.turnIndex} agent audio '
          '${formatVoiceLatencyDuration(playbackMs)}',
        );
      }
    } else {
      _checkLogTurnSummary(updated);
    }

    // Roll into history (max 10 turns)
    final history = [updated, ...state.history].take(10).toList();
    state = state.copyWith(
      lastCompletedTurn: updated,
      history: history,
      clearCurrentTurn: true,
    );
  }

  /// One ASCII box per turn.
  void _checkLogTurnSummary(VoiceTurnLatencyRecord record) {
    if (_loggedTurnSummary) return;
    _loggedTurnSummary = true;
    _log.info('\n${record.formatAsciiBox()}');
  }

  /// Reset history and counter.
  void clearHistory() {
    state = const VoiceTurnLatencyState();
  }
}

final voiceTurnLatencyTrackerProvider =
    NotifierProvider<VoiceTurnLatencyTracker, VoiceTurnLatencyState>(() {
      return VoiceTurnLatencyTracker();
    });
