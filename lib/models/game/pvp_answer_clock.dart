import 'package:noa/services/game/pvp_session_fields.dart';

/// The 30-second answer window of a PvP quiz match (game-service
/// `answer_window_fields`): once one player has answered everything, the
/// other is on the clock. Null fields on the wire mean no clock is running.
///
/// Arrives on the quiz `pvp` view (friend rows, map pins), the `quiz` block
/// of `GET /api/game/pvp/challenge/{id}/`, the answer response and every
/// quiz push. Pushes carry numbers as strings and drop the fields entirely
/// when no clock runs; both read as "no clock" here.
///
/// The countdown trusts the server clock, not the phone: the offset between
/// `server_time` and the phone is taken once at parse and applied on every
/// tick, so a phone that is minutes off still shows ~30 s.
class PvpAnswerClock {
  const PvpAnswerClock({
    required this.deadline,
    required this.forUserId,
    required this.windowSeconds,
    required this.phoneOffset,
  });

  /// When the window closes (UTC, server time).
  final DateTime deadline;

  /// Who must answer before [deadline].
  final String forUserId;

  /// Full window length, for the bar.
  final int windowSeconds;

  /// `server_time - phone_now` at parse time.
  final Duration phoneOffset;

  /// Same window: [phoneOffset] is re-measured on every parse, so it is not
  /// part of equality.
  @override
  bool operator ==(Object other) =>
      other is PvpAnswerClock &&
      other.deadline == deadline &&
      other.forUserId == forUserId &&
      other.windowSeconds == windowSeconds;

  @override
  int get hashCode => Object.hash(deadline, forUserId, windowSeconds);

  /// Null when no clock is running (fields absent or null).
  static PvpAnswerClock? fromMap(Map<String, dynamic> map) {
    final rawDeadline = pvpString(map, 'answer_deadline');
    final forUserId = pvpString(map, 'answer_deadline_for');
    if (rawDeadline == null || forUserId == null || forUserId.isEmpty) {
      return null;
    }
    final deadline = DateTime.tryParse(rawDeadline)?.toUtc();
    if (deadline == null) {
      return null;
    }
    final phoneNow = DateTime.now().toUtc();
    final serverNow =
        DateTime.tryParse(pvpString(map, 'server_time') ?? '')?.toUtc() ??
        phoneNow;
    final window = pvpInt(map, 'answer_window_seconds');
    return PvpAnswerClock(
      deadline: deadline,
      forUserId: forUserId,
      windowSeconds: window != null && window > 0 ? window : 30,
      phoneOffset: serverNow.difference(phoneNow),
    );
  }

  /// An already-closed window for [userId]: the server refused an answer
  /// because the deadline passed, so the card shows 0:00 at once while the
  /// result is read back.
  factory PvpAnswerClock.expiredFor(String userId, {DateTime? now}) {
    return PvpAnswerClock(
      deadline: (now ?? DateTime.now()).toUtc(),
      forUserId: userId.trim(),
      windowSeconds: 30,
      phoneOffset: Duration.zero,
    );
  }

  /// True when [userId] is the one who must answer.
  bool isFor(String? userId) =>
      userId != null && userId.trim().isNotEmpty && forUserId == userId.trim();

  /// Server-corrected time left; never negative.
  Duration remaining({DateTime? now}) {
    final phoneNow = (now ?? DateTime.now()).toUtc();
    final left = deadline.difference(phoneNow.add(phoneOffset));
    return left.isNegative ? Duration.zero : left;
  }

  int secondsRemaining({DateTime? now}) {
    final left = remaining(now: now);
    // Round up so the display reads 0:30 → 0:01 → 0:00, never skipping.
    return ((left.inMilliseconds + 999) ~/ 1000).clamp(0, windowSeconds);
  }

  bool isExpired({DateTime? now}) => remaining(now: now) == Duration.zero;

  /// `m:ss` for the card.
  static String format(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final m = s ~/ 60;
    final r = s % 60;
    return '$m:${r.toString().padLeft(2, '0')}';
  }
}
