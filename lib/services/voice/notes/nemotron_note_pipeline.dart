import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/speaker_segmentation_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/ios_apple_assets.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/voice_language_provider.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_segmentation/models/labeled_speaker_turn.dart';
import 'package:noa/features/speaker_segmentation/services/session_other_voices.dart';
import 'package:noa/services/voice/user_captured_speech_payload.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('NemotronNotePipeline');

/// The user's voiceprint, the session's match threshold and the Whisper
/// language — what every Nemotron note run needs.
typedef NoteIdentity = ({List<double> user, double threshold, String language});

/// One speaker's text from a Nemotron pass, in the app's turn shape.
class MultiSpeakerCaptureLine {
  const MultiSpeakerCaptureLine({
    required this.turn,
    required this.text,
    this.sessionSpeaker,
  });

  /// [LabeledSpeakerTurn.interval] is the turn's own time span in the clip.
  final LabeledSpeakerTurn turn;
  final String text;

  /// Session-stable `spk_N` for another person; null for the user or a
  /// voice too short to remember.
  final String? sessionSpeaker;
}

/// Who the unnamed voices of one run turned out to be (app-side naming).
@immutable
class ClipVoiceNames {
  const ClipVoiceNames({this.named = const {}, this.asUser = const {}});

  /// `SPEAKER_NN` → session `spk_N`.
  final Map<String, String> named;

  /// `SPEAKER_NN` labels whose voice is the user's (SDK left them unnamed,
  /// e.g. under its `min_identity_speech`).
  final Set<String> asUser;
}

/// iOS + Android: the parts of TheStage `nemotron-multispeaker` every memory-note
/// run shares — model readiness (the session load keeps Nemotron resident,
/// like TTS), the user's identity, the session's other voices, and the
/// pipeline wiring.
///
/// The pipeline owns no engines: it drives the already-started
/// `nemotron_diarization`, `speaker_id` and `whisper` models, plus its own
/// Silero instance ([notesVadModelName]). The VAS `silero_vad` instance is
/// never handed to it — that one is stateful and runs the live listening
/// loop at the same time.
///
/// Used by [NemotronNoteClip] (offline, one finished clip) and
/// [NemotronNoteLive] (one stream per note).
class NemotronNotePipeline {
  NemotronNotePipeline(this._ref, {required String Function() nextOtherId})
    : _nextOtherId = nextOtherId;

  final Ref _ref;
  final String Function() _nextOtherId;
  final SessionOtherVoices _otherVoices = SessionOtherVoices();

  static const String pipelineModelName = 'nemotron_multispeaker_capture';

  /// Shortest clean speech a short reply may use to match the user.
  static const double shortUserMinSpeechSec = 0.2;

  /// Extra cosine a short reply needs over the normal user threshold.
  static const double shortUserMargin = 0.10;

  /// The pipeline's own Silero slot (live commits need a VAD component).
  static const String notesVadModelName = 'silero_vad_notes';

  /// [EnrolledSpeaker.id] for the enrolled user; comes back as identity.
  static const String userIdentity = 'user';

  /// A new voice at least this close to a saved voice (or to another new
  /// voice in the same run) is that person. Catches voices the SDK leaves
  /// unnamed because they spoke under its 2 s `min_identity_speech`.
  static const double sameVoiceThreshold = 0.35;

  bool _started = false;

  /// [ModelRegistry.startGeneration] of the wired models when wired.
  List<int> _wiredGenerations = const [];

  /// A live note stream is open (or finishing) on the pipeline.
  bool _liveStreamOpen = false;
  Future<bool>? _startFuture;

  /// New LiveKit session: forget the other people heard so far.
  void resetVoices() {
    _otherVoices.reset();
  }

  /// Null when Nemotron and speaker-id are ready; else the reason. Never
  /// starts a load: the session load owns Nemotron (resident in the
  /// background after TTS, see [VasModelLoadSequence]), and a second
  /// native start beside it froze Dart long enough to drop LiveKit. A note
  /// that finds it missing captures clips instead.
  String? componentsNotReady() {
    final registry = _ref.read(modelRegistryProvider);
    final nemotronReady =
        registry[ModelId.nemotronDiarization]?.isReady ?? false;
    final sidReady = registry[ModelId.speakerId]?.isReady ?? false;
    if (nemotronReady && sidReady) {
      return null;
    }
    return 'components not ready (nemotron=$nemotronReady sid=$sidReady)';
  }

  bool get isSpeakerIdReady =>
      _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;

  /// The session load's Nemotron start is in flight — a note opening now
  /// waits for it instead of falling back to clips. Includes the queued
  /// phase (waiting for TTS), when the registry row is not loading yet:
  /// a note tapped right after connect used to go to clips for its whole
  /// length.
  bool get isNemotronLoadInFlight =>
      (_ref
              .read(modelRegistryProvider)[ModelId.nemotronDiarization]
              ?.isLoading ??
          false) ||
      VasModelLoadSequence.isResidentBackgroundStartPending(
        ModelId.nemotronDiarization,
      );

  /// Longest a live note waits for an in-flight Nemotron load.
  static const Duration _nemotronLoadWait = Duration(seconds: 60);

  /// Returns once no Nemotron load is in flight (ready, failed, or the
  /// wait cap passed). Callers re-check readiness afterwards.
  Future<void> waitForNemotronLoad() async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < _nemotronLoadWait) {
      if (!isNemotronLoadInFlight) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  DateTime? _lastLoadRetryAt;
  int _loadRetries = 0;

  /// Gap between two background retries of a failed Nemotron load.
  static const Duration _loadRetryCooldown = Duration(minutes: 2);

  /// Retries per app run — a model that keeps failing stops being retried
  /// (the Settings row still offers Retry).
  static const int _maxLoadRetries = 3;

  /// Nemotron is in Error (its session / connect start failed): retry the
  /// load in the background. Called when a note ends, so the compile never
  /// runs under a note; the next note splits speakers again. No-op unless
  /// Error, and rate-limited so a model that cannot load is not hammered.
  void retryLoadIfFailed() {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    final status = _ref.read(
      modelRegistryProvider,
    )[ModelId.nemotronDiarization];
    if (status == null || !status.hasError || isNemotronLoadInFlight) {
      return;
    }
    final now = DateTime.now();
    final last = _lastLoadRetryAt;
    if (_loadRetries >= _maxLoadRetries ||
        (last != null && now.difference(last) < _loadRetryCooldown)) {
      return;
    }
    _lastLoadRetryAt = now;
    _loadRetries++;
    _log.info(
      '[MULTISPK] Nemotron in Error — background load retry '
      '$_loadRetries/$_maxLoadRetries',
    );
    unawaited(
      VasModelLoadSequence.retryNotesModelInBackground(
        registry: _ref.read(modelRegistryProvider.notifier),
        logTag: 'NOTES',
      ),
    );
  }

  /// Null without an enrolled voiceprint.
  NoteIdentity? noteIdentity() {
    final enrolled = _ref
        .read(speakerIdNotifierProvider.notifier)
        .service
        .enrolledEmbedding;
    if (enrolled == null || enrolled.isEmpty) {
      return null;
    }
    final glasslessPhone =
        _ref.read(glasslessModeNotifierProvider) &&
        _ref.read(liveKitControllerProvider).device == null;
    return (
      user: enrolled,
      threshold: SpeakerSegmentationConstants.userMatchThresholdForSession(
        glasslessPhone: glasslessPhone,
      ),
      language: _ref.read(currentVoiceLanguageProvider).whisperCode,
    );
  }

  /// The user plus every other voice remembered this session.
  List<EnrolledSpeaker> knownVoices(NoteIdentity identity) => [
    EnrolledSpeaker.single(id: userIdentity, vector: identity.user),
    ..._otherVoices.voices,
  ];

  // The SDK example's streaming values, passed explicitly so a change of
  // the SDK defaults cannot move the note behaviour under us.
  static const double _commitPauseSec = 0.8;
  static const double _speakerMemorySec = 600;
  static const double _vadThreshold = 0.5;
  static const double _rejoinThreshold = 0.45;
  static const double _minIdentitySpeechSec = 2.0;

  NemotronMultiSpeakerSettings settingsFor(
    NoteIdentity identity, {
    required List<EnrolledSpeaker> known,
    required bool transcribe,
  }) {
    return NemotronMultiSpeakerSettings(
      enrolled: known,
      identityThreshold: identity.threshold,
      minIdentitySpeech: _minIdentitySpeechSec,
      language: identity.language,
      transcribe: transcribe,
      commitPause: _commitPauseSec,
      vadThreshold: _vadThreshold,
      speakerMemorySeconds: _speakerMemorySec,
      rejoinThreshold: _rejoinThreshold,
    );
  }

  /// Names each voice the SDK left unnamed, from the embedding it returned:
  /// close to the user → the user; close to a saved voice (or another new
  /// voice in this run) → that `spk_N`; else a new `spk_N`, remembered for
  /// later runs. Labels in [skip] are already named (a live stream re-sends
  /// its voices with every utterance).
  ClipVoiceNames nameVoices(
    List<SpeakerVoice> voices, {
    required List<double> userVector,
    required double userThreshold,
    Set<String> skip = const {},
  }) {
    final named = <String, String>{};
    final asUser = <String>{};
    // The SDK already matched the enrolled user to one label: every other
    // label in this list is someone Nemotron separated from that voice, so
    // the cosine guard below must not name a second label the user (a
    // played video scored 0.46 against the voiceprint and took the label).
    final sdkNamedUser = voices.any((v) => v.identity == userIdentity);
    for (final voice in voices) {
      if (skip.contains(voice.speaker)) {
        continue;
      }
      final identity = voice.identity;
      if (identity == userIdentity) {
        continue;
      }
      if (identity != null) {
        _otherVoices.touch(identity);
        continue;
      }
      final vector = SessionOtherVoices.unitNormalize(voice.embedding);
      // Short reply ("Yeah.", "Okay."): too little speech to remember a new
      // voice, but enough to recognise the enrolled user under a stricter
      // score. Only when the SDK matched the user nowhere in this run.
      if (vector != null &&
          !sdkNamedUser &&
          voice.embeddingSeconds >= shortUserMinSpeechSec &&
          voice.embeddingSeconds < SessionOtherVoices.minSpeechSec) {
        final shortScore = SessionOtherVoices.cosine(vector, userVector);
        if (shortScore >= userThreshold + shortUserMargin) {
          asUser.add(voice.speaker);
          _log.info(
            '[MULTISPK] ${voice.speaker} is the user — short reply '
            '(${voice.embeddingSeconds.toStringAsFixed(1)}s, '
            '${shortScore.toStringAsFixed(2)})',
          );
          continue;
        }
      }
      if (vector == null ||
          voice.embeddingSeconds < SessionOtherVoices.minSpeechSec) {
        _log.info(
          '[MULTISPK] ${voice.speaker} unnamed — '
          '${voice.embeddingSeconds.toStringAsFixed(1)}s clean speech',
        );
        continue;
      }
      // Pipeline missed the user (e.g. short or other mic): never store them
      // as a stranger, or the user's later speech would come back as spk_N.
      final userScore = SessionOtherVoices.cosine(vector, userVector);
      if (userScore >= userThreshold && !sdkNamedUser) {
        asUser.add(voice.speaker);
        _log.info(
          '[MULTISPK] ${voice.speaker} is the user '
          '(${userScore.toStringAsFixed(2)})',
        );
        continue;
      }
      if (userScore >= userThreshold) {
        _log.info(
          '[MULTISPK] ${voice.speaker} near the user '
          '(${userScore.toStringAsFixed(2)}) but the SDK matched the user '
          'elsewhere — named as another voice',
        );
      }
      final match = _otherVoices.bestMatch(vector);
      if (match != null && match.score >= sameVoiceThreshold) {
        named[voice.speaker] = match.id;
        _otherVoices.touch(match.id);
        _log.info(
          '[MULTISPK] ${voice.speaker} = ${match.id} '
          '(${match.score.toStringAsFixed(2)}, '
          'user=${userScore.toStringAsFixed(2)})',
        );
        continue;
      }
      final id = _nextOtherId();
      if (!_otherVoices.add(id, vector)) {
        continue;
      }
      named[voice.speaker] = id;
      _log.info(
        '[MULTISPK] new voice $id from ${voice.speaker} '
        '(${voice.embeddingSeconds.toStringAsFixed(1)}s, '
        'best=${match?.score.toStringAsFixed(2) ?? '-'}, '
        'user=${userScore.toStringAsFixed(2)})',
      );
    }
    return ClipVoiceNames(named: named, asUser: asUser);
  }

  /// Wire speaker for a turn: `user`, the session `spk_N`, or null.
  static String? wireSpeakerOf(SpeakerTurn turn, ClipVoiceNames names) {
    if (turn.identity == userIdentity || names.asUser.contains(turn.speaker)) {
      return UserCapturedSpeechPayload.speakerUser;
    }
    return turn.identity ?? names.named[turn.speaker];
  }

  /// Generations of the models the pipeline drives.
  List<int> _componentGenerations() {
    final registry = _ref.read(modelRegistryProvider.notifier);
    return [
      registry.startGeneration(ModelId.nemotronDiarization),
      registry.startGeneration(ModelId.speakerId),
      registry.startGeneration(ModelId.whisper),
    ];
  }

  /// Wires the pipeline (and its Silero slot) once; false on failure.
  /// Rewires when one of its models was restarted since (e.g. Whisper after
  /// an Unknown-model restore) — the old wiring points at the stopped slot.
  /// Never while a live stream runs on it; [streamOpening] is the live note
  /// itself, before its native stream exists.
  Future<bool> ensureStarted({bool streamOpening = false}) async {
    if (_started &&
        (!_liveStreamOpen || streamOpening) &&
        !listEquals(_wiredGenerations, _componentGenerations())) {
      _log.info(
        '[MULTISPK] a component restarted '
        '($_wiredGenerations → ${_componentGenerations()}) — rewiring',
      );
      await release(reason: 'component_restarted', force: true);
    }
    if (_started) {
      return true;
    }
    return _startFuture ??= _start().whenComplete(() {
      _startFuture = null;
    });
  }

  Future<bool> _start() async {
    final watch = Stopwatch()..start();
    try {
      await _startNotesVad();
      await QlipSdk.startNemotronMultiSpeaker(
        modelName: pipelineModelName,
        diarizationModel: ModelConstants.nemotronDiarizationModelName,
        embeddingModel: ModelConstants.speakerIdModelName,
        vadModel: notesVadModelName,
        asrModel: ModelConstants.whisperModelName,
      );
      _started = true;
      _wiredGenerations = _componentGenerations();
      _log.info(
        '[MULTISPK] pipeline started in ${watch.elapsedMilliseconds} ms '
        '(nemotron+speaker_id+$notesVadModelName+whisper)',
      );
      return true;
    } catch (e) {
      _log.warning('[MULTISPK] pipeline start failed: $e');
      await _stopNotesVad();
      return false;
    }
  }

  /// A second Silero slot from the same engines as the VAS one.
  Future<void> _startNotesVad() async {
    final vad = modelConfigs[ModelId.vad]!;
    await QlipSdk.startModel(
      modelType: vad.modelType,
      modelName: notesVadModelName,
      enginesPath: vad.enginesPath,
      revision: vad.revision ?? 'main',
      device: vad.device ?? 'cpu',
      config: Platform.isIOS
          ? IosAppleAssets.withLocation(
              vad.config,
              modelType: vad.modelType,
              revision: vad.revision ?? 'main',
            )
          : vad.config,
    );
  }

  Future<void> _stopNotesVad() async {
    try {
      await QlipSdk.stopModel(modelName: notesVadModelName);
    } catch (e) {
      _log.fine('[MULTISPK] notes VAD stop failed: $e');
    }
  }

  /// Set by [NemotronNoteLive] while its stream is open or finishing.
  set liveStreamOpen(bool open) => _liveStreamOpen = open;

  /// Stops the pipeline wiring and its Silero slot (not the shared models).
  /// Skipped while a live stream still runs on it, unless [force] (callers
  /// that cancel the stream first).
  Future<void> release({required String reason, bool force = false}) async {
    final pending = _startFuture;
    if (pending != null) {
      await pending;
    }
    if (!_started) {
      return;
    }
    if (_liveStreamOpen && !force) {
      _log.info('[MULTISPK] release ($reason) skipped — live stream open');
      return;
    }
    _started = false;
    _log.info('[MULTISPK] release ($reason)');
    try {
      await QlipSdk.stopModel(modelName: pipelineModelName);
    } catch (e) {
      _log.fine('[MULTISPK] stop failed: $e');
    }
    await _stopNotesVad();
  }
}
