import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';
import 'package:noa/features/ai_models/utils/unknown_native_model_error.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('SpeakerIdService');

/// Speaker verification (ReDimNet2 via `speaker-id` model).
///
/// Enrollment persists a unit-norm 192-d embedding to app documents.
/// Runtime verify compares wake-word pre-roll audio via cosine similarity.
class SpeakerIdService {
  SpeakerIdService({String? userId})
    : _userId = (userId == null || userId.trim().isEmpty)
          ? null
          : userId.trim();

  static const _modelName = ModelConstants.speakerIdModelName;

  /// Owner of the saved profiles; null (signed out) keeps nothing on disk.
  final String? _userId;

  List<double>? _enrolledEmbedding;
  String? _enrolledMicRoute;
  int _sampleCount = 1;
  DateTime? _lastBlendAt;

  bool get isEnrolled => _enrolledEmbedding != null;

  /// The saved (averaged, unit-norm) voiceprint, or null when not enrolled.
  List<double>? get enrolledEmbedding => _enrolledEmbedding;

  void _forgetEnrollment() {
    _enrolledEmbedding = null;
    _enrolledMicRoute = null;
    _sampleCount = 1;
    _lastBlendAt = null;
  }

  /// Mic route stamped on the saved profile (`halo` / `phone`), if known.
  String? get enrolledMicRoute => _enrolledMicRoute;

  /// True when a voice profile exists and the speaker-id model is resident.
  bool gatingActive(bool modelReady) => modelReady && isEnrolled;

  Future<File?> _enrollmentPath(String micRoute) async {
    final userId = _userId;
    if (userId == null) {
      return null;
    }
    final dir = await getApplicationDocumentsDirectory();
    return File(
      '${dir.path}/'
      '${SpeakerIdConstants.enrollmentFileNameForUserRoute(userId, micRoute)}',
    );
  }

  Future<File> _unownedRoutePath(String micRoute) async {
    final dir = await getApplicationDocumentsDirectory();
    return File(
      '${dir.path}/${SpeakerIdConstants.enrollmentFileNameForRoute(micRoute)}',
    );
  }

  Future<File> _legacyEnrollmentPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/${SpeakerIdConstants.enrollmentFileName}');
  }

  /// Mic route of the current session (last restore/save), for [clearEnrollment].
  String? _sessionMicRoute;

  /// Bumped on every restore/save so a slower restore for the previous mode
  /// cannot overwrite the profile of the mode the user switched to.
  int _routeGeneration = 0;

  /// Deletes profiles saved before they were per account (the single file
  /// and the per-mic files without a user id). Nothing says whose voice they
  /// hold, so no account may adopt them — the user enrolls again.
  Future<void> _dropUnownedProfiles() async {
    final files = [
      await _legacyEnrollmentPath(),
      await _unownedRoutePath(SpeakerIdConstants.micRouteHalo),
      await _unownedRoutePath(SpeakerIdConstants.micRoutePhone),
    ];
    for (final file in files) {
      if (await file.exists()) {
        await file.delete();
        _log.info('[SpeakerId] Removed a voice profile with no account');
      }
    }
  }

  /// Restore the saved voice profile for this session's mic (no-op when
  /// missing or corrupt). Halo and phone each keep their own profile.
  Future<void> restoreEnrollment({required bool glasslessPhone}) async {
    final expectedRoute = SpeakerIdConstants.micRouteForSession(
      glasslessPhone: glasslessPhone,
    );
    _sessionMicRoute = expectedRoute;
    final generation = ++_routeGeneration;
    bool stale() => generation != _routeGeneration;
    try {
      await _dropUnownedProfiles();
      final file = await _enrollmentPath(expectedRoute);
      if (file == null || !await file.exists()) {
        if (!stale()) {
          _forgetEnrollment();
        }
        return;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (stale()) {
        return;
      }
      final platform = decoded['platform'] as String?;
      if (platform != null &&
          platform != VasPlatformModelSettings.platformStamp) {
        _forgetEnrollment();
        return;
      }
      final phraseVersion = decoded['phraseVersion'] as int?;
      if (phraseVersion != null &&
          phraseVersion != SpeakerIdConstants.calibrationPhraseVersion) {
        _forgetEnrollment();
        return;
      }
      final micRoute = decoded['micRoute'] as String?;
      if (micRoute != null && micRoute != expectedRoute) {
        _log.info(
          '[SpeakerId] Enrollment micRoute=$micRoute != session '
          '$expectedRoute — re-enroll required',
        );
        _forgetEnrollment();
        return;
      }
      final emb = (decoded['embedding'] as List?)
          ?.map((e) => (e as num).toDouble())
          .toList();
      if (emb != null && emb.isNotEmpty) {
        _enrolledEmbedding = emb;
        _enrolledMicRoute = expectedRoute;
        final rawCount = decoded['sampleCount'];
        _sampleCount = rawCount is num && rawCount > 0 ? rawCount.toInt() : 1;
        final rawBlend = decoded['lastBlendAt'] as String?;
        _lastBlendAt = rawBlend == null ? null : DateTime.tryParse(rawBlend);
        _log.info('[SpeakerId] Restored $expectedRoute voice profile');
      } else {
        _forgetEnrollment();
      }
    } catch (_) {
      if (!stale()) {
        _forgetEnrollment();
      }
    }
  }

  Future<void> saveEnrollment(
    List<double> embedding, {
    required bool glasslessPhone,
    int? sampleCount,
    DateTime? lastBlendAt,
  }) async {
    final route = SpeakerIdConstants.micRouteForSession(
      glasslessPhone: glasslessPhone,
    );
    _routeGeneration++;
    _sessionMicRoute = route;
    _enrolledEmbedding = embedding;
    _enrolledMicRoute = route;
    if (sampleCount != null) {
      _sampleCount = sampleCount;
    }
    if (lastBlendAt != null) {
      _lastBlendAt = lastBlendAt;
    }
    try {
      final file = await _enrollmentPath(route);
      if (file == null) {
        return;
      }
      await file.writeAsString(
        jsonEncode({
          'version': 1,
          'model': ModelConstants.speakerIdEnginesPath,
          'platform': VasPlatformModelSettings.platformStamp,
          'phraseVersion': SpeakerIdConstants.calibrationPhraseVersion,
          'micRoute': _enrolledMicRoute,
          'sampleCount': _sampleCount,
          'created_at': DateTime.now().toIso8601String(),
          if (_lastBlendAt != null)
            'lastBlendAt': _lastBlendAt!.toIso8601String(),
          'embedding': embedding,
        }),
      );
    } catch (_) {
      // Persistence is best-effort; in-memory enrollment still works.
    }
  }

  /// Clears this session's mic profile (a rejected re-enroll must not wipe
  /// the other mic's). [allRoutes] clears Halo and phone, e.g. Dev Tools reset.
  Future<void> clearEnrollment({bool allRoutes = false}) async {
    _forgetEnrollment();
    _routeGeneration++;
    final route = _sessionMicRoute;
    final routes = allRoutes || route == null
        ? const [
            SpeakerIdConstants.micRouteHalo,
            SpeakerIdConstants.micRoutePhone,
          ]
        : [route];
    try {
      for (final r in routes) {
        final file = await _enrollmentPath(r);
        if (file != null && await file.exists()) {
          await file.delete();
        }
      }
      if (allRoutes) {
        final legacy = await _legacyEnrollmentPath();
        if (await legacy.exists()) {
          await legacy.delete();
        }
      }
    } catch (_) {}
  }

  Future<List<double>?> embed(
    List<double> samples, {
    required bool modelReady,
  }) async {
    if (!modelReady || samples.isEmpty) {
      return null;
    }
    try {
      final audio = audioForEmbed(samples);
      final result = await QlipSdk.infer(
        modelName: _modelName,
        inputJson: {'audio': qlipInferAudioInput(audio)},
      );
      if (result.isEmpty) {
        return null;
      }
      final emb = (result.first['embedding'] as List?)
          ?.map((e) => (e as num).toDouble())
          .toList();
      return emb;
    } catch (e, st) {
      _log.warning('[SpeakerId] embed infer failed (fail-open): $e', e, st);
      scheduleUnknownNativeRecover(e, fallbackId: ModelId.speakerId);
      return null;
    }
  }

  /// Verify [samples] against the enrolled voice. Returns (accepted, score).
  ///
  /// - No enrollment → pass (nothing to gate; hybrid / pre-enroll).
  /// - Enrolled but model not ready → caller should reload SID and
  ///   fail-open the wake so the user is not silently blocked.
  /// - Infer errors with a resident model still fail-open (transient).
  Future<(bool, double)> verify(
    List<double> samples, {
    required bool modelReady,
    required double threshold,
  }) async {
    final enrolled = _enrolledEmbedding;
    if (enrolled == null) {
      return (true, 1.0);
    }
    if (!modelReady) {
      _log.warning(
        '[SpeakerId] verify — enrolled but model not ready (caller should reload)',
      );
      return (true, 0.0);
    }
    if (samples.isEmpty) {
      return (true, 0.0);
    }

    try {
      final audioInput = qlipInferAudioInput(audioForEmbed(samples));
      final Map<String, dynamic> embeddingInput;
      if (Platform.isAndroid) {
        embeddingInput = {
          'data': Float64List.fromList(enrolled),
          'shape': [enrolled.length],
          'dtype': 'float64',
        };
      } else {
        final refF32 = Float32List(enrolled.length);
        for (var i = 0; i < enrolled.length; i++) {
          refF32[i] = enrolled[i];
        }
        embeddingInput = {
          'data': refF32,
          'shape': [enrolled.length],
          'dtype': 'float32',
        };
      }

      final result = await QlipSdk.infer(
        modelName: _modelName,
        inputJson: {'audio': audioInput, 'embedding': embeddingInput},
      );
      if (result.isEmpty) {
        return (true, 0.0);
      }
      final sim = (result.first['similarity'] as num?)?.toDouble();
      if (sim != null) {
        return (sim >= threshold, sim);
      }
      final emb = (result.first['embedding'] as List?)
          ?.map((e) => (e as num).toDouble())
          .toList();
      if (emb == null) {
        return (true, 0.0);
      }
      final score = cosineSimilarity(emb, enrolled);
      return (score >= threshold, score);
    } catch (e, st) {
      _log.warning('[SpeakerId] verify infer failed (fail-open): $e', e, st);
      scheduleUnknownNativeRecover(e, fallbackId: ModelId.speakerId);
      return (true, 0.0);
    }
  }

  /// Drop leading near-silence so speaker-id embeds speech, not hush.
  ///
  /// Used symmetrically: enrollment clips before [embed] and runtime wake
  /// verify snapshots. Keeps at least [minKeepSamples] at the tail.
  static List<double> trimLeadingLowEnergy(
    List<double> samples, {
    required int minKeepSamples,
  }) {
    if (samples.length <= minKeepSamples) {
      return samples;
    }
    const frame = 320; // 20 ms @ 16 kHz
    const energyFloor = 1e-4; // ~rms 0.01 squared mean
    var start = 0;
    while (start + frame < samples.length - minKeepSamples) {
      var sumSq = 0.0;
      for (var i = start; i < start + frame; i++) {
        final s = samples[i];
        sumSq += s * s;
      }
      if (sumSq / frame >= energyFloor) {
        break;
      }
      start += frame;
    }
    if (start == 0) {
      return samples;
    }
    return samples.sublist(start);
  }

  static double cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length || a.isEmpty) {
      return 0.0;
    }
    var dot = 0.0;
    var na = 0.0;
    var nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na == 0 || nb == 0) {
      return 0.0;
    }
    return dot / (math.sqrt(na) * math.sqrt(nb));
  }

  /// Index of the embedding least like the mean (for dropping a bad enroll take).
  ///
  /// Final profiles still [averageEmbeddings] of whatever takes remain after
  /// drop + replacement — same multi-take save path.
  static int indexOfWeakestEmbedding(List<List<double>> embeddings) {
    if (embeddings.isEmpty) {
      return 0;
    }
    if (embeddings.length == 1) {
      return 0;
    }
    final avg = averageEmbeddings(embeddings);
    var worst = 0;
    var worstScore = double.infinity;
    for (var i = 0; i < embeddings.length; i++) {
      final score = cosineSimilarity(embeddings[i], avg);
      if (score < worstScore) {
        worstScore = score;
        worst = i;
      }
    }
    return worst;
  }

  /// ReDimNet always sees 2 s @ 16 kHz — tile if short, cap if long.
  /// Same class of bug as omitting TTS `revision` (wrong native input).
  static List<double> audioForEmbed(List<double> samples) {
    const target = SpeakerIdConstants.enrollEmbedWindowSamples;
    if (samples.isEmpty || samples.length == target) {
      return samples;
    }
    if (samples.length > target) {
      return samples.sublist(0, target);
    }
    final out = List<double>.filled(target, 0);
    for (var i = 0; i < target; i++) {
      out[i] = samples[i % samples.length];
    }
    return out;
  }

  static double computeRms(List<double> samples) {
    if (samples.isEmpty) {
      return 0.0;
    }
    var sumSq = 0.0;
    for (final s in samples) {
      sumSq += s * s;
    }
    return math.sqrt(sumSq / samples.length);
  }

  /// Take-quality RMS: loudest 2 s when available, else full-clip average.
  ///
  /// Enrollment UI used to gate on full-clip average only — a good shout plus
  /// trailing hush after a long timed window could fail [minRms].
  static double takeQualityRms(List<double> samples) {
    final window = loudestWindow(samples);
    if (window != null) {
      return computeRms(window);
    }
    return computeRms(samples);
  }

  /// Start index of the [windowSamples] window with maximum RMS energy.
  static int maxRmsWindowStart(
    List<double> samples, {
    int windowSamples = SpeakerIdConstants.enrollEmbedWindowSamples,
    int stepSamples = 4000,
  }) {
    if (samples.length <= windowSamples) {
      return 0;
    }
    final prefix = List<double>.filled(samples.length + 1, 0.0);
    for (var i = 0; i < samples.length; i++) {
      prefix[i + 1] = prefix[i] + samples[i] * samples[i];
    }
    var bestStart = 0;
    var bestEnergy = -1.0;
    for (var s = 0; s + windowSamples <= samples.length; s += stepSamples) {
      final energy = prefix[s + windowSamples] - prefix[s];
      if (energy > bestEnergy) {
        bestEnergy = energy;
        bestStart = s;
      }
    }
    return bestStart;
  }

  /// Mean-pool + L2-normalize embedding vectors (Stage lab calibration).
  static List<double> averageEmbeddings(List<List<double>> embeddings) {
    if (embeddings.isEmpty) {
      return const [];
    }
    final dim = embeddings.first.length;
    final out = List<double>.filled(dim, 0.0);
    for (final emb in embeddings) {
      if (emb.length != dim) {
        continue;
      }
      for (var i = 0; i < dim; i++) {
        out[i] += emb[i];
      }
    }
    final n = embeddings.length.toDouble();
    for (var i = 0; i < dim; i++) {
      out[i] /= n;
    }
    var norm = 0.0;
    for (final v in out) {
      norm += v * v;
    }
    norm = math.sqrt(norm);
    if (norm <= 0) {
      return out;
    }
    for (var i = 0; i < dim; i++) {
      out[i] /= norm;
    }
    return out;
  }

  /// Loudest 2 s of [samples], tiled/capped for ReDimNet.
  static List<double> enrollmentEmbedWindow(List<double> samples) {
    if (samples.isEmpty) {
      return const [];
    }
    final start = maxRmsWindowStart(samples);
    final end = math.min(
      start + SpeakerIdConstants.enrollEmbedWindowSamples,
      samples.length,
    );
    return audioForEmbed(samples.sublist(start, end));
  }

  /// A second 2 s of speech that does not largely overlap the loudest window.
  ///
  /// Null when the only usable 2 s is the loudest one — typical after the
  /// calibration phrase when the timed 5 s tail is hush. Callers skip the
  /// cross-window gate instead of verifying silence (which always fails).
  static List<double>? enrollmentCrossCheckWindow(List<double> samples) {
    const w = SpeakerIdConstants.enrollEmbedWindowSamples;
    const minOffset = SpeakerIdConstants.sampleRate;
    if (samples.length < w + minOffset) {
      return null;
    }
    final best = maxRmsWindowStart(samples);
    final loudEnd = math.min(best + w, samples.length);
    final loudestRms = computeRms(samples.sublist(best, loudEnd));
    final minAltRms = math.max(
      SpeakerIdConstants.minRms,
      loudestRms * SpeakerIdConstants.enrollCrossWindowMinRmsRatio,
    );
    final lastStart = samples.length - w;
    final candidates = <int>{
      0,
      (best - w).clamp(0, lastStart),
      (best + w).clamp(0, lastStart),
      lastStart,
    };
    List<double>? picked;
    var bestRms = minAltRms;
    for (final start in candidates) {
      if ((start - best).abs() < minOffset) {
        continue;
      }
      final chunk = samples.sublist(start, start + w);
      final rms = computeRms(chunk);
      if (rms > bestRms) {
        bestRms = rms;
        picked = chunk;
      }
    }
    return picked;
  }

  /// Embed the loudest [enrollEmbedWindowSamples] slice of [samples].
  Future<List<double>?> embedLoudestWindow(
    List<double> samples, {
    required bool modelReady,
  }) async {
    if (samples.isEmpty) {
      return null;
    }
    final trimmed = trimLeadingLowEnergy(
      samples,
      minKeepSamples: SpeakerIdConstants.enrollTrimMinKeepSamples,
    );
    final window = enrollmentEmbedWindow(trimmed);
    if (window.isEmpty) {
      return null;
    }
    return embed(window, modelReady: modelReady);
  }

  /// Loudest [windowSamples] slice, or null when the clip is shorter.
  static List<double>? loudestWindow(
    List<double> samples, {
    int windowSamples = SpeakerIdConstants.enrollEmbedWindowSamples,
  }) {
    if (samples.length < windowSamples) {
      return null;
    }
    final start = maxRmsWindowStart(samples, windowSamples: windowSamples);
    return samples.sublist(start, start + windowSamples);
  }

  static List<double> l2Normalize(List<double> values) {
    var norm = 0.0;
    for (final v in values) {
      norm += v * v;
    }
    norm = math.sqrt(norm);
    if (norm <= 0) {
      return List<double>.from(values);
    }
    final out = List<double>.filled(values.length, 0.0);
    for (var i = 0; i < values.length; i++) {
      out[i] = values[i] / norm;
    }
    return out;
  }

  /// Running mean `normalize((old * n + neu) / (n + 1))`.
  static List<double> runningMeanBlend(
    List<double> old,
    List<double> neu,
    int n,
  ) {
    if (old.length != neu.length || old.isEmpty || n < 0) {
      return old;
    }
    final denom = n + 1;
    final out = List<double>.filled(old.length, 0.0);
    for (var i = 0; i < old.length; i++) {
      out[i] = (old[i] * n + neu[i]) / denom;
    }
    return l2Normalize(out);
  }

  /// After a high-confidence owner verify, fold loudest 2 s into the profile.
  ///
  /// Skip: not enrolled, score too low, interval not elapsed, cap 20,
  /// clip shorter than 2 s. [longUtterance] uses a 10 min floor instead of 24 h.
  /// Most 2 s windows [_allVoicedWindowsMatch] checks (spread over the clip).
  static const int _blendCheckMaxWindows = 8;

  /// A long clip is folded into the profile only if every voiced 2 s window
  /// is the user — the loudest window alone passed while another person
  /// spoke in the rest of it. [verify] reads only a clip's first 2 s, so the
  /// windows are checked one by one.
  Future<bool> _allVoicedWindowsMatch(List<double> pcm) async {
    const win = SpeakerIdConstants.enrollEmbedWindowSamples;
    final count = pcm.length ~/ win;
    if (count == 0) {
      return false;
    }
    final picks = count <= _blendCheckMaxWindows
        ? [for (var i = 0; i < count; i++) i]
        : [
            for (var k = 0; k < _blendCheckMaxWindows; k++)
              k * count ~/ _blendCheckMaxWindows,
          ];
    var voiced = 0;
    for (final i in picks) {
      final window = pcm.sublist(i * win, (i + 1) * win);
      if (computeRms(window) < SpeakerIdConstants.minRms) {
        continue;
      }
      voiced++;
      final (_, score) = await verify(
        window,
        modelReady: true,
        threshold: SpeakerIdConstants.onlineBlendMinScore,
      );
      if (score < SpeakerIdConstants.onlineBlendMinScore) {
        _log.info(
          '[SpeakerId] blend skipped — window ${i + 1}/$count scored '
          '${score.toStringAsFixed(2)} (another voice in the clip)',
        );
        return false;
      }
    }
    if (voiced == 0) {
      _log.fine('[SpeakerId] blend skipped (no voiced window)');
      return false;
    }
    return true;
  }

  Future<void> maybeBlendHighConfidenceSample(
    List<double> pcm, {
    required double score,
    required bool modelReady,
    required bool glasslessPhone,
    bool longUtterance = false,
  }) async {
    final enrolled = _enrolledEmbedding;
    if (enrolled == null || !modelReady) {
      return;
    }
    if (score < SpeakerIdConstants.onlineBlendMinScore) {
      _log.fine('[SpeakerId] blend skipped (score)');
      return;
    }
    if (longUtterance &&
        pcm.length < SpeakerIdConstants.onlineBlendLongUtteranceMinSamples) {
      _log.fine('[SpeakerId] blend skipped (utterance too short)');
      return;
    }
    final last = _lastBlendAt;
    final minInterval = longUtterance
        ? SpeakerIdConstants.onlineBlendLongUtteranceInterval
        : SpeakerIdConstants.onlineBlendInterval;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      _log.fine('[SpeakerId] blend skipped (too soon)');
      return;
    }
    if (_sampleCount >= SpeakerIdConstants.onlineBlendMaxSamples) {
      _log.fine('[SpeakerId] blend skipped (cap)');
      return;
    }
    if (longUtterance && !await _allVoicedWindowsMatch(pcm)) {
      return;
    }
    final window = loudestWindow(pcm);
    if (window == null) {
      _log.fine('[SpeakerId] blend skipped (short clip)');
      return;
    }
    if (computeRms(window) < SpeakerIdConstants.minRms) {
      _log.fine('[SpeakerId] blend skipped (rms)');
      return;
    }
    final emb = await embed(window, modelReady: true);
    if (emb == null || emb.isEmpty) {
      return;
    }
    final blended = runningMeanBlend(enrolled, l2Normalize(emb), _sampleCount);
    final nextCount = _sampleCount + 1;
    await saveEnrollment(
      blended,
      glasslessPhone: glasslessPhone,
      sampleCount: nextCount,
      lastBlendAt: DateTime.now(),
    );
    _log.info('[SpeakerId] blended n=$nextCount');
  }
}
