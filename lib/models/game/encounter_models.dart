/// Typed models for the Encounter payload produced by the backend functions.
///
/// This replaces previous `dynamic`/`Map<String, dynamic>` usage to:
/// - Keep UI code safe and readable
/// - Avoid runtime `as` casts scattered around the codebase
///
/// Note: keep this file imported consistently via `package:noa/...` to avoid
/// duplicate-library type issues.
class EncounterPayload {
  final String? userId;
  final EncounterOpponent opponent;

  const EncounterPayload({required this.userId, required this.opponent});

  factory EncounterPayload.fromJson(Map<String, dynamic> json) {
    return EncounterPayload(
      userId: json['userId'] as String?,
      opponent: EncounterOpponent.fromJson(
        (json['opponent'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
    );
  }
}

class EncounterOpponent {
  final String name;
  final String? animal;
  final String? emoji;
  final String? challengeName;

  /// The verbal challenge / taunt shown in the invite bubble.
  final String? introDialogue;

  /// The 3rd-person scene-setting opener shown at Round 1 start.
  final String? openerDialogue;

  /// Challenge description from the server
  /// (e.g. "Binky challenges you for Ping-Pong Checkpoint, wanna fight?").
  /// When present this replaces the default "%1 challenges you for %2!" template.
  final String? challengeDescription;

  /// Image URL from the server. Null if not provided.
  final String? imageUrl;

  /// Second NPC portrait (map pin) drawn when [imageUrl] fails to load.
  final String? fallbackImageUrl;

  /// Pose name → image URL (`happy_bust`, `win`, `lose`) for the Halo
  /// portrait and the match ending. PvP only; empty when the server sends
  /// none, and every reader falls back to [imageUrl] or a bundled asset.
  final Map<String, String> poses;

  const EncounterOpponent({
    required this.name,
    required this.animal,
    required this.emoji,
    this.challengeName,
    required this.introDialogue,
    this.openerDialogue,
    this.challengeDescription,
    required this.imageUrl,
    this.fallbackImageUrl,
    this.poses = const {},
  });

  /// Same opponent with [poses] filled in (fetched after the payload).
  EncounterOpponent withPoses(Map<String, String> poses) {
    return EncounterOpponent(
      name: name,
      animal: animal,
      emoji: emoji,
      challengeName: challengeName,
      introDialogue: introDialogue,
      openerDialogue: openerDialogue,
      challengeDescription: challengeDescription,
      imageUrl: imageUrl,
      fallbackImageUrl: fallbackImageUrl,
      poses: poses,
    );
  }

  static const String poseHappyBust = 'happy_bust';
  static const String poseWin = 'win';
  static const String poseLose = 'lose';

  /// URL of [pose], or null when the server did not send it.
  String? poseUrl(String pose) {
    final url = poses[pose]?.trim();
    return url == null || url.isEmpty ? null : url;
  }

  /// Pose map from either shape the API uses: `{pose: url}` or
  /// `{pose: {medium: url, …}}` (the sized form of `/avatar-poses/`).
  static Map<String, String> posesFromJson(Object? raw) {
    if (raw is! Map) {
      return const {};
    }
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString().trim();
      final value = entry.value;
      String? url;
      if (value is String) {
        url = value;
      } else if (value is Map) {
        url =
            (value['medium'] ??
                    value['large'] ??
                    value['small'] ??
                    value['url'])
                ?.toString();
      }
      final cleaned = _cleanImageUrl(url?.trim());
      if (key.isNotEmpty && cleaned != null && cleaned.isNotEmpty) {
        out[key] = cleaned;
      }
    }
    return out;
  }

  factory EncounterOpponent.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String?) ?? 'Unknown';
    return EncounterOpponent(
      poses: posesFromJson(
        json['avatarPoses'] ?? json['avatar_poses'] ?? json['poses'],
      ),
      name: name,
      animal: json['animal'] as String?,
      emoji: json['emoji'] as String?,
      challengeName: json['challengeName'] as String?,
      introDialogue: json['introDialogue'] as String?,
      openerDialogue: json['openerDialogue'] as String?,
      challengeDescription: json['challengeDescription'] as String?,
      imageUrl: _cleanImageUrl(
        (json['imageUrl'] as String?)?.isNotEmpty == true
            ? json['imageUrl'] as String
            : (json['image_url'] as String?)?.isNotEmpty == true
            ? json['image_url'] as String
            : null,
      ),
      fallbackImageUrl: _cleanImageUrl(json['fallbackImageUrl'] as String?),
    );
  }

  /// Strip admin-only query params from API storage URLs so Flutter's
  /// Image.network can load them without auth headers.
  static String? _cleanImageUrl(String? url) {
    if (url == null) {
      return null;
    }
    return url
        .replaceAll('&mode=admin', '')
        .replaceAll('?mode=admin&', '?')
        .replaceAll('?mode=admin', '');
  }
}
