import 'package:noa/services/voice/lexical_hold.dart';

/// Local Smart Turn owns EOT only in hybrid / full on-device.
abstract final class SmartTurnLocalEndpointing {
  SmartTurnLocalEndpointing._();

  /// EOT reasons that seal a local turn, so a raced one during barge grace
  /// must reset the deferred COMMIT. Keep in sync with the reasons passed to
  /// `_finishUserTurnAfterEot` — a reason missing here leaves `policy.committed`
  /// stuck and later frames never seal. `hard-silence-cap` is deliberately
  /// absent: no grace may hold a turn past it.
  static const Set<String> _localSealReasons = {
    'smart-turn',
    'silence-ceiling',
    'adaptive-floor',
    'lexical-floor',
    'turn-watchdog',
    'held-clip-no-followup',
    'held-clip-quiet-again',
    'vad-silence',
    'empty-split',
  };

  /// Post-wake hold released by evidence, not by time (TheStage AppleSDK
  /// eaaa928 C2). Holding for a flat [ceilingMs] turns every quick question
  /// into a ≥ 3 s wait; the hold drops once [releaseSpeechMs] of speech has
  /// followed the wake (the request has started — the policy decides from
  /// here), with [ceilingMs] as the safety cap. `releaseSpeechMs <= 0` is the
  /// timer-only hold.
  static bool wakeHoldOpen({
    required int listenedMs,
    required int voicedMs,
    required int ceilingMs,
    required int releaseSpeechMs,
  }) {
    if (listenedMs >= ceilingMs) {
      return false;
    }
    if (releaseSpeechMs <= 0) {
      return true;
    }
    return voicedMs < releaseSpeechMs;
  }

  /// Policy-independent silence backstop (AppleSDK `turn_hard_silence_cap`):
  /// a turn that heard speech ends after [capMs] of silence no matter what a
  /// hold, grace, lexical veto or stuck probe thinks. Never while a finish is
  /// already running.
  static bool shouldForceHardSilenceCap({
    required int silenceMs,
    required int capMs,
    required bool heardSpeech,
    required bool finishInFlight,
  }) {
    if (capMs <= 0 || !heardSpeech || finishInFlight) {
      return false;
    }
    return silenceMs >= capMs;
  }

  /// Commit veto (both modes): the transcript cannot be a finished request —
  /// it ends in a word that cannot close a sentence, or it is only the wake
  /// phrase ("Hey Noa" then a pause). Full on-device checks Whisper's text;
  /// hybrid checks the live cloud transcript before `commit_turn`, so there is
  /// nothing to undo. At most once per turn, so a user who really stopped on
  /// "and" still gets an answer.
  static bool shouldVetoCommit({
    required bool enabled,
    required String transcript,
    required int vetoCount,
    String language = 'en',
  }) {
    final text = transcript.trim();
    if (!enabled || vetoCount > 0 || text.isEmpty) {
      return false;
    }
    return lexicalHold(text, language: language) || isWakePhraseOnly(text);
  }

  /// Rule tag for a held transcript, for logs: `wake-phrase`, or the
  /// [lexicalHoldReason] tag (`tail:to`, `modal-subject`, …). `null` when
  /// neither rule holds.
  static String? commitVetoReason(String transcript, {String language = 'en'}) {
    final text = transcript.trim();
    if (text.isEmpty) {
      return null;
    }
    if (isWakePhraseOnly(text)) {
      return 'wake-phrase';
    }
    return lexicalHoldReason(text, language: language);
  }

  /// `wake-phrase` or `lexical` — which rule [shouldVetoCommit] applied.
  static String commitVetoKind(String transcript) {
    return isWakePhraseOnly(transcript) ? 'wake-phrase' : 'lexical';
  }

  static const Set<String> _wakeGreetingTokens = {
    'hey',
    'hi',
    'hello',
    'ok',
    'okay',
  };

  /// How STT spells the wake name.
  static const Set<String> _wakeNameTokens = {
    'noa',
    'noah',
    'nora',
    'nova',
    'noha',
  };

  static final RegExp _leadingWakePhrase = RegExp(
    r"^\s*((?:(?:hey|hi|hello|ok|okay)[\s,.!]+)+)?(noa|noah|nora|nova|noha)\b([\s,.!?]*)",
    caseSensitive: false,
  );

  /// Removes a leading "Hey Noa," from the first transcript after a wake word.
  ///
  /// The wake fire can land before the phrase is spoken (scored from the onset
  /// ring), so the audio prefill cut cannot always keep "Hey Noah" out of STT.
  /// Only strips a greeting + name, or a bare name followed by punctuation —
  /// "Nora is my sister" is kept. Wake-phrase-only text is returned unchanged.
  static String stripLeadingWakePhrase(String transcript) {
    final match = _leadingWakePhrase.firstMatch(transcript);
    if (match == null) {
      return transcript;
    }
    final hasGreeting = match.group(1) != null;
    final trailing = match.group(3) ?? '';
    if (!hasGreeting && !trailing.contains(RegExp(r'[,.!?]'))) {
      return transcript;
    }
    final rest = transcript.substring(match.end).trim();
    if (rest.isEmpty) {
      return transcript;
    }
    return rest[0].toUpperCase() + rest.substring(1);
  }

  /// True when [transcript] is nothing but the wake phrase — a name, with at
  /// most a greeting around it. The lexical tables cannot see this ("Noa" can
  /// end a sentence), and releasing the wake hold on speech would otherwise
  /// send "Hey Noa" as the request.
  static bool isWakePhraseOnly(String transcript) {
    final tokens = transcript
        .toLowerCase()
        .split(RegExp(r"[^a-z']+"))
        .where((t) => t.isNotEmpty);
    var sawName = false;
    for (final token in tokens) {
      if (_wakeNameTokens.contains(token)) {
        sawName = true;
      } else if (!_wakeGreetingTokens.contains(token)) {
        return false;
      }
    }
    return sawName;
  }

  /// Turn watchdog (AppleSDK eaaa928): the policy classified COMMIT at
  /// [committedAt] but nothing has started finishing the turn.
  static bool shouldFireTurnWatchdog({
    required DateTime? committedAt,
    required DateTime now,
    required int watchdogMs,
    required bool finishInFlight,
  }) {
    if (committedAt == null || finishInFlight) {
      return false;
    }
    return now.difference(committedAt).inMilliseconds >= watchdogMs;
  }

  /// Barge-grace early exit in finish-after-EOT must reset deferred COMMIT.
  /// Otherwise `policy.committed` sticks and later frames never seal.
  /// Release the post-barge grace once real speech has followed the barge.
  /// [voicedMsSinceBarge] counts strong frames only, so TTS tail and room
  /// noise under the speech bar never release it.
  static bool shouldReleaseBargeGrace({
    required bool graceOpen,
    required int voicedMsSinceBarge,
    required int releaseMs,
  }) {
    if (!graceOpen) {
      return false;
    }
    return voicedMsSinceBarge >= releaseMs;
  }

  /// Release the post-barge grace once the interrupt has clearly ended. A
  /// short interrupt lives entirely in the SID-verified seed, so
  /// [shouldReleaseBargeGrace] never sees a strong frame after the barge;
  /// silence after a captured utterance is the other proof it is over.
  /// The accepted barge was most likely the agent's own echo: it only just
  /// passed SID and the grace then closed on silence with almost no speech
  /// behind the cut. Field 10-07: echo accepted at 0.196 / 0.205 / 0.269 with
  /// 32 / 288 / 288 ms after the cut, transcribed as the agent's own sentence
  /// ("Almost certainly." while it said "…almost certainly the trigger") and
  /// answered. Real interrupts kept talking (grace released on 384–416 ms of
  /// speech). Field 10-08 (iOS): real interrupts also scored 0.183 / 0.241
  /// with a pause after the cut, so this only marks the turn as suspect —
  /// the transcript decides ([transcriptEchoesNoa]).
  static bool shouldDropLikelySelfBarge({
    required bool bargeSeeded,
    required bool graceEndedShort,
    required double? acceptedSidScore,
    required double maxSidScore,
  }) {
    if (!bargeSeeded || !graceEndedShort || acceptedSidScore == null) {
      return false;
    }
    return acceptedSidScore < maxSidScore;
  }

  /// True when a suspect barge's [transcript] is only Noa's own words:
  /// at least [minWords] words, all of them one run in [noaText]. A single
  /// word ("Agree", "Stop") never counts, and any word Noa did not say
  /// ("I agree with that" vs "…agree…") sends the turn. Words compare
  /// without a contraction ending, since Whisper often hears "you'd" as
  /// "you" or "that's" as "that".
  static bool transcriptEchoesNoa({
    required String transcript,
    required String noaText,
    int minWords = 2,
  }) {
    final said = _echoWords(transcript);
    final noa = _echoWords(noaText);
    if (said.length < minWords || noa.length < said.length) {
      return false;
    }
    for (var start = 0; start + said.length <= noa.length; start++) {
      var all = true;
      for (var i = 0; i < said.length; i++) {
        if (noa[start + i] != said[i]) {
          all = false;
          break;
        }
      }
      if (all) {
        return true;
      }
    }
    return false;
  }

  static final _echoWordSplit = RegExp(r"[^a-z0-9']+");

  static List<String> _echoWords(String text) => text
      .toLowerCase()
      .replaceAll('\u2019', "'")
      .split(_echoWordSplit)
      .map(_contractionStem)
      .where((w) => w.isNotEmpty)
      .toList();

  /// "you'd" → "you", "we're" → "we"; a leading or bare apostrophe stays.
  static String _contractionStem(String word) {
    final i = word.indexOf("'");
    if (i <= 0) {
      return word;
    }
    return word.substring(0, i);
  }

  static bool shouldReleaseBargeGraceOnSilence({
    required bool graceOpen,
    required bool hasUtterance,
    required int silenceMsSinceSpeech,
    required int releaseSilenceMs,
  }) {
    if (!graceOpen || !hasUtterance) {
      return false;
    }
    return silenceMsSinceSpeech >= releaseSilenceMs;
  }

  /// Voiced ms fed to the smart-turn policy. A barge seed is SID-verified
  /// speech the VAD counted before the turn opened, so a short interrupt
  /// ("Perfect.") left the post-barge count under [minSpeechMs]: the policy
  /// never probed and the turn waited out the 2 s silence floor (2.7–2.9 s
  /// word→COMMIT in the field). The seed alone meets the minimum.
  static int policyVoicedMs({
    required int voicedMs,
    required bool bargeSeeded,
    required int minSpeechMs,
  }) {
    if (bargeSeeded && voicedMs < minSpeechMs) {
      return minSpeechMs;
    }
    return voicedMs;
  }

  /// Whether a local turn's capture carried speech worth a Whisper pass.
  /// A barge seed is SID-verified speech by construction. Otherwise the VAD
  /// must have seen either a little strong speech or a run of soft frames —
  /// a wake phrase followed by nothing leaves neither, and Whisper invents
  /// words on near-silence.
  static bool hasSpeechEvidenceForWhisper({
    required bool bargeSeeded,
    required int strongVoicedMs,
    required int softVoicedFrames,
    required int minStrongMs,
    required int minSoftFrames,
  }) {
    if (bargeSeeded) {
      return true;
    }
    if (strongVoicedMs >= minStrongMs) {
      return true;
    }
    return softVoicedFrames >= minSoftFrames;
  }

  /// Whether a final EOT drops the turn instead of running Whisper: the VAD
  /// saw no speech and nothing else proves a person spoke. This gate throws a
  /// user's words away, so every exception to it is listed here — live text
  /// alone is what Whisper invents on room tone, and only counts when the
  /// words can sit in the prefill, which the VAD counters never see (a
  /// one-breath wake, "Hey Noa, how are you?").
  static bool shouldAbandonTurnWithoutSpeechEvidence({
    required bool continueListening,
    required bool speechEvidence,
    required bool hasHeldText,
    required bool hasWakeTurnLiveText,
  }) {
    if (continueListening || speechEvidence || hasHeldText) {
      return false;
    }
    return !hasWakeTurnLiveText;
  }

  /// Whether a turn reopened by the lexical veto ends by sending the held
  /// text alone, skipping Whisper on the reopened clip. Less than
  /// [minResumeSpeechMs] of voice since the reopen means nothing was said
  /// and the clip is room tone,
  /// and Whisper invents words on it ("…the new technology of And what?").
  /// Carried voice means the user spoke during the decode, which the reset
  /// VAD counters never saw — keep Whisper then; a barge seed is speech too.
  static bool shouldSendHeldTextWithoutClip({
    required bool continueListening,
    required int voicedMsSinceReopen,
    required int minResumeSpeechMs,
    required bool bargeSeeded,
    required bool hasHeldText,
    required bool lexicalReopenWithoutCarry,
  }) {
    return !continueListening &&
        !bargeSeeded &&
        voicedMsSinceReopen < minResumeSpeechMs &&
        hasHeldText &&
        lexicalReopenWithoutCarry;
  }

  /// Pause-resume may seal a clip only when it can hold words: the capture
  /// is long enough and either the VAD saw voice since the last reset or the
  /// clip is a barge seed. A silence-only clip B (breath, room tone after a
  /// grunt barge) split every 900 ms otherwise — five empty Whisper runs
  /// in a row in the field.
  static bool clipHasUtteranceForSplit({
    required bool enoughSamples,
    required bool sawVoiceSinceReset,
    required bool bargeSeeded,
  }) {
    if (!enoughSamples) {
      return false;
    }
    return sawVoiceSinceReset || bargeSeeded;
  }

  static bool shouldResetDeferredCommitOnBargeGraceFinish({
    required bool continueListening,
    required bool inBargeListenGrace,
    required String reason,
  }) {
    return !continueListening &&
        inBargeListenGrace &&
        _localSealReasons.contains(reason);
  }
}
