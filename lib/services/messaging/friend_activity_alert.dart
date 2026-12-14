import 'package:noa/core/constants/fcm_types.dart';

/// The fields of a friend activity alert the app acts on
/// ([FriendActivityFcmTypes]). Push data values arrive as strings and socket
/// values keep their types, so everything is read through [_string].
class FriendActivityAlert {
  const FriendActivityAlert({
    required this.id,
    required this.type,
    this.actorUserId,
    this.winnerId,
  });

  /// Unique per recipient: dedupes push + socket and names the open report.
  final String id;
  final String type;

  /// The friend the alert is about; the first person of a bundle.
  final String? actorUserId;

  /// Set on [FriendActivityFcmTypes.pvpResult].
  final String? winnerId;

  /// Whose card a tap opens: the PvP winner, otherwise the actor.
  String? get cardUserId {
    if (type == FriendActivityFcmTypes.pvpResult) {
      return winnerId ?? actorUserId;
    }
    return actorUserId;
  }

  /// Null when [flat] is not a friend activity alert or carries no `id`.
  static FriendActivityAlert? fromFlat(Map<String, dynamic> flat) {
    final type = _string(flat['type']);
    if (type == null ||
        !FriendActivityFcmTypes.matches(
          type: type,
          category: _string(flat['category']),
        )) {
      return null;
    }
    final id = _string(flat['id']);
    if (id == null) {
      return null;
    }
    return FriendActivityAlert(
      id: id,
      type: type,
      actorUserId: _string(flat['actor_user_id']),
      winnerId: _string(flat['winner_id']),
    );
  }

  static String? _string(Object? raw) {
    final value = raw?.toString().trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }
}
