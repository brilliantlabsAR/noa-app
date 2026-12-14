import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'speaker_id_provider.g.dart';

/// Bumped after save/clear so enrollment listeners rebuild. The service
/// instance itself does not change identity on save.
class SpeakerIdEnrollmentEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void bump() {
    state++;
  }
}

final speakerIdEnrollmentEpochProvider =
    NotifierProvider<SpeakerIdEnrollmentEpoch, int>(
      SpeakerIdEnrollmentEpoch.new,
    );

/// Global speaker verification service — enrollment + runtime verify.
@Riverpod(keepAlive: true)
class SpeakerIdNotifier extends _$SpeakerIdNotifier {
  late SpeakerIdService _service;

  @override
  SpeakerIdService build() {
    // Profiles are per account: a login switch rebuilds with the new owner.
    final userId = ref.watch(appStateManagerProvider.select((s) => s.userId));
    _service = SpeakerIdService(userId: userId);
    ref.listen(glasslessModeNotifierProvider, (previous, next) {
      unawaited(_service.restoreEnrollment(glasslessPhone: next));
    });
    final glassless = ref.read(glasslessModeNotifierProvider);
    final service = _service;
    unawaited(
      service.restoreEnrollment(glasslessPhone: glassless).then((_) {
        // Setup re-checks "enrolled" for this account once the file is read.
        if (ref.mounted && identical(service, _service)) {
          _bumpEnrollmentEpoch();
        }
      }),
    );
    return _service;
  }

  SpeakerIdService get service => _service;

  bool get isEnrolled => _service.isEnrolled;

  bool get modelReady =>
      ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;

  bool get gatingActive => _service.gatingActive(modelReady);

  Future<void> restoreEnrollment({required bool glasslessPhone}) =>
      _service.restoreEnrollment(glasslessPhone: glasslessPhone);

  Future<List<double>?> embed(List<double> samples) =>
      _service.embed(samples, modelReady: modelReady);

  Future<(bool, double)> verify(
    List<double> samples, {
    required double threshold,
  }) => _service.verify(samples, modelReady: modelReady, threshold: threshold);

  Future<void> saveEnrollment(
    List<double> embedding, {
    required bool glasslessPhone,
    int? sampleCount,
    DateTime? lastBlendAt,
  }) async {
    await _service.saveEnrollment(
      embedding,
      glasslessPhone: glasslessPhone,
      sampleCount: sampleCount,
      lastBlendAt: lastBlendAt,
    );
    _bumpEnrollmentEpoch();
  }

  Future<void> maybeBlendHighConfidenceSample(
    List<double> pcm, {
    required double score,
    required bool glasslessPhone,
    bool longUtterance = false,
  }) {
    return _service.maybeBlendHighConfidenceSample(
      pcm,
      score: score,
      modelReady: modelReady,
      glasslessPhone: glasslessPhone,
      longUtterance: longUtterance,
    );
  }

  Future<void> clearEnrollment({bool allRoutes = false}) async {
    await _service.clearEnrollment(allRoutes: allRoutes);
    _bumpEnrollmentEpoch();
  }

  void _bumpEnrollmentEpoch() {
    ref.read(speakerIdEnrollmentEpochProvider.notifier).bump();
  }
}
