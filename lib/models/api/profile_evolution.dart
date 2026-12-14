import 'package:freezed_annotation/freezed_annotation.dart';

part 'profile_evolution.freezed.dart';
part 'profile_evolution.g.dart';

/// Open avatar-evolution gate from `GET /api/users/me/` (`evolution`), null
/// when nothing is pending. Lets the "Evolve?" callout reappear on launch
/// even when the `evolution_questions_ready` push never reached the device.
///
/// `pending`    → questions generated, not answered.
/// `processing` → answered, avatar_service still regenerating the avatar.
@freezed
sealed class ProfileEvolution with _$ProfileEvolution {
  const ProfileEvolution._();

  const factory ProfileEvolution({
    @Default(0) int pendingQuestionId,
    @Default(0) int evolutionLevel,
    @Default('pending') String status,
  }) = _ProfileEvolution;

  factory ProfileEvolution.fromJson(Map<String, dynamic> json) =>
      _$ProfileEvolutionFromJson(json);

  bool get isPending => status == 'pending';

  bool get isProcessing => status == 'processing';
}
