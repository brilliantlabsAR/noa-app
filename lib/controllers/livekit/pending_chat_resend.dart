/// The one user query that was sent (or tried) but has no agent reply yet.
class PendingChatQuery {
  const PendingChatQuery({
    required this.text,
    required this.isVoice,
    required this.sentAt,
  });

  final String text;
  final bool isVoice;
  final DateTime sentAt;
}

/// Tracks the in-flight `lk.chat` query so a LiveKit drop does not lose it.
///
/// A query sent just before the room drops reaches a session that may be gone
/// by the time the reply is ready, and a query sent while the room is
/// reconnecting is never delivered — both left the UI on "thinking" forever.
/// After the rejoin the query is sent once more; never twice, and never when
/// it is older than [maxAge] (the user has moved on).
class PendingChatResend {
  static const Duration maxAge = Duration(seconds: 45);

  PendingChatQuery? _query;
  bool _resent = false;
  bool _acked = false;
  bool _delivered = false;
  bool _roomDropped = false;

  bool get hasPending => _query != null;

  PendingChatQuery? get query => _query;

  /// A new user query is going out (or was blocked by a dropped room).
  void note(String text, {required bool isVoice, required DateTime now}) {
    _query = PendingChatQuery(text: text, isVoice: isVoice, sentAt: now);
    _resent = false;
    _acked = false;
    _delivered = false;
    _roomDropped = false;
  }

  /// The text was published to the room.
  void noteDelivered() {
    if (_query != null) {
      _delivered = true;
    }
  }

  /// The room really dropped (not a silent media heal) while this query was
  /// waiting — the reply, if any, could not reach us.
  void noteRoomDropped() {
    if (_query != null) {
      _roomDropped = true;
    }
  }

  bool get agentAcked => _acked;

  /// The agent went to `thinking` after this query was sent — it has it.
  void noteAgentAck() {
    if (_query != null) {
      _acked = true;
    }
  }

  /// Agent reply text arrived. Only counts for an acked query: after a
  /// barge-in, late chunks of the previous reply land before the new query is
  /// acked and must not cancel its resend. Returns true when cleared.
  bool clearOnAgentReply() {
    if (_query == null || !_acked) {
      return false;
    }
    clear();
    return true;
  }

  /// The user left, the agent refused the turn, or the query expired.
  void clear() {
    _query = null;
    _resent = false;
    _acked = false;
    _delivered = false;
    _roomDropped = false;
  }

  bool isExpired(DateTime now) {
    final query = _query;
    if (query == null) {
      return false;
    }
    return now.difference(query.sentAt) > maxAge;
  }

  /// The query to send again now that the room is usable, or null.
  ///
  /// A delivered query is only resent after a real room drop: on a silent
  /// media heal (same session, same agent) the agent still has it and a second
  /// copy would be answered twice. A query that never went out is always
  /// eligible. Does not mark it resent — see [markResent].
  PendingChatQuery? peekForResend(DateTime now) {
    final query = _query;
    if (query == null || _resent) {
      return null;
    }
    if (isExpired(now)) {
      clear();
      return null;
    }
    if (_delivered && !_roomDropped) {
      return null;
    }
    return query;
  }

  /// The resend passed every drop gate and is going out. Until then the query
  /// stays eligible, so a resend blocked by an overlay or another flap is not
  /// lost. After this a further drop never sends it a third time.
  void markResent() {
    if (_query != null) {
      _resent = true;
      _delivered = false;
      _roomDropped = false;
      _acked = false;
    }
  }
}
