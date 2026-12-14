import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'speaker_enrollment_validator.g.dart';

final _log = Logger('SpeakerEnrollmentValidator');

/// Validation failure reason for enrollment UI messaging.
enum SpeakerEnrollmentValidationFailure {
  tooQuiet,
  noSpeech,
  phraseMismatch,
  embedFailed,
}

/// Outcome of an enrollment validation attempt.
class SpeakerEnrollmentResult {
  const SpeakerEnrollmentResult({
    required this.ok,
    this.failure,
    this.transcript,
    this.weakestTakeIndex,
  });

  final bool ok;
  final SpeakerEnrollmentValidationFailure? failure;

  /// What Whisper heard — surfaced in UI so mismatch failures are diagnosable.
  final String? transcript;

  /// Take index (into the submitted takes list) least like the mean embedding.
  /// UI drops this take after a failed save, then asks for a replacement.
  final int? weakestTakeIndex;
}

/// Validates enrollment audio: RMS → VAD → Whisper STT → embed.
@Riverpod(keepAlive: true)
SpeakerEnrollmentValidator speakerEnrollmentValidator(Ref ref) {
  return SpeakerEnrollmentValidator(ref);
}

class SpeakerEnrollmentValidator {
  SpeakerEnrollmentValidator(this._ref);

  final Ref _ref;

  static const _vadChunkSamples = 512;

  /// Warm only models enrollment needs (not VLM / TTS / WW).
  ///
  /// Connect gate used to wait on the full voice+vision pipeline — that
  /// blocked enroll UI behind VLM compile (heat + long stalls).
  Future<bool> ensureEnrollmentModelsReady() async {
    final registry = _ref.read(modelRegistryProvider.notifier);
    final hybrid =
        _ref.read(voiceSessionModeProvider) == VoiceSessionMode.hybridListening;
    final needed = <ModelId>[
      ModelId.vad,
      ModelId.speakerId,
      if (!hybrid) ModelId.whisper,
    ];
    for (final id in needed) {
      final ready = _ref.read(modelRegistryProvider)[id]?.isReady ?? false;
      if (ready) {
        continue;
      }
      _log.info('[Enroll] Warming $id for enrollment');
      try {
        await registry.ensureReady(id);
      } catch (e) {
        _log.warning('[Enroll] ensureReady($id) failed: $e');
      }
    }
    if (!hybrid) {
      try {
        await registry.ensureWhisperReadyForInference();
      } catch (e) {
        _log.warning('[Enroll] Whisper inference warm failed: $e');
      }
    }
    final vadOk =
        _ref.read(modelRegistryProvider)[ModelId.vad]?.isReady ?? false;
    final sidOk =
        _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;
    final whisperOk =
        hybrid ||
        (_ref.read(modelRegistryProvider)[ModelId.whisper]?.isReady ?? false);
    final ok = vadOk && sidOk && whisperOk;
    _log.info(
      '[Enroll] Enrollment models ready=$ok '
      '(vad=$vadOk sid=$sidOk whisper=$whisperOk hybrid=$hybrid)',
    );
    return ok;
  }

  /// Quick gate for one enrollment take (RMS + VAD only).
  ///
  /// RMS uses the loudest 2 s when the clip is long enough (same window as
  /// embed) so trailing hush after the phrase does not fail a good shout.
  Future<SpeakerEnrollmentResult> validateTakeQuality(
    List<double> samples,
  ) async {
    final fullRms = SpeakerIdService.computeRms(samples);
    final qualityRms = SpeakerIdService.takeQualityRms(samples);
    if (qualityRms < SpeakerIdConstants.minRms) {
      _log.info(
        '[Enroll] Rejected take — Too quiet '
        'loudestRms=${qualityRms.toStringAsFixed(4)} '
        'fullRms=${fullRms.toStringAsFixed(4)} '
        'samples=${samples.length}',
      );
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.tooQuiet,
      );
    }
    final registry = _ref.read(modelRegistryProvider.notifier);
    if (!(_ref.read(modelRegistryProvider)[ModelId.vad]?.isReady ?? false)) {
      await registry.ensureReady(ModelId.vad);
    }
    final speechFrames = await _countVadSpeechFrames(samples);
    if (speechFrames < SpeakerIdConstants.minVadSpeechFrames) {
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.noSpeech,
      );
    }
    return const SpeakerEnrollmentResult(ok: true);
  }

  /// On-device Whisper check for one take against [expectedPhrase].
  ///
  /// Hybrid listening skips STT (same as multi-take save). Call after
  /// [validateTakeQuality] so quiet/no-speech fails fast.
  Future<SpeakerEnrollmentResult> validateTakePhrase({
    required List<double> samples,
    required String expectedPhrase,
  }) async {
    final hybrid =
        _ref.read(voiceSessionModeProvider) == VoiceSessionMode.hybridListening;
    if (hybrid) {
      return const SpeakerEnrollmentResult(ok: true);
    }
    if (!(_ref.read(modelRegistryProvider)[ModelId.whisper]?.isReady ??
        false)) {
      final registry = _ref.read(modelRegistryProvider.notifier);
      await registry.ensureReady(ModelId.whisper);
    }
    await _ref
        .read(modelRegistryProvider.notifier)
        .ensureWhisperReadyForInference();
    final transcript = await _transcribe(samples);
    if (transcript == null || transcript.isEmpty) {
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.noSpeech,
      );
    }
    if (!_phraseMatches(transcript, expectedPhrase)) {
      _log.info(
        '[Enroll] Take phrase mismatch — STT "$transcript" vs "$expectedPhrase"',
      );
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.phraseMismatch,
        transcript: transcript,
      );
    }
    _log.info(
      kDebugMode
          ? '[Enroll] Take phrase OK — STT "$transcript"'
          : '[Enroll] Take phrase OK',
    );
    return SpeakerEnrollmentResult(ok: true, transcript: transcript);
  }

  /// Multi-take enrollment: loudest 2 s embed per take → average + quality gates.
  ///
  /// When [phraseAlreadyValidated] is true (each take checked on accept), skip
  /// the save-time Whisper gate so drop-weakest cannot re-index-mismatch phrases.
  Future<SpeakerEnrollmentResult> validateMultiTakeAndEnroll({
    required List<List<double>> takes,
    required String expectedPhrase,
    required SpeakerIdService speakerService,
    required bool glasslessPhone,
    bool phraseAlreadyValidated = false,
  }) async {
    if (takes.length < SpeakerIdConstants.enrollmentTakeCountMin) {
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.noSpeech,
      );
    }
    final clipped = takes.length > SpeakerIdConstants.enrollmentTakeCountMax
        ? takes.sublist(0, SpeakerIdConstants.enrollmentTakeCountMax)
        : takes;

    final hybrid =
        _ref.read(voiceSessionModeProvider) == VoiceSessionMode.hybridListening;
    String? transcript;

    _log.info(
      '[Enroll] Multi-take save takes=${clipped.length} '
      'phraseAlreadyValidated=$phraseAlreadyValidated',
    );

    if (!hybrid && !phraseAlreadyValidated) {
      if (!(_ref.read(modelRegistryProvider)[ModelId.whisper]?.isReady ??
          false)) {
        final registry = _ref.read(modelRegistryProvider.notifier);
        await registry.ensureReady(ModelId.whisper);
      }
      await _ref
          .read(modelRegistryProvider.notifier)
          .ensureWhisperReadyForInference();
      transcript = await _transcribe(clipped.first);
      if (transcript == null || transcript.isEmpty) {
        return const SpeakerEnrollmentResult(
          ok: false,
          failure: SpeakerEnrollmentValidationFailure.noSpeech,
        );
      }
      if (!_phraseMatches(transcript, expectedPhrase)) {
        return SpeakerEnrollmentResult(
          ok: false,
          failure: SpeakerEnrollmentValidationFailure.phraseMismatch,
          transcript: transcript,
          weakestTakeIndex: 0,
        );
      }
    }

    if (!(_ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ??
        false)) {
      await _ref
          .read(modelRegistryProvider.notifier)
          .ensureReady(ModelId.speakerId);
    }
    var modelReady =
        _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;
    if (!modelReady) {
      _log.warning('[Enroll] SpeakerId model not ready after ensureReady');
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
      );
    }

    final embeddings = <List<double>>[];
    final embedTakeIndices = <int>[];
    var restoredSpeakerId = false;
    final registry = _ref.read(modelRegistryProvider.notifier);
    for (var takeIndex = 0; takeIndex < clipped.length; takeIndex++) {
      final take = clipped[takeIndex];
      var emb = await speakerService.embedLoudestWindow(
        take,
        modelReady: modelReady,
      );
      if ((emb == null || emb.isEmpty) && !restoredSpeakerId) {
        restoredSpeakerId = true;
        _log.warning('[Enroll] Native speaker_id missing — restoring slot');
        await registry.recoverUnknownNativeModelIfNeeded(
          Exception('Unknown model: ${ModelConstants.speakerIdModelName}'),
          fallbackId: ModelId.speakerId,
          force: true,
        );
        await registry.ensureReady(ModelId.speakerId);
        final readyAgain =
            _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ??
            false;
        if (!readyAgain) {
          break;
        }
        modelReady = true;
        emb = await speakerService.embedLoudestWindow(take, modelReady: true);
      }
      if (emb != null && emb.isNotEmpty) {
        embeddings.add(emb);
        embedTakeIndices.add(takeIndex);
      }
    }
    if (embeddings.length < clipped.length) {
      _log.warning(
        '[Enroll] Embedded ${embeddings.length}/${clipped.length} takes',
      );
    }
    if (embeddings.isEmpty) {
      _log.warning('[Enroll] Rejected — no embeddings from takes');
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
        weakestTakeIndex: clipped.isEmpty ? null : clipped.length - 1,
      );
    }

    final averaged = SpeakerIdService.averageEmbeddings(embeddings);
    if (averaged.isEmpty) {
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
        weakestTakeIndex: embedTakeIndices.isEmpty
            ? null
            : embedTakeIndices.last,
      );
    }

    int weakestTakeIndex() {
      final local = SpeakerIdService.indexOfWeakestEmbedding(embeddings);
      return embedTakeIndices[local];
    }

    await speakerService.saveEnrollment(
      averaged,
      glasslessPhone: glasslessPhone,
      sampleCount: embeddings.length,
    );

    final verifyClip = takes.last;
    final trimmed = SpeakerIdService.trimLeadingLowEnergy(
      verifyClip,
      minKeepSamples: SpeakerIdConstants.enrollTrimMinKeepSamples,
    );
    final selfWindow = SpeakerIdService.enrollmentEmbedWindow(trimmed);
    final (selfOk, selfScore) = await speakerService.verify(
      selfWindow,
      modelReady: true,
      threshold: SpeakerIdConstants.enrollSelfCheckMinScore,
    );
    if (!selfOk) {
      _log.info(
        '[Enroll] Rejected — self-check score=${selfScore.toStringAsFixed(3)} '
        '< ${SpeakerIdConstants.enrollSelfCheckMinScore}',
      );
      await speakerService.clearEnrollment();
      final weak = weakestTakeIndex();
      _log.info('[Enroll] Weakest take index=$weak (vs mean embedding)');
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
        weakestTakeIndex: weak,
      );
    }

    var crossScore = double.nan;
    final crossWindow = SpeakerIdService.enrollmentCrossCheckWindow(trimmed);
    if (crossWindow != null) {
      final (crossOk, cross) = await speakerService.verify(
        crossWindow,
        modelReady: true,
        threshold: SpeakerIdConstants.enrollCrossWindowMinScore,
      );
      crossScore = cross;
      if (!crossOk) {
        _log.warning(
          '[Enroll] Rejected — cross-window score=${cross.toStringAsFixed(3)} '
          '< ${SpeakerIdConstants.enrollCrossWindowMinScore}',
        );
        await speakerService.clearEnrollment();
        final weak = weakestTakeIndex();
        _log.info('[Enroll] Weakest take index=$weak (vs mean embedding)');
        return SpeakerEnrollmentResult(
          ok: false,
          failure: SpeakerEnrollmentValidationFailure.embedFailed,
          transcript: transcript,
          weakestTakeIndex: weak,
        );
      }
    } else {
      _log.info('[Enroll] Cross-window skipped — no second speech 2s');
    }

    _log.info(
      '[Enroll] Multi-take profile saved '
      '(takes=${embeddings.length}, hybrid=$hybrid, '
      'selfScore=${selfScore.toStringAsFixed(3)}, '
      'crossScore=${crossScore.isNaN ? 'skipped' : crossScore.toStringAsFixed(3)})',
    );
    return SpeakerEnrollmentResult(ok: true, transcript: transcript);
  }

  Future<SpeakerEnrollmentResult> validateAndEnroll({
    required List<double> samples,
    required String expectedPhrase,
    required SpeakerIdService speakerService,
    required bool glasslessPhone,
  }) async {
    final rms = SpeakerIdService.computeRms(samples);
    if (rms < SpeakerIdConstants.minRms) {
      _log.info('[Enroll] Rejected — RMS ${rms.toStringAsFixed(4)}');
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.tooQuiet,
      );
    }

    final registry = _ref.read(modelRegistryProvider.notifier);
    if (!(_ref.read(modelRegistryProvider)[ModelId.vad]?.isReady ?? false)) {
      await registry.ensureReady(ModelId.vad);
    }

    final speechFrames = await _countVadSpeechFrames(samples);
    if (speechFrames < SpeakerIdConstants.minVadSpeechFrames) {
      _log.info('[Enroll] Rejected — VAD speech frames=$speechFrames');
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.noSpeech,
      );
    }

    if (!(_ref.read(modelRegistryProvider)[ModelId.whisper]?.isReady ??
        false)) {
      await registry.ensureReady(ModelId.whisper);
    }
    await registry.ensureWhisperReadyForInference();

    final transcript = await _transcribe(samples);
    if (transcript == null || transcript.isEmpty) {
      _log.info('[Enroll] Rejected — empty Whisper transcript');
      return const SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.noSpeech,
      );
    }
    if (!_phraseMatches(transcript, expectedPhrase)) {
      _log.info(
        kDebugMode
            ? '[Enroll] Rejected — STT "$transcript" vs "$expectedPhrase"'
            : '[Enroll] Rejected — phrase mismatch',
      );
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.phraseMismatch,
        transcript: transcript,
      );
    }

    if (!(_ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ??
        false)) {
      await registry.ensureReady(ModelId.speakerId);
    }
    final modelReady =
        _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;
    if (!modelReady) {
      _log.warning('[Enroll] SpeakerId model not ready after ensureReady');
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
      );
    }
    // Safety-net hush trim (runtime verify uses the same trim).
    final trimmed = SpeakerIdService.trimLeadingLowEnergy(
      samples,
      minKeepSamples: SpeakerIdConstants.enrollTrimMinKeepSamples,
    );
    _log.info(
      '[Enroll] Hush trim ${samples.length} → ${trimmed.length} samples',
    );

    var emb = await speakerService.embed(trimmed, modelReady: modelReady);
    if (emb == null || emb.isEmpty) {
      _log.warning('[Enroll] Native speaker_id missing — restoring slot');
      await registry.recoverUnknownNativeModelIfNeeded(
        Exception('Unknown model: ${ModelConstants.speakerIdModelName}'),
        fallbackId: ModelId.speakerId,
        force: true,
      );
      await registry.ensureReady(ModelId.speakerId);
      final readyAgain =
          _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;
      if (readyAgain) {
        emb = await speakerService.embed(trimmed, modelReady: true);
      }
    }
    if (emb == null || emb.isEmpty) {
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
      );
    }

    // Sanity: identical-clip self-check after persist.
    await speakerService.saveEnrollment(
      emb,
      glasslessPhone: glasslessPhone,
      sampleCount: 1,
    );
    final (selfOk, selfScore) = await speakerService.verify(
      trimmed,
      modelReady: true,
      threshold: SpeakerIdConstants.enrollSelfCheckMinScore,
    );
    if (!selfOk) {
      _log.info(
        '[Enroll] Rejected — self-check score=${selfScore.toStringAsFixed(3)} '
        '< ${SpeakerIdConstants.enrollSelfCheckMinScore}',
      );
      await speakerService.clearEnrollment();
      return SpeakerEnrollmentResult(
        ok: false,
        failure: SpeakerEnrollmentValidationFailure.embedFailed,
        transcript: transcript,
      );
    }

    var crossScore = double.nan;
    final crossWindow = SpeakerIdService.enrollmentCrossCheckWindow(trimmed);
    if (crossWindow != null) {
      final (crossOk, cross) = await speakerService.verify(
        crossWindow,
        modelReady: true,
        threshold: SpeakerIdConstants.enrollCrossWindowMinScore,
      );
      crossScore = cross;
      if (!crossOk) {
        _log.warning(
          '[Enroll] Rejected — cross-window score=${cross.toStringAsFixed(3)} '
          '< ${SpeakerIdConstants.enrollCrossWindowMinScore} '
          '(profile would reject the owner at runtime)',
        );
        await speakerService.clearEnrollment();
        return SpeakerEnrollmentResult(
          ok: false,
          failure: SpeakerEnrollmentValidationFailure.embedFailed,
          transcript: transcript,
        );
      }
    } else {
      _log.info('[Enroll] Cross-window skipped — no second speech 2s');
    }

    _log.info(
      '[Enroll] Voice profile saved (heard: "$transcript", '
      'selfScore=${selfScore.toStringAsFixed(3)}, '
      'crossScore=${crossScore.isNaN ? 'skipped' : crossScore.toStringAsFixed(3)})',
    );
    return SpeakerEnrollmentResult(ok: true, transcript: transcript);
  }

  Future<int> _countVadSpeechFrames(List<double> samples) async {
    var speechFrames = 0;
    var needsReset = true;
    final buffer = List<double>.from(samples);
    while (buffer.length >= _vadChunkSamples) {
      final chunk = buffer.sublist(0, _vadChunkSamples);
      buffer.removeRange(0, _vadChunkSamples);
      try {
        final inputJson = <String, dynamic>{
          'audio': qlipInferAudioInput(chunk),
          if (needsReset) 'reset_state': true,
        };
        final result = await QlipSdk.infer(
          modelName: ModelConstants.vadModelName,
          inputJson: inputJson,
        );
        needsReset = false;
        final prob =
            (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
        if (prob >= PipelineConfig.vadThreshold) {
          speechFrames++;
        }
      } catch (e) {
        _log.warning('[Enroll] VAD infer error: $e');
        scheduleUnknownNativeRecover(e, fallbackId: ModelId.vad);
      }
    }
    return speechFrames;
  }

  /// Waits until live enrollment PCM shows VAD speech onset.
  ///
  /// Returns the sample index of the first speech chunk once
  /// [PipelineConfig.vadOnsetFrames] consecutive speech frames are seen, or
  /// `null` on timeout / cancel. Call after the mic is producing audio.
  Future<int?> waitForSpeechOnset({
    required List<double> Function() samplesProvider,
    required bool Function() isActive,
    Duration? timeout,
  }) async {
    final registry = _ref.read(modelRegistryProvider.notifier);
    if (!(_ref.read(modelRegistryProvider)[ModelId.vad]?.isReady ?? false)) {
      await registry.ensureReady(ModelId.vad);
    }

    final wait =
        timeout ??
        Duration(
          milliseconds:
              (SpeakerIdConstants.enrollmentSpeechOnsetTimeoutSec * 1000)
                  .round(),
        );
    final deadline = DateTime.now().add(wait);

    var processedSamples = 0;
    var needsReset = true;
    var consecutiveSpeech = 0;
    var firstSpeechSample = -1;
    var speechRmsSum = 0.0;
    var recoveredUnknownVad = false;
    const ignoreUntil = SpeakerIdConstants.enrollmentOnsetIgnoreSamples;

    while (DateTime.now().isBefore(deadline)) {
      if (!isActive()) {
        return null;
      }
      final samples = samplesProvider();
      while (processedSamples + _vadChunkSamples <= samples.length) {
        final chunkStart = processedSamples;
        final chunk = samples.sublist(
          chunkStart,
          chunkStart + _vadChunkSamples,
        );
        processedSamples += _vadChunkSamples;

        if (chunkStart < ignoreUntil) {
          needsReset = true;
          consecutiveSpeech = 0;
          firstSpeechSample = -1;
          speechRmsSum = 0.0;
          continue;
        }

        try {
          final inputJson = <String, dynamic>{
            'audio': qlipInferAudioInput(chunk),
            if (needsReset) 'reset_state': true,
          };
          final result = await QlipSdk.infer(
            modelName: ModelConstants.vadModelName,
            inputJson: inputJson,
          );
          needsReset = false;
          final prob =
              (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
          if (prob >= PipelineConfig.vadThreshold) {
            if (consecutiveSpeech == 0) {
              firstSpeechSample = chunkStart;
              speechRmsSum = 0.0;
            }
            consecutiveSpeech++;
            speechRmsSum += SpeakerIdService.computeRms(chunk);
            if (consecutiveSpeech >= PipelineConfig.vadOnsetFrames) {
              final meanRms = speechRmsSum / consecutiveSpeech;
              if (meanRms < SpeakerIdConstants.enrollmentOnsetMinRms) {
                _log.info(
                  '[Enroll] Speech onset ignored — low energy '
                  'meanRms=${meanRms.toStringAsFixed(4)} '
                  '(need >=${SpeakerIdConstants.enrollmentOnsetMinRms})',
                );
                consecutiveSpeech = 0;
                firstSpeechSample = -1;
                speechRmsSum = 0.0;
                continue;
              }
              _log.info(
                '[Enroll] Speech onset at sample=$firstSpeechSample '
                '(frames=$consecutiveSpeech, '
                'meanRms=${meanRms.toStringAsFixed(4)})',
              );
              return firstSpeechSample;
            }
          } else {
            consecutiveSpeech = 0;
            firstSpeechSample = -1;
            speechRmsSum = 0.0;
          }
        } catch (e) {
          _log.warning('[Enroll] VAD onset infer error: $e');
          consecutiveSpeech = 0;
          firstSpeechSample = -1;
          speechRmsSum = 0.0;
          if (!recoveredUnknownVad && isUnknownNativeModelError(e)) {
            recoveredUnknownVad = true;
            _log.warning('[Enroll] Native VAD missing — restarting silero_vad');
            await registry.recoverUnknownNativeModelIfNeeded(
              e,
              fallbackId: ModelId.vad,
            );
            needsReset = true;
            processedSamples = chunkStart;
          }
        }
        if (!isActive()) {
          return null;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    _log.info('[Enroll] Speech onset timeout after ${wait.inMilliseconds}ms');
    return null;
  }

  Future<String?> _transcribe(List<double> samples) async {
    try {
      final result = await QlipSdk.infer(
        modelName: ModelConstants.whisperModelName,
        inputJson: {
          'audio': qlipInferAudioInput(samples),
          'language': PipelineConfig.whisperLanguage,
          'max_new_tokens': PipelineConfig.whisperMaxTokens,
        },
      );
      if (result.isEmpty) {
        return null;
      }
      final text = result.first['transcription'] as String?;
      return text?.trim();
    } catch (e) {
      _log.warning('[Enroll] Whisper error: $e');
      scheduleUnknownNativeRecover(e, fallbackId: ModelId.whisper);
      return null;
    }
  }

  bool _phraseMatches(String? transcript, String expected) {
    if (transcript == null || transcript.isEmpty) {
      return false;
    }
    final normExpected = _normalizeWords(expected);
    final normActual = _normalizeWords(_normalizeWakeSttConfusions(transcript));
    if (normExpected.isEmpty) {
      return false;
    }
    final overlap = normExpected.where(normActual.contains).length;
    final ratio = overlap / normExpected.length;
    return ratio >= SpeakerIdConstants.sttMatchMinRatio;
  }

  /// Whisper often hears "Hey Noa" as "You know" / "Hey now" — map before match.
  /// Keeps calibration phrase as [SpeakerIdConstants.calibrationPhrase].
  String _normalizeWakeSttConfusions(String transcript) {
    var t = transcript.toLowerCase();
    t = t.replaceFirst(RegExp(r'^\s*you\s+know\b'), 'hey noa');
    t = t.replaceFirst(RegExp(r'^\s*you\s+no\b'), 'hey noa');
    t = t.replaceFirst(RegExp(r'^\s*hey\s+now\b'), 'hey noa');
    t = t.replaceFirst(RegExp(r'^\s*hey\s+noah\b'), 'hey noa');
    t = t.replaceFirst(RegExp(r'^\s*a\s+noa\b'), 'hey noa');
    return t;
  }

  List<String> _normalizeWords(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r"[^a-z0-9\s']"), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
  }
}
