import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/services/voice/pause_resume_turn_split.dart';
import 'package:noa/services/voice/smart_turn_local_endpointing.dart';
import 'package:noa/services/voice/stt/assistant_name_fix.dart';
import 'package:noa/services/voice/stt/on_device_listening_bubble.dart';
import 'package:noa/services/voice/stt/streaming_whisper_transcriber.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';
import 'package:noa/services/voice/whisper_stream_session.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'stt_audio_service.g.dart';

// ──────────────────────────────────────────────────────────────────────────────
// On-device STT (Speech-to-Text) service
// ──────────────────────────────────────────────────────────────────────────────
//
// Accumulates decoded PCM audio (16 kHz float64 samples from VAD pipeline) and
// transcribes it locally using the QlipSdk Whisper model.
//
// Whisper streams through [StreamingWhisperTranscriber] (`infer_stream`, iOS
// and Android full on-device): only new audio crosses the bridge, text arrives
// live, finish just flushes. When the SDK refuses or breaks a stream, the clip
// gets one whole-clip Whisper pass at finish — the capture buffer holds it all.
// This service owns the capture buffer, turn state, held / vetoed text and the
// dispatch to LiveKit; [OnDeviceListeningBubble] is its only path to the chat
// overlay. Whisper encoder stays loaded for the voice session.
//
// Usage:
//   1. Service is initialized when VAS transitions to conversing.
//   2. Feed audio via [addSamples] from the decoded LC3 pipeline.
//   3. Call [finishTranscribeAndSend] when VAD detects end-of-speech.
//   4. The result is sent to LiveKit via [sendChatText].
// ──────────────────────────────────────────────────────────────────────────────

@Riverpod(keepAlive: true)
class SttAudioService extends _$SttAudioService {
  static final _log = Logger('STT');

  // Streaming timings live in PipelineConfig.

  static const _whisperModel = ModelConstants.whisperModelName;

  // ── Runtime ────────────────────────────────────────────────
  List<double> _accumulationBuffer = [];
  bool _active = false;
  bool _finishing = false;
  bool _capturedSpeechMode = false;

  /// Chat row key for the open capture clip's live transcript (Whisper stream).
  String? _capturedLiveId;
  static int _capturedLiveOrdinal = 0;

  /// [VoiceSessionMode] bound by LiveKit at session join (same synchronous
  /// block as `ConversationCoordinator.bindVoiceSessionMode`). Per-STT-event
  /// reads use this instead of a provider lookup.
  VoiceSessionMode _boundMode = VoiceSessionMode.hybridListening;

  void bindVoiceSessionMode(VoiceSessionMode mode) {
    _boundMode = mode;
  }

  /// Prefill sample count (wake tail); excluded from min speech duration.
  int _prefillSampleCount = 0;

  /// Set when [finishTranscribeAndSend] successfully dispatched text to the agent.
  bool _lastFinishDispatchedText = false;

  /// Pause-resume clip A text. Sent only on a real EOT so the agent does
  /// not start answering a mid-thought hitch.
  String _openTurnHeldText = '';

  @override
  bool build() => false; // state = isActive

  late final OnDeviceListeningBubble _bubble = OnDeviceListeningBubble(
    ref: ref,
    mode: () => _boundMode,
  );

  late final StreamingWhisperTranscriber _streaming =
      StreamingWhisperTranscriber(
        ensureWhisperReady: () => ref
            .read(modelRegistryProvider.notifier)
            .ensureWhisperReadyForInference(),
        language: () => ref.read(currentVoiceLanguageProvider).whisperCode,
        isMounted: () => ref.mounted,
      );

  /// Whether text that Whisper finished after the conversation closed is
  /// dropped. Sending it would reopen the conversation, so a timeout may be
  /// recovered but a goodbye never is.
  @visibleForTesting
  static bool shouldDiscardLateText({
    required ConversationPhase phase,
    required bool endedByGoodbye,
    required bool canRecoverFromTimeout,
    required bool roomComingBack,
  }) {
    if (endedByGoodbye) {
      return true;
    }
    return phase == ConversationPhase.idle &&
        !canRecoverFromTimeout &&
        !roomComingBack;
  }

  /// True while [finishTranscribeAndSend] is transcribing and/or dispatching to LK.
  bool get isFinishing => _finishing;

  /// Whether the last [finishTranscribeAndSend] sent chat text (vs empty/failed).
  bool get lastFinishDispatchedText => _lastFinishDispatchedText;

  /// Capturing-mode ambient Whisper (never [sendChatText]).
  bool get isCapturedSpeechActive => _capturedSpeechMode && _active;

  /// True when pause-resume clip A is held awaiting seal.
  bool get hasOpenTurnHeldText => _openTurnHeldText.trim().isNotEmpty;

  /// One lexical veto per user turn (AppleSDK B4).
  bool _lexicalVetoUsed = false;
  bool _lastFinishLexicalVeto = false;

  /// First transcript of a wake-word turn — strip a leading "Hey Noa,".
  bool _stripWakePhrasePending = false;

  /// Samples fed to the open clip (prefill + capture), never trimmed — the
  /// same count the live Whisper stream has been handed.
  int _clipSampleCount = 0;

  /// [_clipSampleCount] at the policy's last confident voiced frame.
  int _speechEndSamples = 0;

  /// Last text the live Whisper stream painted for the open clip.
  String _liveStreamText = '';

  /// The open clip already has real words from the live stream.
  ///
  /// A one-breath wake ("Hey Noa, how are you doing?") leaves no VAD speech
  /// after the wake fire, so the EOT evidence gate would drop a turn Whisper
  /// had already transcribed. Wake-phrase-only text does not count.
  bool get hasLiveStreamText {
    final text = _liveStreamText.trim();
    return text.isNotEmpty && !SmartTurnLocalEndpointing.isWakePhraseOnly(text);
  }

  /// Live text that proves the user spoke without any VAD evidence: only a
  /// wake-opened capture, whose prefill holds the words said in the same
  /// breath as "Hey Noa". Every other capture is opened by the VAD, so its
  /// proof is the VAD's voiced frames — text alone may be Whisper inventing
  /// words on room tone.
  bool get hasWakeTurnLiveText {
    return _openedAfterWakeWord && hasLiveStreamText;
  }

  bool _openedAfterWakeWord = false;

  /// The open capture was started by a wake word (diagnostics).
  bool get openedAfterWakeWord => _openedAfterWakeWord;

  /// The last [finishTranscribeAndSend] held its text because it ended
  /// mid-sentence; VAS reopens the turn via [resumeAfterLexicalVeto].
  bool get lastFinishLexicalVeto => _lastFinishLexicalVeto;

  /// Which rule vetoed the last finish (`lexical` / `wake-phrase`).
  String get lastFinishVetoKind => _lastFinishVetoKind;
  String _lastFinishVetoKind = 'lexical';

  /// The open clip is transcribed by a live Whisper stream.
  bool get isWhisperStreaming => _streaming.isActive;

  // ──────────────────────────────────────────────────────────────
  // Public API
  // ──────────────────────────────────────────────────────────────

  /// Start accumulating audio for a new utterance.
  /// Call this when the user begins speaking (wake-word detected / conversing).
  void startAccumulation({bool clearHeldText = true}) {
    startAccumulationWithPrefill(const [], clearHeldText: clearHeldText);
  }

  /// Start STT accumulation, optionally pre-filling with recent PCM (e.g. WW tail).
  /// Set [clearHeldText] false to keep pause-resume held clip-A text.
  /// Set [afterWakeWord] when a wake word opened this turn.
  void startAccumulationWithPrefill(
    List<double> prefill, {
    bool clearHeldText = true,
    bool afterWakeWord = false,
  }) {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    _capturedSpeechMode = false;
    _accumulationBuffer.clear();
    _liveStreamText = '';
    if (clearHeldText) {
      _openTurnHeldText = '';
      _lexicalVetoUsed = false;
      _stripWakePhrasePending = afterWakeWord;
      _openedAfterWakeWord = afterWakeWord;
    }
    _prefillSampleCount = prefill.length;
    if (prefill.isNotEmpty) {
      _accumulationBuffer.addAll(prefill);
    }
    _clipSampleCount = _accumulationBuffer.length;
    _speechEndSamples = 0;
    _cancelWhisperStream();
    _active = true;
    state = true;

    _ensureConversingLatencyTurn();

    // Keep the encoder resident for the turn — no per-clip unload.
    unawaited(
      ref.read(modelRegistryProvider.notifier).ensureWhisperReadyForInference(),
    );

    _ensureWhisperStream();
    _bubble.begin();
    _log.info('[STT] Started accumulation (prefill=${prefill.length} samples)');
  }

  void _ensureConversingLatencyTurn() {
    final mode = _boundMode;
    final isHalo = !ref.read(glasslessModeNotifierProvider);
    final tracker = ref.read(voiceTurnLatencyTrackerProvider.notifier);
    tracker.ensureOpenUtteranceTurn(
      mode: mode,
      device: isHalo ? 'Halo' : 'Phone',
      route: UserPrefs().audioOutputRoute,
    );
    tracker.recordUserSpeechStart();
  }

  /// Samples currently buffered for the active conversing utterance.
  int get accumulationSampleCount => _accumulationBuffer.length;

  /// Snapshot of buffered utterance PCM (16 kHz floats) for smart-turn EOT.
  List<double> accumulationTailSnapshot(int maxSamples) {
    final length = _accumulationBuffer.length;
    if (length <= maxSamples) {
      return List<double>.of(_accumulationBuffer);
    }
    return _accumulationBuffer.sublist(length - maxSamples);
  }

  List<double> accumulationSamplesSnapshot() =>
      List<double>.of(_accumulationBuffer);

  /// Speech stopped a couple of frames past the Smart Turn pause trigger:
  /// push the pause audio so the SDK closes the segment (or forces its pause
  /// partial) before COMMIT.
  void snapshotForEot() {
    if (_streaming.isActive && _active && !_finishing) {
      _streaming.onPause();
    }
  }

  /// Hybrid: passive PCM capture for smart-turn / segmentation (no Whisper).
  void startHybridUtteranceCapture({List<double> prefill = const []}) {
    _capturedSpeechMode = false;
    _accumulationBuffer.clear();
    _prefillSampleCount = prefill.length;
    if (prefill.isNotEmpty) {
      _accumulationBuffer.addAll(prefill);
    }
    _cancelWhisperStream();
    _active = true;
    state = true;
    _log.info(
      '[STT] Hybrid utterance capture '
      '(prefill=${prefill.length} samples, no Whisper)',
    );
  }

  /// Passive accumulation for form-fill (Genesis/Encounter): no live Whisper,
  /// so VAD keeps the NPU for onset/end-of-speech detection.
  void startAccumulationPassive() {
    _capturedSpeechMode = false;
    _accumulationBuffer.clear();
    _cancelWhisperStream(); // no stale stream from a previous clip
    _active = true;
    state = true;
    _log.info('[STT] Started passive accumulation (no live Whisper)');
  }

  /// Feed decoded PCM samples (16 kHz, float64) into the accumulation buffer.
  /// These come from the same LC3 decoder pipeline that feeds VAD.
  /// No cap (matches the SDK voice_assistant example): the turn detector ends
  /// the turn, and trimming the front of a long list froze the main thread.
  void addSamples(List<double> samples) {
    if (!_active) {
      return;
    }
    final agentAudioLive =
        ref.read(agentSpeakingProvider) ||
        ref.read(conversationCoordinatorProvider) ==
            ConversationPhase.agentSpeaking ||
        ref.read(ttsAudioServiceProvider);
    if (agentAudioLive) {
      return;
    }
    _accumulationBuffer.addAll(samples);
    _clipSampleCount += samples.length;
    _streaming.onSamples(samples);
  }

  /// End-of-speech detected — transcribe the accumulated audio and send
  /// the result to the agent via [sendChatText].
  ///
  /// Returns the transcribed text, or null if transcription failed/empty.
  ///
  /// When [allowTimeoutRecovery] is true (coordinator timed out while Whisper
  /// was still running), a non-empty transcript is still sent if enough audio
  /// was captured — avoids discarding late STT after the 10 s guard fires.
  /// When [continueListening] is true (pause-resume split), clip A is
  /// transcribed and held — not sent — so the agent does not jump in.
  /// Clip B stays in the same mic buffer. Send the joined text on real EOT.
  ///
  /// [heldOnly]: the reopened clip after a lexical veto heard no speech — send
  /// the held text and drop the clip without a Whisper pass.
  ///
  /// [selfBargeEchoReference]: VAS suspects this barge was Noa's own echo.
  /// The text is dropped (not sent) only when it is Noa's words from this
  /// reference ([SmartTurnLocalEndpointing.transcriptEchoesNoa]).
  Future<String?> finishTranscribeAndSend({
    bool allowTimeoutRecovery = false,
    bool continueListening = false,
    bool heldOnly = false,
    String? selfBargeEchoReference,
  }) async {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return null;
    }
    if (!_active || _finishing) {
      return null;
    }
    if (_capturedSpeechMode) {
      _log.warning(
        '[STT] finishTranscribeAndSend ignored — captured-speech mode',
      );
      return null;
    }

    if (ref.read(conversationCoordinatorProvider.notifier).endedByGoodbye) {
      _log.info('[STT] Dropping turn — conversation ended by goodbye');
      _lastFinishDispatchedText = false;
      cancel();
      return null;
    }

    // Abort only for live agent audio — sticky TTS prep must not block finish.
    final earlyPhase = ref.read(conversationCoordinatorProvider);
    final agentAudioLive =
        ref.read(agentSpeakingProvider) ||
        earlyPhase == ConversationPhase.agentSpeaking ||
        ref.read(ttsAudioServiceProvider);
    final alreadyAwaitingReply =
        earlyPhase == ConversationPhase.awaitingAgent && !continueListening;
    if (agentAudioLive || alreadyAwaitingReply) {
      _log.info(
        '[STT] Abort finish — agent owns turn '
        '(phase=${earlyPhase.name}, agentAudio=$agentAudioLive, '
        'continueListening=$continueListening)',
      );
      if (!continueListening) {
        _active = false;
        state = false;
        _capturedSpeechMode = false;
        _bubble.cancel();
      }
      _accumulationBuffer.clear();
      _prefillSampleCount = 0;
      _cancelWhisperStream();
      return null;
    }

    _finishing = true;
    _lastFinishDispatchedText = false;
    _lastFinishLexicalVeto = false;
    ref.read(voiceTurnLatencyTrackerProvider.notifier).recordSttFinishCalled();
    if (!continueListening) {
      // Stop feeding new frames while finish runs; [_finishing] holds VAS phase.
      _active = false;
      state = false;
    }

    // Hand the clip over rather than copy it; frames arriving meanwhile
    // (clip B) land in the fresh list.
    final captured = _accumulationBuffer;
    _accumulationBuffer = [];
    final prefillCount = _prefillSampleCount;
    _prefillSampleCount = 0;

    final postWakeSamples = (captured.length - prefillCount)
        .clamp(0, captured.length)
        .toInt();
    if (heldOnly && !continueListening) {
      final held = _openTurnHeldText.trim();
      if (held.isNotEmpty) {
        _cancelWhisperStream();
        _finishing = false;
        _openTurnHeldText = '';
        _bubble.finalize(held);
        await ref
            .read(liveKitControllerProvider.notifier)
            .sendChatText(held, isVoice: true);
        _lastFinishDispatchedText = true;
        await _prepareTtsForAgentReply();
        _log.info(
          '[STT] Dispatched held text — reopened clip had no speech '
          '(${captured.length} samples dropped, no Whisper pass)',
        );
        return held;
      }
    }
    if (postWakeSamples < PipelineConfig.minSpeechDurationSamples) {
      _log.info(
        '[STT] Discarding — post-wake speech too short '
        '($postWakeSamples samples < '
        '${PipelineConfig.minSpeechDurationSamples}; '
        'prefill=$prefillCount)',
      );
      _cancelWhisperStream();
      _finishing = false;
      if (continueListening && _active) {
        _ensureWhisperStream();
        return null;
      }
      // Held-clip early commit lands 13–80 ms after clip A is held, so clip B
      // is usually under the 100 ms floor. Clip A is the utterance — send it,
      // or VAS re-fires the commit every frame and nothing reaches the agent.
      final held = _openTurnHeldText.trim();
      if (held.isNotEmpty) {
        _openTurnHeldText = '';
        _bubble.finalize(held);
        await ref
            .read(liveKitControllerProvider.notifier)
            .sendChatText(held, isVoice: true);
        _lastFinishDispatchedText = true;
        await _prepareTtsForAgentReply();
        _log.info('[STT] Dispatched held pause-resume text (clip B too short)');
        return held;
      }
      _bubble.cancel();
      return null;
    }

    // Detach the live Whisper stream before clip B can open a new one.
    final whisperStream = _streaming.take();

    // Conversing publishes the full Whisper clip — no crowd-drop / splice.
    if (captured.length >=
        SpeakerIdConstants.onlineBlendLongUtteranceMinSamples) {
      unawaited(_maybeBlendLongUserUtterance(captured));
    }

    _log.info(
      '[STT] Finishing — ${captured.length} samples '
      '(${(captured.length / 16000).toStringAsFixed(1)}s), '
      'postWake=$postWakeSamples, stream=${whisperStream != null}',
    );

    // Final text: the stream's flush, else one whole-clip pass.
    ref.read(voiceTurnLatencyTrackerProvider.notifier).recordSttInferStart();
    String? text;
    var servedFromStream = false;
    var sttSource = 'fresh';
    if (whisperStream != null) {
      final result = await whisperStream.finish(
        timeout: PipelineConfig.whisperStreamFinishTimeout,
      );
      if (result.failed) {
        _log.warning(
          '[STT] Whisper stream failed at finish (${whisperStream.error}) — '
          'whole-clip pass',
        );
        sttSource = 'fresh-after-stream';
      } else if (result.timedOut && result.text == null) {
        _log.warning(
          '[STT] Whisper stream timed out with no text — whole-clip pass',
        );
        sttSource = 'fresh-after-stream';
      } else {
        text = result.text;
        servedFromStream = true;
        sttSource = result.timedOut ? 'stream-timeout' : 'stream';
        _log.info(
          result.timedOut
              ? '[STT] Whisper stream timed out — using running text'
              : '[STT] Using Whisper stream final text '
                    '(${whisperStream.sentSamples} samples streamed, '
                    'live chunks: partial=${whisperStream.partialChunks} '
                    'committed=${whisperStream.committedChunks} '
                    'other=${whisperStream.otherChunks})',
        );
      }
    }
    if (!servedFromStream) {
      text = await _runInference(captured);
      _log.info('[STT] Ran whole-clip inference');
    }
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .recordSttInferEnd(
          text: text,
          samples: captured.length,
          source: sttSource,
          streamedSamples: servedFromStream ? whisperStream?.sentSamples : null,
        );

    try {
      if (text != null && text.isNotEmpty) {
        if (kDebugMode) {
          _log.info('[STT] Transcribed: "$text"');
        }
        if (_stripWakePhrasePending) {
          _stripWakePhrasePending = false;
          if (_openTurnHeldText.trim().isEmpty) {
            final stripped = SmartTurnLocalEndpointing.stripLeadingWakePhrase(
              text,
            );
            if (stripped != text) {
              _log.info('[STT] Wake phrase stripped → "$stripped"');
              text = stripped;
            }
          }
        }

        // Guard: only send if the conversation session is still active.
        // If the coordinator has already timed out and VAS reset to idle, this
        // result is stale — the user stopped speaking before Whisper finished
        // and the 10 s guard already cleaned up. Sending here would open a new
        // phantom conversing session (ghost loop seen in logs).
        // A LiveKit drop also idles the coordinator; that turn was not timed
        // out, so it goes to sendChatText, which holds it for the rejoin.
        final coordPhase = ref.read(conversationCoordinatorProvider);
        final canRecoverFromTimeout =
            allowTimeoutRecovery &&
            captured.length >= PipelineConfig.minSamplesForInfer;
        final roomComingBack =
            coordPhase == ConversationPhase.idle &&
            ref.read(liveKitControllerProvider.notifier).isRoomComingBack;
        final endedByGoodbye = ref
            .read(conversationCoordinatorProvider.notifier)
            .endedByGoodbye;
        if (shouldDiscardLateText(
          phase: coordPhase,
          endedByGoodbye: endedByGoodbye,
          canRecoverFromTimeout: canRecoverFromTimeout,
          roomComingBack: roomComingBack,
        )) {
          _log.info(
            '[STT] Discarding result — conversation ended before Whisper '
            'finished (goodbye=$endedByGoodbye)',
          );
          _bubble.cancel();
        } else {
          if (coordPhase == ConversationPhase.idle && roomComingBack) {
            _log.info(
              '[STT] Room rejoining — dispatching for resend despite idle '
              'coordinator (${captured.length} samples)',
            );
          } else if (coordPhase == ConversationPhase.idle &&
              canRecoverFromTimeout) {
            _log.info(
              '[STT] Timeout recovery — dispatching despite idle coordinator '
              '(${captured.length} samples)',
            );
          }
          final overlayActive = ref.read(appOverlayManagerProvider);
          if (overlayActive) {
            _log.info(
              '[STT] Discarding result — overlay owns voice (not sending to LiveKit)',
            );
            _bubble.cancel();
          } else {
            // Drop late tails only once live agent audio owns the turn.
            final agentAudioLive =
                ref.read(agentSpeakingProvider) ||
                coordPhase == ConversationPhase.agentSpeaking ||
                ref.read(ttsAudioServiceProvider);
            final agentOwnsTurn =
                agentAudioLive || coordPhase == ConversationPhase.awaitingAgent;
            if (agentOwnsTurn) {
              _log.info(
                '[STT] Discarding result — agent owns turn '
                '(phase=${coordPhase.name}, agentAudio=$agentAudioLive, '
                'continueListening=$continueListening, text="$text")',
              );
              if (!continueListening) {
                _bubble.cancel();
              }
            } else if (continueListening) {
              _openTurnHeldText = PauseResumeTurnSplit.joinHeldUtterance(
                _openTurnHeldText,
                text,
              );
              ref
                  .read(voiceTurnLatencyTrackerProvider.notifier)
                  .recordHeldTextReady();
              // Paint clip-A words into the Listening… bubble so the user
              // sees their first words while they continue speaking clip B.
              _bubble.update(_openTurnHeldText);
              _log.info(
                '[STT] pause-resume hold — interim shown '
                '(held="$_openTurnHeldText")',
              );
            } else {
              final payload = PauseResumeTurnSplit.joinHeldUtterance(
                _openTurnHeldText,
                text,
              );
              if (selfBargeEchoReference != null &&
                  SmartTurnLocalEndpointing.transcriptEchoesNoa(
                    transcript: payload,
                    noaText: selfBargeEchoReference,
                  )) {
                _openTurnHeldText = '';
                _bubble.cancel();
                _log.info(
                  '[STT] Self-barge dropped — "$payload" is Noa\'s own words',
                );
                if (coordPhase == ConversationPhase.userSpeaking ||
                    coordPhase == ConversationPhase.postResponse ||
                    coordPhase == ConversationPhase.awaitingUserSpeech) {
                  ref
                      .read(conversationCoordinatorProvider.notifier)
                      .rearmForNextUtterance();
                }
              } else if (coordPhase != ConversationPhase.idle &&
                  _shouldLexicalVeto(payload)) {
                // "…fly to" / "um": not a finished turn. Hold it; VAS reopens
                // the turn under the lexical floor (AppleSDK eaaa928 B4).
                _lexicalVetoUsed = true;
                _lastFinishLexicalVeto = true;
                _lastFinishVetoKind = SmartTurnLocalEndpointing.commitVetoKind(
                  payload,
                );
                _openTurnHeldText = payload;
                _bubble.update(payload);
                final vetoReason = SmartTurnLocalEndpointing.commitVetoReason(
                  payload,
                  language: ref.read(currentVoiceLanguageProvider).whisperCode,
                );
                _log.info(
                  '[STT] Lexical veto [$vetoReason] — holding "$payload"',
                );
              } else {
                _openTurnHeldText = '';
                // Finalize user bubble before TX so listening/thinking don't overlap.
                _bubble.finalize(payload);
                await ref
                    .read(liveKitControllerProvider.notifier)
                    .sendChatText(payload, isVoice: true);
                _lastFinishDispatchedText = true;
                await _prepareTtsForAgentReply();
              }
            }
          }
        }
      } else {
        _log.info('[STT] No transcription result');
        if (!continueListening) {
          final held = _openTurnHeldText.trim();
          final sessionEnded = shouldDiscardLateText(
            phase: ref.read(conversationCoordinatorProvider),
            endedByGoodbye: ref
                .read(conversationCoordinatorProvider.notifier)
                .endedByGoodbye,
            canRecoverFromTimeout:
                allowTimeoutRecovery &&
                captured.length >= PipelineConfig.minSamplesForInfer,
            roomComingBack: false,
          );
          if (held.isNotEmpty && sessionEnded) {
            // Halo button ended the session while clip A was held: sending it
            // would reopen conversing and answer a turn the user cancelled.
            _openTurnHeldText = '';
            _bubble.cancel();
            _log.info('[STT] Dropping held text — session ended (idle)');
          } else if (held.isNotEmpty) {
            _openTurnHeldText = '';
            // Finalize before TX like every other dispatch path: the bubble
            // must read as the text that was sent, not the last live guess
            // Whisper painted before clip B came back empty.
            _bubble.finalize(held);
            await ref
                .read(liveKitControllerProvider.notifier)
                .sendChatText(held, isVoice: true);
            _lastFinishDispatchedText = true;
            await _prepareTtsForAgentReply();
            _log.info('[STT] Dispatched held pause-resume text (empty clip B)');
          } else {
            _bubble.cancel();
            final phase = ref.read(conversationCoordinatorProvider);
            if (phase == ConversationPhase.userSpeaking ||
                phase == ConversationPhase.postResponse ||
                phase == ConversationPhase.awaitingUserSpeech) {
              ref
                  .read(conversationCoordinatorProvider.notifier)
                  .rearmForNextUtterance();
              _log.info('[STT] Re-armed for next utterance (empty transcript)');
            }
          }
        }
      }
    } finally {
      _finishing = false;
      if (continueListening && _active) {
        _ensureWhisperStream();
      }
    }

    return text;
  }

  /// VAS reopened a vetoed turn: new clip, held text kept and shown, seeded
  /// with what the user said while Whisper decoded.
  void resumeAfterLexicalVeto(List<double> prefill) {
    startAccumulationWithPrefill(prefill, clearHeldText: false);
    final held = _openTurnHeldText.trim();
    if (held.isNotEmpty) {
      _bubble.update(held);
    }
  }

  /// Send held text when a vetoed turn cannot be reopened (agent owns it).
  Future<void> dispatchHeldText() async {
    final held = _openTurnHeldText.trim();
    if (held.isEmpty) {
      return;
    }
    _openTurnHeldText = '';
    _bubble.finalize(held);
    await ref
        .read(liveKitControllerProvider.notifier)
        .sendChatText(held, isVoice: true);
    _lastFinishDispatchedText = true;
    await _prepareTtsForAgentReply();
    _log.info('[STT] Dispatched held text (vetoed turn could not reopen)');
  }

  /// The policy heard a confident voiced frame: the clip position the live
  /// text must reach before the pre-commit check may judge it.
  void markSpeechEnd() {
    _speechEndSamples = _clipSampleCount;
  }

  /// Pre-commit lexical check: the hold reason when the live Whisper
  /// text — already covering the pause — cannot be a finished turn, else
  /// `null`. Full on-device stream only; uses up the turn's one veto, so the
  /// post-commit check does not hold the same turn again.
  String? preCommitLexicalHoldReason() {
    if (!PipelineConfig.smartTurnLexicalHoldEnabled ||
        _boundMode != VoiceSessionMode.fullOnDevice ||
        _lexicalVetoUsed ||
        !_active ||
        _finishing ||
        _capturedSpeechMode) {
      return null;
    }
    final live = _streaming.coveringText(
      speechEndSamples: _speechEndSamples,
      tailSamples: PipelineConfig.smartTurnLexicalCoverageTailMs * 16,
    );
    if (live == null) {
      return null;
    }
    final text = PauseResumeTurnSplit.joinHeldUtterance(
      _openTurnHeldText,
      live,
    );
    final reason = SmartTurnLocalEndpointing.commitVetoReason(
      text,
      language: ref.read(currentVoiceLanguageProvider).whisperCode,
    );
    if (reason == null) {
      return null;
    }
    _lexicalVetoUsed = true;
    _log.info(
      kDebugMode
          ? '[STT] Lexical hold before commit [$reason]: "$text"'
          : '[STT] Lexical hold before commit [$reason]',
    );
    return reason;
  }

  /// Mid-sentence end or wake phrase only — see
  /// [SmartTurnLocalEndpointing.shouldVetoCommit].
  bool _shouldLexicalVeto(String payload) {
    return SmartTurnLocalEndpointing.shouldVetoCommit(
      enabled:
          PipelineConfig.smartTurnLexicalHoldEnabled &&
          _boundMode == VoiceSessionMode.fullOnDevice,
      transcript: payload,
      vetoCount: _lexicalVetoUsed ? 1 : 0,
      language: ref.read(currentVoiceLanguageProvider).whisperCode,
    );
  }

  /// After voice STT: get the voice and speaker ready for the agent turn.
  Future<void> _prepareTtsForAgentReply() async {
    ref.read(ttsAudioServiceProvider.notifier).prepareForAgentResponse();
  }

  /// Finish accumulation and transcribe for a UI form field.
  ///
  /// Unlike [finishTranscribeAndSend], this does NOT call [sendChatText].
  /// Instead it completes [completer] with the raw transcribed text (or null
  /// on failure / empty result). Used by Genesis / Encounter overlays so the
  /// widget can submit the text through its own path (e.g. selectMove).
  Future<void> transcribeForForm(Completer<String?> completer) async {
    if (!_active) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return;
    }
    _active = false;
    state = false;

    final captured = _accumulationBuffer;
    _accumulationBuffer = [];

    _cancelWhisperStream();

    _log.info(
      '[STT] Form finish — ${captured.length} samples '
      '(${(captured.length / 16000).toStringAsFixed(1)}s)',
    );

    try {
      final text = await _runInference(captured);
      final result = (text != null && text.isNotEmpty) ? text : null;
      _log.info(
        kDebugMode
            ? '[STT] Form transcription: "${result ?? '(empty)'}"'
            : '[STT] Form transcription: ${result == null ? 'empty' : '${result.length} chars'}',
      );
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    } catch (e) {
      _log.warning('[STT] Form transcription error: $e');
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
  }

  /// Ambient capturing STT: batches PCM until trailing silence, then transcribes
  /// once (no periodic speculative Whisper ticks on NPU, no chat UI).
  void startCapturedSpeechAccumulation({List<double> prefill = const []}) {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    if (_capturedSpeechMode && _active) {
      return;
    }
    _capturedSpeechMode = true;
    _accumulationBuffer.clear();
    _prefillSampleCount = prefill.length;
    if (prefill.isNotEmpty) {
      _accumulationBuffer.addAll(prefill);
    }
    _cancelWhisperStream();
    _active = true;
    state = true;
    unawaited(
      ref.read(modelRegistryProvider.notifier).ensureWhisperReadyForInference(),
    );
    // One Whisper stream per clip paints the live transcript bubble and
    // supplies the final text; a refused stream transcribes once in
    // finishCapturedSpeech().
    const streaming = PipelineConfig.whisperStreamingEnabled;
    if (streaming) {
      final liveId = 'capture-${++_capturedLiveOrdinal}';
      _capturedLiveId = liveId;
      _streaming.start(
        seed: _accumulationBuffer,
        onText: (text) {
          if (text.isNotEmpty) {
            _bubble.updateCapture(liveId, text);
          }
        },
        onUnavailable: _onWhisperStreamUnavailable,
        textWhileCurrentOnly: false,
      );
    }
    if (kDebugMode) {
      _log.info(
        '[STT] Captured-speech accumulation '
        '(prefill=${prefill.length} samples, '
        '${streaming ? 'live stream' : 'batch-on-finish'})',
      );
    }
  }

  /// Finish ambient capturing STT without sending `lk.chat`. [liveId] names
  /// the live transcript row the publisher replaces (null when not streamed).
  Future<({List<double> pcm, String? text, String? liveId})?>
  finishCapturedSpeech() async {
    if (!_capturedSpeechMode || !_active || _finishing) {
      return null;
    }
    _finishing = true;
    _capturedSpeechMode = false;
    _active = false;
    state = false;

    final captured = _accumulationBuffer;
    _accumulationBuffer = [];

    final liveId = _capturedLiveId;
    _capturedLiveId = null;
    final whisperStream = _streaming.take();

    try {
      if (whisperStream != null) {
        final result = await whisperStream.finish(
          timeout: PipelineConfig.whisperStreamFinishTimeout,
        );
        if (!result.failed) {
          if (kDebugMode) {
            _log.info(
              '[STT] [Capturing] Whisper stream final '
              '(${whisperStream.sentSamples} samples'
              '${result.timedOut ? ', timed out' : ''}): '
              '"${result.text ?? '(empty)'}"',
            );
          }
          return (pcm: captured, text: result.text, liveId: liveId);
        }
        _log.warning(
          '[STT] [Capturing] Whisper stream failed at finish '
          '(${whisperStream.error}) — whole-clip pass',
        );
      }

      final text = await _runInference(captured);
      final result = (text != null && text.isNotEmpty) ? text : null;
      if (kDebugMode) {
        _log.info(
          '[STT] Captured-speech finish ${captured.length} samples '
          '"${result ?? '(empty)'}"',
        );
      }
      return (pcm: captured, text: result, liveId: liveId);
    } catch (e, st) {
      _log.warning('[STT] Captured-speech finish error: $e', e, st);
      return (pcm: captured, text: null, liveId: liveId);
    } finally {
      _finishing = false;
    }
  }

  /// Whisper a PCM slice (capturing speaker-split). Never [sendChatText].
  Future<String?> transcribePcm(List<double> audio) => _runInference(audio);

  /// Cancel accumulation without transcribing (e.g. user cancelled).
  void cancel() {
    _active = false;
    state = false;
    _capturedSpeechMode = false;
    _accumulationBuffer.clear();
    _openTurnHeldText = '';
    _liveStreamText = '';
    _lexicalVetoUsed = false;
    _cancelWhisperStream();
    _bubble.cancel();
    _log.info('[STT] Accumulation cancelled');
  }

  // ──────────────────────────────────────────────────────────────
  // Streaming Whisper
  // ──────────────────────────────────────────────────────────────

  bool get _whisperStreamingEligible => WhisperStreamSession.shouldStream(
    enabled: PipelineConfig.whisperStreamingEnabled,
    mode: _boundMode,
  );

  /// Streaming Whisper for the open clip. The stream opens once Whisper is
  /// loaded; audio captured before that (prefill included) is queued, not
  /// lost. Not eligible (streaming off) → whole-clip pass at finish.
  void _ensureWhisperStream() {
    if (!_active || _capturedSpeechMode || _streaming.isActive) {
      return;
    }
    final tracker = ref.read(voiceTurnLatencyTrackerProvider.notifier);
    if (!_whisperStreamingEligible) {
      tracker.recordSttPath('whole-clip');
      return;
    }
    tracker.recordSttPath('stream');
    final openedAt = DateTime.now();
    var liveUpdates = 0;
    var painted = 0;
    _streaming.start(
      seed: _accumulationBuffer,
      onText: (text) {
        if (text.isEmpty) {
          return;
        }
        _liveStreamText = text;
        final result = _bubble.update(text);
        liveUpdates++;
        if (result == 'painted') {
          painted++;
        }
        // First update, then every 5th: enough to see the bubble keep growing.
        if (liveUpdates == 1 || liveUpdates % 5 == 0) {
          _log.info(
            '[STT] Whisper stream live text #$liveUpdates '
            '+${DateTime.now().difference(openedAt).inMilliseconds} ms '
            'bubble=$result (painted $painted/$liveUpdates): "$text"',
          );
        }
      },
      onUnavailable: _onWhisperStreamUnavailable,
    );
  }

  /// The SDK refused or broke the stream (iOS bundle with no `vad/` add-on,
  /// Android VAD model not loaded): the capture buffer still holds the whole
  /// clip, so finish runs one whole-clip pass.
  void _onWhisperStreamUnavailable(String reason) {
    _cancelWhisperStream();
    _log.warning(
      '[STT] ${_capturedSpeechMode ? '[Capturing] ' : ''}'
      'Whisper stream unavailable ($reason) — whole-clip pass on finish',
    );
    if (!_capturedSpeechMode && _active && !_finishing) {
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordSttPath('whole-clip');
    }
  }

  /// Abandon the live stream. A capture clip's live row goes with it.
  void _cancelWhisperStream() {
    _streaming.cancel();
    _bubble.endCapture(_capturedLiveId);
    _capturedLiveId = null;
  }

  // ──────────────────────────────────────────────────────────────
  // STT inference
  // ──────────────────────────────────────────────────────────────

  /// Run Whisper on [audio]. Encoder must already be loaded for this utterance.
  Future<String?> _runInference(List<double> audio) async {
    if (audio.isEmpty) {
      return null;
    }

    final registry = ref.read(modelRegistryProvider.notifier);
    final ready = await registry.ensureWhisperReadyForInference();
    if (!ready) {
      _log.warning(
        '[STT] Whisper not ready (model or encoder) — skipping inference',
      );
      return null;
    }

    try {
      // Cap hung native infer so Listening… cannot stick forever.
      return await _inferWhisperOnce(audio)
          .timeout(PipelineConfig.whisperInferTimeout);
    } on TimeoutException {
      _log.warning(
        '[STT] Whisper inference timed out after '
        '${PipelineConfig.whisperInferTimeout.inSeconds}s '
        '(samples=${audio.length}) — dropping clip',
      );
      return null;
    } catch (e) {
      _log.warning('[STT] Inference error: $e');
      registry.markInferenceFailure(ModelId.whisper, e);
      return null;
    }
  }

  Future<String?> _inferWhisperOnce(List<double> audio) async {
    final whisperLanguage = ref.read(currentVoiceLanguageProvider).whisperCode;
    final result = await QlipSdk.infer(
      modelName: _whisperModel,
      inputJson: <String, dynamic>{
        'audio': qlipInferAudioInput(audio),
        'language': whisperLanguage,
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
    return AssistantNameFix.apply(text.trim());
  }

  Future<void> _maybeBlendLongUserUtterance(List<double> pcm) async {
    if (pcm.length < SpeakerIdConstants.onlineBlendLongUtteranceMinSamples) {
      return;
    }
    final speaker = ref.read(speakerIdNotifierProvider.notifier);
    if (!speaker.isEnrolled || !speaker.modelReady) {
      return;
    }
    final window = SpeakerIdService.loudestWindow(pcm);
    if (window == null) {
      return;
    }
    try {
      final (ok, score) = await speaker.verify(
        window,
        threshold: SpeakerIdConstants.onlineBlendMinScore,
      );
      if (!ok) {
        return;
      }
      await speaker.maybeBlendHighConfidenceSample(
        pcm,
        score: score,
        glasslessPhone: ref.read(glasslessModeNotifierProvider),
        longUtterance: true,
      );
    } catch (e, st) {
      _log.fine('[STT] long-utterance blend skipped: $e', e, st);
    }
  }
}
