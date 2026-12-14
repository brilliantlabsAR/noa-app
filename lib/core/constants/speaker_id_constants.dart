/// Speaker verification enrollment and runtime tuning.
abstract final class SpeakerIdConstants {
  SpeakerIdConstants._();

  /// First enrollment line — also used as legacy single-phrase metadata.
  static const calibrationPhrase = 'Hey Noa, what is the weather today?';

  /// Read-aloud lines for multi-take enrollment (1-based take → index 0..4).
  /// Takes 1–3 required; 4–5 only after save-quality fail.
  static const enrollmentPhrases = <String>[
    'Hey Noa, what is the weather today?',
    'Hey Noa, what time is it right now?',
    'Hey Noa, tell me something interesting.',
    'Hey Noa, how are you doing today?',
    'Hey Noa, remind me what day it is.',
  ];

  /// Shown on Halo + enrollment UI while the user reads the phrase aloud.
  static const calibrationDisplayPrompt =
      'Say "Hey Noa, what is the weather today?"';

  /// v4: multi-take enrollment — embed loudest 2 s per take, average + re-norm.
  /// Keep at 4 so existing saved profiles are not wiped for multi-phrase UX.
  static const calibrationPhraseVersion = 4;

  /// 1-based take number → phrase to read (clamped to [enrollmentPhrases]).
  static String phraseForTake(int takeNumber) {
    if (enrollmentPhrases.isEmpty) {
      return calibrationPhrase;
    }
    final i = (takeNumber - 1).clamp(0, enrollmentPhrases.length - 1);
    return enrollmentPhrases[i];
  }

  /// UI / Halo prompt for a 1-based take number.
  static String displayPromptForTake(int takeNumber) {
    return 'Say "${phraseForTake(takeNumber)}"';
  }

  static const sampleRate = 16000;

  /// Number of enrollment takes — required [enrollmentTakeCountMin], optional
  /// extras up to [enrollmentTakeCountMax] (SDK 3–5; online blend later to 20).
  static const enrollmentTakeCountMin = 3;

  static const enrollmentTakeCountMax = 5;

  /// Required first-enroll takes (alias of [enrollmentTakeCountMin]).
  static const enrollmentTakeCount = enrollmentTakeCountMin;

  /// Embed window per take — loudest 2 s @ 16 kHz.
  static const enrollEmbedWindowSamples = 2 * sampleRate;

  /// Min capture *after* speech onset (excludes preroll) before silence end.
  /// Restored to 5 s — 2.5 s + preroll counted toward the budget cut speech short.
  static const enrollmentDurationSec = 5.0;

  /// Max capture after speech onset (excludes preroll).
  static const enrollmentMaxDurationSec = 5.0;

  /// Quiet stretch after [enrollmentDurationSec] ends the take early.
  static const enrollmentEndSilenceSec = 0.75;

  /// Silence when recent RMS < max([minRms], peak × this).
  static const enrollmentSilenceRelativeOfPeak = 0.12;

  /// Wait for speech after mic is live.
  static const enrollmentSpeechOnsetTimeoutSec = 8.0;

  /// Skip PCM after mic start before VAD onset (~500 ms @ 16 kHz).
  /// LC3 MDCT settle after mic restart is often longer than 350 ms.
  static const enrollmentOnsetIgnoreSamples = 8000;

  /// Min mean RMS to accept VAD speech onset.
  static const enrollmentOnsetMinRms = 0.012;

  /// Audio kept before onset sample (~1.5 s @ 16 kHz).
  static const enrollmentSpeechPrerollSamples = sampleRate + sampleRate ~/ 2;

  /// At least this much PCM after mic is live (Apple lab min sample 1.5 s).
  static const minEnrollmentSamples = sampleRate + sampleRate ~/ 2;

  static const minRms = 0.005;

  /// Android phone enrollment mic-liveness floor only — not speech quality.
  ///
  /// Android cold-start often emits exact zeros; quiet-room ambient is ~1e-3.
  /// Gating on [minRms] wrongly fails "We didn't hear the mic" before the user
  /// speaks. Keep this far below ambient, above true all-zero buffers.
  /// iOS enrollment does not use this gate.
  static const enrollmentMicLiveMinRms = 0.0001;

  /// Cosine similarity threshold for idle wake-word verify (phone / glassless).
  ///
  /// Field: legitimate "Hey Noa" often lands ~0.23–0.29 against a fresh phone
  /// enrollment (WW ring clip ≠ full calibration phrase). 0.30 was rejecting
  /// real owner wakes; align with Halo idle floor.
  static const verifyThresholdPhone = 0.25;

  /// Idle verify on Halo BLE — LC3 mic scores lower than phone.
  static const verifyThresholdHaloBle = 0.25;

  /// Barge-in verify (phone / glassless).
  static const verifyInterruptionThresholdPhone = 0.25;

  /// Barge-in verify while TTS plays on the phone loudspeaker.
  ///
  /// Phone loudspeaker echo into the phone mic scores lower than idle wake
  /// (~0.15–0.25 vs enrolled ~0.30+). Same phenomenon as Halo BLE but more
  /// severe: phone speaker is much closer to the phone mic than Halo speaker
  /// is to Halo mic.
  /// Kept at 0.25 (same as [verifyInterruptionThresholdPhone]) — lowering to
  /// 0.18 caused the TTS echo itself to pass initial SID and trigger repeated
  /// duck→duck_commit_rejected→restore cycles without ever committing.
  /// Real barge-in scores are 0.20–0.43 and pass at 0.25.
  static const verifyInterruptionThresholdPhoneSpeakerEcho = 0.25;

  /// Barge-in verify on Halo BLE while TTS still plays (verify-then-stop).
  ///
  /// Mid-TTS clips score lower than idle wake (~0.30–0.40) due to leak.
  /// 0.18 accepts quiet owner over TTS without needing shout; leak-only
  /// rejects still leave TTS playing.
  static const verifyInterruptionThresholdHaloBle = 0.18;

  /// Mid-TTS Halo barge clip at or below this RMS is echo-level energy.
  ///
  /// Field 2026-09-17 (two sessions): speaker leak into the Halo mic measured
  /// rms 0.011–0.025; owner barges at normal voice measured rms 0.045–0.14.
  static const haloBargeEchoLevelMaxRms = 0.035;

  /// SID floor for an echo-level mid-TTS Halo clip.
  ///
  /// SID cannot separate leak from owner at echo energy: leak scored
  /// 0.12–0.40 (0.29/0.30/0.32/0.37/0.40 all barged with the agent's own
  /// words at the earlier 0.28 floor). Only a strong owner match passes here.
  /// Normal speaking voice is louder than leak and keeps the 0.18 floor, so
  /// the owner never has to raise their voice.
  static const verifyInterruptionThresholdHaloBleEchoLevel = 0.45;

  /// Below this SID score a barge followed by almost no speech is dropped as
  /// self-echo. Field 10-07: echo accepted at 0.196 / 0.205 / 0.269; owner
  /// barges scored 0.30–0.50 (one 0.245 had 416 ms of speech and is kept).
  static const selfBargeMaxSidScore = 0.30;

  /// Required SID score for a Halo barge clip while TTS still plays.
  static double haloMidTtsBargeThreshold(double rms) {
    return rms <= haloBargeEchoLevelMaxRms
        ? verifyInterruptionThresholdHaloBleEchoLevel
        : verifyInterruptionThresholdHaloBle;
  }

  /// Min RMS for phone soft-duck barge SID / duck continuation.
  static const bargeAcceptMinRms = 0.022;

  /// Post-stop Halo SID floor — energy already confirmed mid-TTS.
  /// Idle wake accepts ~0.012; 0.022 was rejecting quiet owner (rms≈0.016).
  static const bargePostStopSidMinRms = 0.010;

  static double verifyThresholdForSession({required bool glasslessPhone}) {
    return glasslessPhone ? verifyThresholdPhone : verifyThresholdHaloBle;
  }

  static double verifyInterruptionThresholdForSession({
    required bool glasslessPhone,
  }) {
    return glasslessPhone
        ? verifyInterruptionThresholdPhone
        : verifyInterruptionThresholdHaloBle;
  }

  /// Minimum normalized word overlap vs [calibrationPhrase] for STT validation.
  static const sttMatchMinRatio = 0.65;

  /// After embed, enroll clip must self-verify at least this cosine similarity.
  /// (Same clip vs its own embedding — a deterministic-pipeline sanity check.)
  static const enrollSelfCheckMinScore = 0.70;

  /// Cross-window quality gate: a second speechy 2 s window must also match
  /// the saved profile. Trailing hush after the phrase is skipped — that used
  /// to fail save after a good 5 s take. Runtime wake still uses a ~2 s clip.
  static const enrollCrossWindowMinScore = 0.35;

  /// 2 s @ 16 kHz — matches the runtime wake-word verify snapshot length.
  static const enrollCrossWindowSamples = 2 * sampleRate;

  /// Keep at least this much tail audio when hush-trimming the enroll clip.
  static const enrollTrimMinKeepSamples = enrollCrossWindowSamples;

  /// Second 2 s must be at least this fraction of the loudest-window RMS.
  /// Phone-mic hush after the phrase often exceeds [minRms] and used to
  /// fail save at cosine ~0.06 against a good profile.
  static const enrollCrossWindowMinRmsRatio = 0.40;

  /// Skip the cross-window gate when the trimmed clip is barely longer than
  /// the window itself (the full-clip self-check already covers it).
  static const enrollCrossWindowMinClipSamples =
      enrollCrossWindowSamples + sampleRate;

  /// Minimum VAD speech frames in the enrollment clip (~512 samples / frame).
  static const minVadSpeechFrames = 8;

  /// Online blend: only fold clips scoring at least this (above WW floor ~0.25).
  static const onlineBlendMinScore = enrollCrossWindowMinScore;

  /// Minimum gap between online blends of short wake clips.
  static const onlineBlendInterval = Duration(hours: 24);

  /// Long user utterances can blend sooner — more speech, better embedding.
  static const onlineBlendLongUtteranceMinSec = 4.0;

  static const onlineBlendLongUtteranceMinSamples = 4 * sampleRate;

  /// Floor between long-utterance blends so every sentence is not folded in.
  static const onlineBlendLongUtteranceInterval = Duration(minutes: 10);

  /// Noisy-condition cap (~2× fewer false negatives).
  static const onlineBlendMaxSamples = 20;

  /// Legacy single-profile file (before one profile per mic). Migrated on
  /// restore to the route file matching its `micRoute`.
  static const enrollmentFileName = 'speaker_id_enrollment.json';

  /// One saved voice profile per mic route, so Halo ↔ Phone switches do not
  /// force a re-enroll.
  static String enrollmentFileNameForRoute(String micRoute) =>
      'speaker_id_enrollment_$micRoute.json';

  /// One voice profile per account and mic: a new account on the same phone
  /// must never inherit the last user's voiceprint.
  static String enrollmentFileNameForUserRoute(
    String userId,
    String micRoute,
  ) => 'speaker_id_enrollment_${userId}_$micRoute.json';

  /// Persisted with enrollment so verify uses the same mic domain as calibration.
  static const micRoutePhone = 'phone';

  static const micRouteHalo = 'halo';

  static String micRouteForSession({required bool glasslessPhone}) {
    return glasslessPhone ? micRoutePhone : micRouteHalo;
  }
}
