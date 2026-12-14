/// Whether the viewer can wave 👋 at a player, from `wave` on
/// `GET /api/users/{id}/` or the answer of the wave route.
class UserWaveState {
  const UserWaveState({required this.canWave, this.nextAllowedAt});

  final bool canWave;

  /// When the next wave at this player is allowed (UTC); null = unknown.
  final DateTime? nextAllowedAt;

  /// True when a wave can be sent at [now]: the server said so, or its
  /// wait time has passed since.
  bool canWaveAt(DateTime now) {
    if (canWave) {
      return true;
    }
    final next = nextAllowedAt;
    return next != null && !now.toUtc().isBefore(next);
  }

  /// `{can_wave, next_allowed_at}`. Null when the server sends no `wave`
  /// (a server without waves): the card then shows no 👋.
  static UserWaveState? tryParse(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final canWave = raw['can_wave'] ?? raw['canWave'];
    if (canWave is! bool) {
      return null;
    }
    return UserWaveState(
      canWave: canWave,
      nextAllowedAt: _time(raw['next_allowed_at'] ?? raw['nextAllowedAt']),
    );
  }

  /// The wave route's `{waved_at, next_allowed_at}`: just waved, so not
  /// again until `next_allowed_at`.
  static UserWaveState afterWave(Map<String, dynamic> json) {
    return UserWaveState(
      canWave: false,
      nextAllowedAt: _time(json['next_allowed_at'] ?? json['nextAllowedAt']),
    );
  }

  static DateTime? _time(Object? raw) {
    if (raw == null) {
      return null;
    }
    return DateTime.tryParse(raw.toString())?.toUtc();
  }
}
