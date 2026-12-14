import 'package:noa/features/advice/models/advice_summary.dart';

/// An advice ask waiting for its owner's OK (`advice_approval` push data or
/// `GET /api/game/advice/pending/`): the question the player's freed shadow
/// wants to take to other players. Ignored for 48 h, it never goes out.
class AdvicePending {
  const AdvicePending({
    required this.challengeId,
    required this.question,
    this.shadow,
    this.expiresAt,
  });

  final String challengeId;
  final String question;
  final AdviceShadow? shadow;
  final DateTime? expiresAt;

  static AdvicePending? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = _str(json['challenge_id']);
    final question = _str(json['question']);
    if (id == null || question == null) {
      return null;
    }
    return AdvicePending(
      challengeId: id,
      question: question,
      shadow: AdviceShadow.fromJson(json['shadow']),
      expiresAt: DateTime.tryParse(_str(json['expires_at']) ?? '')?.toUtc(),
    );
  }
}

String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
