/// Centralized compile-time configuration for the on-device AI pipeline.
///
/// All values are plain Dart constants — readable alongside the code that
/// uses them, documented with the rationale for each value, and easy to
/// change with a normal code review.
///
/// ── Why NOT dotenv? ──────────────────────────────────────────────────────────
/// Pipeline tuning values (thresholds, frame counts, device targets) are not
/// secrets. They don't differ between environments. Putting them in `.env`
/// obscures them from the reader and adds unnecessary runtime I/O. Secrets
/// (API keys, URLs) belong in `.env`; tuning constants belong here.
///
/// ── How to override at build time (advanced) ─────────────────────────────────
/// If you ever need per-build overrides (e.g. CI experiments), use
/// `--dart-define=VAD_THRESHOLD=0.6` and switch the constant to:
///   `static const double vadThreshold =
///       double.fromEnvironment('VAD_THRESHOLD', defaultValue: 0.5);`
/// ────────────────────────────────────────────────────────────────────────────
class PipelineConfig {
  PipelineConfig._();

  // ── VAD (Voice Activity Detection) ─────────────────────────────────────────
  // Silero VAD outputs a probability per 32ms frame (512 samples @ 16kHz).

  /// Probability above which a frame is classified as speech.
  static const double vadThreshold = 0.8;

  /// Probability below which a frame is classified as silence.
  /// StageAI VA dart-defines use 0.5; keep 0.2 for end-of-turn hysteresis
  /// unless barge-in gate needs the stricter floor.
  static const double vadNegThreshold = 0.2;

  /// Consecutive speech frames required to confirm onset before switching to
  /// Wake Word mode. 4 × 32ms = 128ms — filters transient noise bursts.
  static const int vadOnsetFrames = 4;

  /// Consecutive silence frames required to dismiss Wake Word and return to
  /// VAD listening. 19 × 32ms ≈ 608ms.
  static const int silenceFrames = 19;

  /// NPU hardware target for VAD model inference.
  static const String vadDevice = 'npu';

  // ── Smart-turn (neural end-of-turn) ─────────────────────────────────────

  /// When true and DNN is available, silence commits only if
  /// smart-turn probability ≥ [smartTurnEotThreshold] (with Stage confirm).
  static const bool smartTurnEnabled = true;

  /// Commit threshold — matches Stage VoiceAgent `turn_eot_threshold`.
  /// SDK eot-bench (2,288 English turns), 0.85 → 0.95 together with the
  /// adaptive floor below: cut-offs 18.5% → 15.8%, median delay 336 → 496 ms,
  /// p90 1232 → 956 ms.
  static const double smartTurnEotThreshold = 0.95;

  /// Trailing PCM window for smart-turn (8 s @ 16 kHz) — Stage `turn_window_ms`.
  static const int smartTurnWindowSamples = 128000;

  /// Consecutive "done" verdicts before COMMIT (both profiles).
  static const int smartTurnEotConfirmCount = 2;

  /// Single-verdict bypass — Stage `turn_eot_high_confidence`.
  /// `>= 1.0` disables (Stage default); set e.g. `0.95` to allow instant commit.
  static const double smartTurnEotHighConfidence = 1.0;

  /// Trailing silence before first DNN call — Stage `turn_pause_trigger_ms`.
  static const int smartTurnPauseTriggerMs = 256;

  /// Re-check cadence on a sustained pause (both profiles).
  static const int smartTurnReevalIntervalMs = 120;

  /// Silence floor (both modes): a pause this long is a turn boundary,
  /// whatever the model says. SDK voice_assistant: 2000 ms.
  static const int smartTurnMaxSilenceMs = 2000;

  /// Hybrid: COMMIT when Soniox text is unchanged this long (survives false-voiced VAD).
  static const int smartTurnTranscriptStaleMsHybrid = 2200;

  /// Hybrid: min Soniox chars before transcript-stale may seal.
  static const int smartTurnTranscriptStaleMinCharsHybrid = 8;

  /// Strong-speech bar for voiced ms (minSpeech, wake-hold release, barge
  /// grace, split anchor). Not the policy's silence bar — see
  /// [smartTurnPolicyVoicedProb].
  static const double smartTurnWallClockSpeechProb = 0.5;

  /// Absolute max open-turn wall clock; silence/stale seal first.
  static const int smartTurnAbsoluteMaxUtteranceMs = 120000;

  /// Minimum voiced audio before the first DNN call.
  static const int smartTurnMinSpeechMs = 250;

  /// Minimum accumulated buffer before probing (Android: "at least a second").
  static const int smartTurnMinBufferMs = 1000;

  /// Wake hold ceiling after an idle wake (both modes); speech releases it
  /// sooner ([smartTurnWakeHoldReleaseSpeechMs]).
  static const int smartTurnWakeHoldOpenMs = 3000;

  /// Frames of silence before first smart-turn infer.
  static int get smartTurnPauseTriggerFrames =>
      (smartTurnPauseTriggerMs / vadFrameMs).ceil().clamp(1, 64);

  /// Frames to wait between smart-turn re-evals on a sustained pause.
  static int get smartTurnReevalFrames =>
      (smartTurnReevalIntervalMs / vadFrameMs).ceil().clamp(1, 32);

  // ── Wake Word ("Hey Noa") ──────────────────────────────────────────────────

  /// Seconds after speech onset before force-resetting to VAD if no WW fires.
  /// Prevents getting stuck in WW mode during slow or hesitant speech.
  static const int wwTimeoutSec = 5;

  /// NPU hardware target for Wake Word model inference.
  static const String wwDevice = 'npu';

  /// No software gain before WW infer — raw float PCM into the model.
  static const double wwSoftwareGain = 1.0;

  /// Idle WW threshold on Halo BLE (slightly more sensitive than phone).
  static const double wwProbThresholdHalo = 0.6;

  /// Idle WW threshold on phone-mic / glassless (matches StageAI VA default).
  static const double wwProbThresholdPhone = 0.7;

  /// Default idle WW threshold (phone). Prefer [wwProbThresholdForSession].
  static const double wwProbThreshold = wwProbThresholdPhone;

  /// Consecutive above-threshold WW chunks on Halo BLE (~160 ms @ 80 ms/chunk).
  static const int wwConsecutiveChunksToFireHalo = 2;

  /// Consecutive above-threshold WW chunks on phone-mic / glassless
  /// (~240 ms). The phone mic runs with voice-processing auto gain, so at 2
  /// ordinary speech ("Hey. Got a bad stomach…") could wake Noa.
  static const int wwConsecutiveChunksToFirePhone = 3;

  /// Default consecutive-chunk requirement (phone).
  /// Prefer [wwConsecutiveChunksToFireForSession].
  static const int wwConsecutiveChunksToFire = wwConsecutiveChunksToFirePhone;

  /// Session-specific idle WW probability floor (Halo vs phone glassless).
  static double wwProbThresholdForSession({required bool glasslessPhone}) {
    return glasslessPhone ? wwProbThresholdPhone : wwProbThresholdHalo;
  }

  /// Session-specific consecutive-chunk requirement for idle wake word.
  static int wwConsecutiveChunksToFireForSession({
    required bool glasslessPhone,
  }) {
    return glasslessPhone
        ? wwConsecutiveChunksToFirePhone
        : wwConsecutiveChunksToFireHalo;
  }

  /// Consecutive barge-in WW chunks before confirming interruption (SDK: 1).
  static const int wwInterruptionConsecutiveChunks = 1;

  /// Samples pre-filled into STT after wake word fires (~500 ms @ 16 kHz).
  static const int wwPostFillSamples = 8000;

  /// Samples discarded after WW fires — trims the "Hey Noa" tail from STT
  /// (~50 ms @ 16 kHz).
  static const int wwBlankSamples = 800;

  /// Hybrid Halo: drop mic into smart-turn/local capture while the conversing
  /// cue plays + WW residue settles (~500 ms @ 16 kHz). Soniox uplink is also
  /// cue-muted separately.
  static const int wwHybridPostWakeDiscardSamples = 8000;

  /// How long hybrid uplink stays muted after the conversing cue starts so
  /// Halo speaker→mic echo of the ping is not Soniox'd as user speech.
  /// Kept short so the first words after Hey Noa still reach Soniox.
  static const int hybridListeningCueUplinkMuteMs = 450;

  /// After cue mute, inject at most this much local PCM into `user_audio`
  /// (1 s @ 16 kHz). Full-clip dumps overflow LiveKit's packet buffer.
  static const int hybridUplinkCatchupMaxSamples = 16000;

  /// Full on-device: pause then resume longer than this seals Whisper clip A
  /// and starts clip B (stops one-clip "rewrite" of two thoughts).
  /// 900ms: typical breathing/thinking pauses are 200–400ms; 900ms catches
  /// genuine multi-thought pauses without over-splitting natural speech.
  /// (Was 1200ms, which felt too slow to commit.)
  static const int pauseResumeSplitMs = 900;

  /// After barge accept, suppress pause-resume splits **and** smart-turn /
  /// vad-silence EOT so brief pauses / TTS tail do not seal junk clips
  /// before the user finishes their interrupt.
  static const int bargeListenGraceMs = 5000;

  /// Strong speech (prob ≥ [smartTurnWallClockSpeechProb]) seen after the
  /// barge before the grace releases early. The grace exists so the
  /// interrupt can finish, not to hold the endpoint for a fixed 5 s; once
  /// this much real speech has followed the barge, the normal floors apply.
  /// No speech after the barge leaves the full grace in place.
  static const int bargeListenGraceReleaseVoicedMs = 400;

  /// Silence (frames under [vadNegThreshold]) after a barge before the grace
  /// releases when the interrupt was short. A one-word "Okay" / "Stop" sits
  /// entirely in the SID-verified seed, so no strong frame follows the barge
  /// and the voiced release never fires — the turn then waited out the full
  /// 5 s grace (4.7 s ladders in the field). Once the capture holds an
  /// utterance and the user has been quiet this long, the normal floors apply.
  static const int bargeListenGraceReleaseSilenceMs = 640;

  /// A low-score barge whose grace ended on silence with less speech than
  /// this after the cut is treated as the agent's own echo: TTS stays stopped
  /// but the clip is not sent. Field 10-07: self-barges had 32/288/288 ms of
  /// speech after the cut; every real interrupt released on 384–416 ms.
  static const int selfBargeMaxVoicedMs = 350;

  // ── TheStage AppleSDK  turn-detection port ─────────────────────────

  /// Smart Turn (both modes) counts silence from the last frame at or above
  /// this probability (SDK `voiced: prob >= vadThreshold`), not from the first
  /// frame under [vadNegThreshold] — that soft run started 100–400 ms late on
  /// every confident turn. Phone mic; Halo uses [smartTurnPolicyVoicedProbHalo].
  static const double smartTurnPolicyVoicedProb = vadThreshold;

  /// Halo BLE mic: quiet talkers rarely reach 0.8, so 0.8 would count their
  /// speech as silence and let the floor cut them. Same bar as
  /// [smartTurnWallClockSpeechProb].
  static const double smartTurnPolicyVoicedProbHalo = 0.5;

  /// A Smart Turn probe slower than this yields no verdict and frees the
  /// single-flight slot (SDK `probeTimeoutMs`; 228 ms seen on a BT route).
  /// Both platforms (CPU model). The latency box reports timeouts per turn.
  static const int smartTurnProbeTimeoutMs = 300;

  /// Consecutive voiced frames before speech counts as resumed (SDK
  /// `onsetFrames`): one 32 ms spike no longer resets the silence run.
  static const int smartTurnOnsetFrames = 2;

  /// Adaptive floor (SDK B3): a verdict ≥ [smartTurnAdaptiveFloorP] in the
  /// pause shrinks the 2000 ms floor to [smartTurnAdaptiveFloorMs]. Retuned
  /// with [smartTurnEotThreshold] on the SDK eot-bench (was 0.5 @ 1200 ms).
  static const double smartTurnAdaptiveFloorP = 0.15;
  static const int smartTurnAdaptiveFloorMs = 1000;

  /// Commit veto (SDK B4, both modes): a transcript ending in "to / and / um /
  /// let me think…", or only the wake phrase, reopens the turn once, then
  /// commits on this much silence. Full on-device checks Whisper's text;
  /// hybrid checks the live cloud transcript before `commit_turn`.
  static const bool smartTurnLexicalHoldEnabled = true;
  static const int smartTurnLexicalHoldFloorMs = 1200;

  /// Full on-device: judge the live Whisper stream text at the
  /// moment the policy would commit, when that text covers the pause — the
  /// turn is simply held, no commit / reopen / second Whisper pass. The
  /// post-commit veto stays as the backstop when the text is not ready.
  static const bool smartTurnLexicalPreCommit = true;

  /// The stream text covers the pause when it has seen the last voiced frame
  /// plus this tail.
  static const int smartTurnLexicalCoverageTailMs = 200;

  /// After a post-commit veto reopened the turn, less voiced audio than this
  /// means nothing was said: the held text is sent as-is and Whisper does not
  /// run on the tail.
  static const int smartTurnLexicalResumeMinSpeechMs = 250;

  /// Wake hold released by evidence (SDK C2, both modes): this much strong
  /// speech since the wake ends the hold; [smartTurnWakeHoldOpenMs] stays the
  /// ceiling.
  static const int smartTurnWakeHoldReleaseSpeechMs = 400;

  /// Policy-independent backstop (both modes): a turn that heard speech is
  /// force-ended after this much silence, whatever a hold, grace, veto or a
  /// stuck probe says. Must stay above [smartTurnMaxSilenceMs] and
  /// [smartTurnWakeHoldOpenMs].
  static const int smartTurnHardSilenceCapMs = 4000;

  /// Smart Turn classified COMMIT but no finish started within this long —
  /// force it (SDK turn watchdog; the SDK hit a 20 s+ hang without one).
  static const int smartTurnWatchdogMs = 2000;

  /// Streaming Whisper (`infer_stream`, AppleSDK eaaa928 / AndroidSDK
  /// 059e078). Full on-device, both platforms; any stream error falls back to
  /// one whole-clip pass at finish.
  static const bool whisperStreamingEnabled = true;

  /// How often the SDK runs Whisper on the open tail, in new speech.
  static const int whisperStreamPartialIntervalMs = 500;

  /// Forced partial at a pause this long, so text is ready at COMMIT.
  static const int whisperStreamPausePartialMs = 200;

  /// No partial before this much speech.
  static const int whisperStreamMinPartialSpeechMs = 300;

  /// Push new audio to the stream once this much has queued (3 VAD frames).
  /// The SDK only sees a pause when the audio reaches it, so a coarse pump
  /// delays its pause partial — and the text at COMMIT — by up to one period.
  static const int whisperStreamPumpMs = 96;

  /// Flush + final text at COMMIT; past it the stream's running text is used
  /// (or whole-clip Whisper when it has none) rather than hanging the turn.
  /// Healthy finishes land in 0–3 s (2.9 s on a 13 s clip under capture
  /// contention); a wedged stream held a 2 s "Yeah" for the old 10 s.
  static const Duration whisperStreamFinishTimeout = Duration(seconds: 4);

  /// Strong-speech ms (prob ≥ [smartTurnWallClockSpeechProb]) that prove a
  /// wake turn carried speech. Below this, [sttMinSoftVoicedFramesForTurn]
  /// soft frames are needed instead.
  static const int sttMinStrongVoicedMsForTurn = 64;

  /// Soft-voiced frames (prob ≥ [vadNegThreshold]) a wake turn needs before
  /// its EOT runs Whisper when no strong speech was seen. "Hey Noa" followed
  /// by nothing leaves near-silence (or the conversing chime) in the capture
  /// and Whisper hallucinates words on it; a spoken "Thanks" is ~10 frames.
  static const int sttMinSoftVoicedFramesForTurn = 8;

  /// Min post-TTS PCM before preferring it as the barge STT seed (200 ms @
  /// 16 kHz). Shorter post_stop races (often ~20 ms) lose the interrupt
  /// onset — fall back to SID-accepted interrupt_tail instead.
  static const int bargePostStopSeedMinSamples = 3200;

  /// Hybrid: slightly longer so mid-clause "and…" does not split Soniox.
  static const int pauseResumeSplitMsHybrid = 1500;

  /// Hybrid: once the smart-turn window is full (8 s), a shorter pause is
  /// already a new thought — split during the pause so Soniox cannot rewrite.
  static const int pauseResumeSplitMsHybridWindowFull = 800;

  /// User-bubble join gap — hybridListening only
  /// (Soniox lk.transcription UI). fullOnDevice uses Whisper bubbles and ignores
  /// these. After this quiet gap, start a new blue bubble instead of appending.
  static const int userTranscriptJoinGapMs = 2000;

  /// Same modes as [userTranscriptJoinGapMs]; shorter break after .?!
  static const int userTranscriptSentenceFinalGapMs = 1200;

  /// Max listening-phase WW buffer (FIFO trim while scoring wake word).
  /// 32000 samples = 2 s @ 16 kHz — speaker verify pre-roll snapshot.
  static const int wwMaxBufferedSamples = 32000;

  /// Ignore barge-in right after TTS starts (echo path settling).
  static const int interruptionTtsGuardMs = 300;

  /// WW threshold during TTS barge-in. Lower than idle (0.6): firmware AEC
  /// colors near-end speech, so real Hey Noa peaks ~0.35–0.5 while non-wake
  /// speech stays ≤0.1.
  static const double wwInterruptionProbThreshold = 0.35;

  /// Recent audio prepended to the WW buffer when barge-in VAD opens the gate.
  /// 32000 samples = 2 s @ 16 kHz (StageAI VA lookback).
  static const int wwInterruptionPreFillSamples = 32000;

  /// Sustained interruption-VAD frames (~96 ms) before the hybrid barge-in
  /// WW gate opens. Small on purpose — Hey Noa is the real guard.
  static const int wwInterruptionGateOpenFrames = 3;

  /// AC-RMS below which interruption treats a chunk as non-speech.
  static const double interruptionRmsEnergyThreshold = 0.015;

  /// Halo mic + Halo speaker: above quiet TTS leak (~0.01), below soft talk.
  /// 0.022 forced shouting; accepts ~0.016–0.020 owner over typical leak.
  static const double interruptionRmsEnergyThresholdHaloMicHaloSpeaker = 0.016;

  /// Halo mic + phone loudspeaker: phone is far from the glasses mic so TTS
  /// leak is tiny — keep the floor near quiet talk, not near shout.
  static const double interruptionRmsEnergyThresholdHaloMicPhoneSpeaker = 0.012;

  /// Adaptive RMS step-up ratio (Halo mic barge; default ON).
  static const double adaptiveRmsStepRatio = 1.25;

  /// Cap on adaptive RMS gate (loud Halo TTS leak can sit ~0.03–0.05).
  static const double adaptiveRmsStepMaxGate = 0.055;

  /// Extra RMS above leak EMA treated as user speech.
  static const double adaptiveRmsSpeechMargin = 0.008;

  /// EMA time constant for TTS-leak baseline (ms).
  static const int adaptiveRmsStepTauMs = 300;

  /// A barge frame must also clear the loudest recent echo syllable by this
  /// ratio. The EMA sits below Noa's loud syllables, which alone let a
  /// syllable through as a barge (self-interruption).
  static const double adaptiveRmsPeakRatio = 1.25;

  /// Half-life of the echo peak (ms): the bar stays above Noa's next
  /// equally loud syllable for over a second, then falls as Noa gets quieter.
  static const int adaptiveRmsPeakHalfLifeMs = 2000;

  /// Cap on the echo-peak bar, so a very loud speaker never makes barge-in
  /// impossible. Normal speech into the Halo mic on iOS sits around 0.08, so
  /// a higher cap made the user raise their voice to interrupt; SID and the
  /// echo-transcript check still catch Noa's own loud syllables.
  static const double adaptiveRmsPeakMaxGate = 0.07;

  /// Extra RMS-gate hangover after post-TTS deaf (ms).
  static const int postTtsRmsHangoverMs = 600;

  /// Unbroken silence (frames under [vadNegThreshold]) after which a
  /// post-response early-armed Whisper capture whose onset never confirmed is
  /// dropped. A real reply confirms in [vadOnsetFrames] (128 ms); a noise
  /// burst otherwise left Whisper on room tone until the 15 s timeout.
  static const int postResponseEarlyArmDropMs = 1500;

  /// After barge SID reject, suppress re-verify spam (ms).
  static const int bargeSidRejectCooldownMs = 200;

  /// A rejected barge try's speech is kept for the next try only when that
  /// next try starts within this much mic audio (16 kHz samples, 1 s) — the
  /// owner still mid-sentence. Longer gaps drop it (likely echo, or a pause).
  static const int bargeCarryMaxGapSamples = 16000;

  /// Same rule in wall-clock time (mic paused / standby between tries).
  static const int bargeCarryMaxAgeMs = 1500;

  /// A rejected try is carried only if its SID score reached this. Field
  /// 2026-09-22: speaker leak scored 0.05–0.20, the owner's rejected-but-real
  /// tries 0.33–0.42 — so pure echo does not land in the owner's transcript.
  static const double bargeCarryMinSidScore = 0.25;

  /// Full on-device STT seed cap when rejected tries are carried (5 s).
  static const int bargeSeedWithCarryMaxSamples = 80000;

  // ── STT — Whisper ──────────────────────────────────────────────────────────

  /// NPU hardware target for the Whisper encoder (the heavy component).
  static const String whisperEncoderDevice = 'npu';

  /// Whisper decoder device (Noa: both encoder and decoder on NPU).
  static const String whisperDecoderDevice = 'npu';

  /// Max tokens the decoder generates per transcript.
  /// Default upstream is 448+ but normal utterances need far fewer.
  /// Capping at 128 saves 100–300ms per turn.
  static const int whisperMaxTokens = 128;

  /// Cap stalled Whisper `infer` so Listening… cannot hang forever.
  static const Duration whisperInferTimeout = Duration(seconds: 10);

  /// BCP-47 language code passed to Whisper.
  static const String whisperLanguage = 'en';

  /// Safety-net pump of the live Whisper stream: audio normally goes out as
  /// it queues, this catches a quiet tail and surfaces a failed stream.
  static const int speculativeIntervalMs = 500;

  /// Minimum PCM samples worth a Whisper pass (8000 = 0.5 s @ 16 kHz).
  static const int minSamplesForInfer = 8000;

  /// Chunk length for ambient (non-live) note-taking: the clip is rotated to
  /// a fresh Whisper pass about 1 s before this. Conversing turns are not
  /// capped (see SttAudioService.addSamples).
  static const int onDeviceWhisperMaxAccumulationSeconds = int.fromEnvironment(
    'ON_DEVICE_WHISPER_MAX_ACCUM_SECONDS',
    defaultValue: 60,
  );

  /// Samples equivalent at 16 kHz.
  static const int onDeviceWhisperMaxAccumulationSamples =
      onDeviceWhisperMaxAccumulationSeconds * 16000;

  /// Minimum post-wake speech (seconds) before Whisper runs.
  static const double minSpeechDurationSec = 0.1;

  /// [minSpeechDurationSec] as sample count @ 16 kHz.
  static int get minSpeechDurationSamples =>
      (minSpeechDurationSec * 16000).round();

  /// End-of-turn silence in conversing mode. 31 × 32ms ≈ 992ms.
  /// Wider than [silenceFrames] so a brief mid-sentence pause (e.g. right
  /// after the wake word) does not prematurely end the user's turn.
  /// Applies to both Halo and glassless.
  static const int userSpeakingSilenceFrames = 31;

  // ── TTS ────────────────────────────────────────────────────────────────────

  static const String ttsLanguage = 'english';
  static const String ttsDevice = 'npu';

  // ── TTS ducking (barge-in soft interrupt) ─────────────────────────────────
  // Duck depth before barge-in soft-duck of local TTS,
  // then a continuation window before hard-stopping TTS.

  /// Playback gain while ducked (0..1). SDK default 0.1.
  static const double duckDepth = 0.1;

  /// Phone mode on the `record` mic: gain during the barge SID check. Echo
  /// fires this check many times per reply (device 16:26: ~14 dips), and
  /// [duckDepth] made Noa sound quiet; SID still rejects the echo.
  static const double phoneRecordBargeCheckDuckDepth = 0.5;

  /// Ramp duration for duck / restore (ms). SDK default 80.
  static const int duckRampMs = 80;

  /// Continuation window after barge-in WW (ms). SDK default 3000.
  static const int continuationWindowMs = 3000;

  /// Sustained VAD speech within the continuation window (ms). SDK default 100.
  static const int continuationMinSpeechMs = 100;

  // ── Real-Time Interruption ──────────────────────────────────────────────────

  /// VAD threshold while the agent is speaking.
  static const double interruptionVadThreshold = 0.55;

  /// Samples pre-filled into STT after barge-in (and at capture start).
  /// 4800 samples = 300 ms @ 16 kHz.
  /// Captures speech onset (leading consonants/breath) without pulling in
  /// prior assistant TTS audio, preventing TTS bleed after interrupt.
  static const int interruptionPreFillSamples = 4800;

  /// Consecutive non-speech VAD frames before closing the barge-in WW gate.
  /// 47 frames × 32 ms ≈ 1.5 s.
  static const int wwInterruptionGateHangoverFrames = 47;

  /// Phone TTS / non-Halo barge confirm (ms).
  static const int interruptionMinSpeechMs = 160;

  /// Hybrid barge energy confirm before stop-then-verify (ms).
  static const int hybridInterruptionMinSpeechMs = 160;

  /// Halo BLE: short energy confirm before optimistic hard-stop (ms).
  static const int haloStopThenVerifyConfirmMs = 180;

  /// Unused settle (verify-then-stop keeps TTS; kept for docs/tests).
  static const int haloPostStopSidSettleMs = 80;

  /// Halo barge: gather mic while TTS continues, then SID (ms).
  static const int haloPostStopSidGatherMs = 350;

  /// Phone barge: gather mic while TTS continues, then SID (ms).
  /// 250ms gather + 160ms confirm = ~410ms total turnaround, giving Resemblyzer
  /// enough speech samples (>4800) to confirm biometric identity on attempt #1.
  static const int phonePostStopSidGatherMs = 250;

  /// Phone barge after SID accept: continued voiced speech (ms) needed while
  /// TTS stays ducked before it is stopped. Echo at duck depth cannot hold VAD.
  static const int phoneBargeContinueSpeechMs = 320;

  /// Phone barge: silence run (ms) while ducked that marks it as echo.
  static const int phoneBargeContinueSilenceMs = 480;

  /// Phone barge: max wait (ms) for continued speech before restoring TTS.
  static const int phoneBargeContinueWindowMs = 1200;

  /// Phone on the native VP engine: TTS echo is cancelled to ~0 RMS, so an
  /// RMS rise while TTS plays is the user. Dip TTS on it before VAD confirms —
  /// voice processing garbles the user's voice under loud TTS (device 14:18:
  /// rms 0.18–0.29 with VAD 0.00–0.05).
  static const double phoneEarlyDuckRms = 0.05;

  /// Early dip off: device 17:23 showed echo still at rms 0.15–0.70 on the
  /// native engine (VAD silent), so it dipped Noa to 20% every ~2 s with no
  /// user speech. Barge still ducks during the VAD-gated SID check.
  static const bool phoneEarlyDuckEnabled = false;

  /// Consecutive frames above [phoneEarlyDuckRms] to dip (2 × 32 ms).
  static const int phoneEarlyDuckFrames = 2;

  /// Early dip level (the verify path then drops to [duckDepth]).
  static const double phoneEarlyDuckDepth = 0.2;

  /// Quiet run (ms) after an early dip with no confirm → volume restored.
  static const int phoneEarlyDuckReleaseMs = 700;

  /// Native engine: SID ok stops TTS at once when at least this much speech
  /// was heard while ducked; less falls back to the continued-speech wait.
  static const int phoneNativeSidAcceptMinVoicedMs = 96;

  /// Alias of [interruptionMinSpeechMs].
  static const int shortInterruptionMinSpeechMs = interruptionMinSpeechMs;

  /// Legacy longer barge confirm (ms) — unused; kept for docs/tests.
  static const int interruptionLongConfirmMs = 240;

  /// VAD frame duration used by Silero (512 samples @ 16 kHz).
  static const int vadFrameMs = 32;

  /// Frames of interruption-VAD speech to confirm barge-in (phone + Halo).
  static int get interruptionConfirmSpeechFrames =>
      (interruptionMinSpeechMs / vadFrameMs).ceil().clamp(1, 1000);

  static int get hybridInterruptionConfirmSpeechFrames =>
      (hybridInterruptionMinSpeechMs / vadFrameMs).ceil().clamp(1, 1000);

  /// Silence before barge confirm progress resets (ms).
  static const int interruptionMinSilenceMs = 400;

  /// Hybrid silence before barge confirm progress resets (ms).
  static const int hybridInterruptionMinSilenceMs = 400;

  // ── VLM (LFM2.5-VL on-device captioning) ─────────────────────────

  /// NPU target for the full VLM model (`lfm-vl` iOS / `lfm2-vl` Android).
  ///
  /// Must stay on NPU — GPU inference is not permitted in iOS background mode
  /// (`BackgroundExecutionNotPermitted`). Voice models also use the ANE; both
  /// pipelines stay live but share that scheduler (see ON_DEVICE_MODELS.md §14).
  static const String vlmDevice = 'npu';

  /// Fixed prompt for on-device image captioning (Narrative pass-through).
  static const String vlmDefaultCaptionPrompt =
      'Describe the image using concise observations grounded in visible evidence.\n\n'
      'Capture:\n\n'
      'primary activity\n'
      'distinctive people (do not identify)\n'
      'distinctive objects, tools, products, or devices\n'
      'visible screens, documents, signs, books, or text\n'
      'recognizable places or settings\n'
      'distinctive details that help identify the moment\n\n'
      'Avoid:\n\n'
      'speculation\n'
      'emotional interpretation\n'
      'identity or relationship assumptions\n'
      'exhaustive scene description\n'
      'trivial background details\n\n'
      'Preserve the visible details most useful for understanding this moment later.';

  /// Max tokens per on-device caption stream.
  static const int vlmMaxNewTokens = 512;

  /// Android LFM2.5-VL multi_shape preset (`medium` | `high`).
  static const String vlmPreset = 'medium';

  /// Sampling params for on-device caption streaming.
  static const double vlmTemperature = 0.1;
  static const double vlmMinP = 0.15;
  static const double vlmRepetitionPenalty = 1.05;

  /// Back-pressure bound for the [VisionLanguageService] frame queue.
  /// When full, the oldest pending frame is dropped — vision must never build
  /// unbounded memory or starve the voice pipeline it runs alongside.
  static const int vlmMaxQueueDepth = 4;

  /// Heavy vision (VLM caption / Gemma) stays paused this long after an
  /// explicit voice intent (wake word, Halo button, standby wake) so the real
  /// voice signals (VAS phase, note-taking, STT) have time to take over.
  static const Duration vlmVoicePreemptHold = Duration(seconds: 5);

  /// Pause periodic photo capture when VLM queue depth reaches this threshold.
  static const int vlmCapturePauseQueueDepth = 2;

  /// Deferred unique scenes while conversing — flush on capturing idle.
  /// CLIP already drops duplicates; this cap is a last-resort OOM bound.
  static const int vlmDeferredBufferMaxFrames = 40;

  /// Max bytes in deferred buffer (~24 MB) before oldest unique frames drop.
  static const int vlmDeferredBufferMaxBytes = 24 * 1024 * 1024;

  /// Skip VLM when MobileCLIP image similarity exceeds threshold.
  static const bool vlmSceneGateEnabled = true;

  /// Cosine similarity below this triggers VLM (scene changed).
  static const double vlmSceneChangeThreshold = 0.85;

  /// Embed VLM captions with Embedding Gemma when caption tier includes Gemma.
  static const bool vlmCaptionEmbeddingEnabled = true;

  /// Default for uploading caption embeddings to LiveKit (no server side
  /// yet, so off).
  static const bool vlmEmbeddingUploadEnabled = false;

  // ── Form-fill Dynamic Timeout ───────────────────────────────────────────────
  /// Full on-device: onset cannot beat the 15s encounter listen window.
  static const int formFillOnsetTimeoutSecFull = 15;

  /// Hybrid / cloud (if form-fill is armed): match the 20s response window.
  static const int formFillOnsetTimeoutSecHybridCloud = 20;

  /// Alias for full-tier onset; prefer [formFillOnsetTimeoutSecForSpeechTier].
  static const int formFillOnsetTimeoutSec = formFillOnsetTimeoutSecFull;

  static const int formFillInactivityTimeoutSec = 5;
  static const double formFillOnsetThreshold = 0.2;

  /// Silence frames for form-fill end-of-speech (45 × 32 ms ≈ 1.44 s).
  static const int formFillSilenceFrames = 45;

  /// Speech onset frames for form-fill (2 × 32 ms = 64 ms).
  static const int formFillOnsetFrames = 2;

  /// VAD probability floor for offline speech-span extraction (speaker-id
  /// embed refine). Intentionally lower than [vadThreshold] so short
  /// phonemes are kept for embedding.
  static const double vadSpeechSpanThreshold = 0.5;

  static int formFillOnsetTimeoutSecForSpeechTier({
    required bool usesOnDeviceSpeech,
  }) {
    return usesOnDeviceSpeech
        ? formFillOnsetTimeoutSecFull
        : formFillOnsetTimeoutSecHybridCloud;
  }
}
