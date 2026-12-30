import 'package:livekit_client/livekit_client.dart' show DisconnectReason;

/// What to do after an unexpected LiveKit room drop.
enum LiveKitRejoinAction {
  /// Soft rejoin, cached token is fine.
  rejoin,

  /// Room / dispatch is gone server-side — rejoin with a newly minted token.
  rejoinWithFreshToken,

  /// We asked for this disconnect — do not rejoin.
  none,

  /// Kicked too many times in a row — stop auto-rejoin until the user retries.
  giveUp,

  /// The agent ended the session with `assistant_error` `reconnect: false`
  /// (e.g. the user's own voice key is unusable): a new session would fail
  /// the same way, so stay stopped until the user changes something.
  agentEnded,
}

class LiveKitRejoinDecision {
  const LiveKitRejoinDecision(this.action, this.delay);

  final LiveKitRejoinAction action;
  final Duration delay;

  bool get allowsRejoin =>
      action == LiveKitRejoinAction.rejoin ||
      action == LiveKitRejoinAction.rejoinWithFreshToken;
}

/// Picks the rejoin delay from the SDK [DisconnectReason] of the current drop.
///
/// `duplicateIdentity` means another connection joined `<uid>-room` with our
/// identity and the server kicked us. Rejoining straight away only kicks the
/// other holder, which rejoins and kicks us back — back off, then give up.
///
/// One drop reaches the controller twice: the connectionState backup fires
/// first with a null reason, then the SDK event carries the real one. The
/// policy keeps the real reason so both passes decide the same way.
class LiveKitRejoinPolicy {
  static const Duration defaultDelay = Duration(milliseconds: 300);
  static const Duration freshTokenDelay = Duration(seconds: 1);
  static const List<Duration> duplicateIdentityDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
  ];
  static const Duration duplicateIdentityWindow = Duration(seconds: 60);

  final List<DateTime> _duplicateKicks = [];
  DisconnectReason? _dropReason;
  String? _agentEndedMessage;

  /// User-facing text of the `reconnect: false` error that ended the
  /// session; null when no such stop is in force.
  String? get agentEndedMessage => _agentEndedMessage;

  /// The agent said not to reconnect. The room delete that follows (~300 ms)
  /// is expected, and nothing rejoins until [clearAgentEnded] or a new join.
  void noteAgentEnded(String message) {
    _agentEndedMessage = message;
  }

  /// The user changed what the stop was about (e.g. the voice key).
  void clearAgentEnded() {
    _agentEndedMessage = null;
  }

  /// Reason of the drop being handled (null until the SDK event arrives).
  DisconnectReason? get dropReason => _dropReason;

  /// Call for every disconnect callback. A null [reason] (backup listener)
  /// never overwrites a real one and is never counted as a kick.
  void noteDrop(DisconnectReason? reason, DateTime now) {
    if (reason == null) {
      return;
    }
    _dropReason = reason;
    if (reason == DisconnectReason.duplicateIdentity) {
      _prune(now);
      _duplicateKicks.add(now);
    }
  }

  /// A new join attempt begins — whatever ends it is a new drop with its own
  /// reason. Without this a stale `duplicateIdentity` would relabel a later
  /// plain network failure. Kicks stay until they age out of
  /// [duplicateIdentityWindow].
  void noteJoinStarted() {
    _dropReason = null;
    _agentEndedMessage = null;
  }

  /// The current drop was a `duplicateIdentity` kick, or the agent ended the
  /// session for good, and no new join has started: automatic shortcuts (app
  /// resume) must not skip the backoff or undo the stop.
  bool get isBackingOff =>
      _agentEndedMessage != null ||
      _dropReason == DisconnectReason.duplicateIdentity;

  /// Pure read — safe to call several times for the same drop.
  LiveKitRejoinDecision decide(DateTime now) {
    if (_agentEndedMessage != null) {
      return const LiveKitRejoinDecision(
        LiveKitRejoinAction.agentEnded,
        Duration.zero,
      );
    }
    switch (_dropReason) {
      case DisconnectReason.duplicateIdentity:
        _prune(now);
        final kicks = _duplicateKicks.length;
        if (kicks > duplicateIdentityDelays.length) {
          return const LiveKitRejoinDecision(
            LiveKitRejoinAction.giveUp,
            Duration.zero,
          );
        }
        final index = kicks <= 0 ? 0 : kicks - 1;
        return LiveKitRejoinDecision(
          LiveKitRejoinAction.rejoin,
          duplicateIdentityDelays[index],
        );
      case DisconnectReason.roomDeleted:
      case DisconnectReason.participantRemoved:
      case DisconnectReason.serverShutdown:
        return const LiveKitRejoinDecision(
          LiveKitRejoinAction.rejoinWithFreshToken,
          freshTokenDelay,
        );
      case DisconnectReason.clientInitiated:
        return const LiveKitRejoinDecision(
          LiveKitRejoinAction.none,
          Duration.zero,
        );
      case null:
      case DisconnectReason.unknown:
      case DisconnectReason.stateMismatch:
      case DisconnectReason.joinFailure:
      case DisconnectReason.disconnected:
      case DisconnectReason.signalingConnectionFailure:
      case DisconnectReason.reconnectAttemptsExceeded:
      // Newer server reasons; older SDKs reported these as `unknown`.
      case DisconnectReason.migration:
      case DisconnectReason.signalClose:
      case DisconnectReason.roomClosed:
      case DisconnectReason.userUnavailable:
      case DisconnectReason.userRejected:
      case DisconnectReason.sipTrunkFailure:
      case DisconnectReason.connectionTimeout:
      case DisconnectReason.mediaFailure:
      case DisconnectReason.agentError:
        return const LiveKitRejoinDecision(
          LiveKitRejoinAction.rejoin,
          defaultDelay,
        );
    }
  }

  bool _connectTokenReused = false;

  /// The server deleted the room while we were still connecting to it: the
  /// previous agent closing the same-named room. The token never opened a room
  /// of its own, so its agent dispatch is unused and it can join again at once.
  /// True once until [noteConnected], so repeated drops get a fresh token.
  bool takeConnectTokenReuse() {
    if (_connectTokenReused) {
      return false;
    }
    _connectTokenReused = true;
    return true;
  }

  void noteConnected() {
    _connectTokenReused = false;
  }

  /// Manual disconnect: the next kick starts over with a full retry budget.
  /// Not called on give-up — kicks age out of [duplicateIdentityWindow], so a
  /// quick manual retry that is kicked again stops at once.
  void reset() {
    _duplicateKicks.clear();
    _dropReason = null;
    _agentEndedMessage = null;
  }

  void _prune(DateTime now) {
    _duplicateKicks.removeWhere(
      (at) => now.difference(at) > duplicateIdentityWindow,
    );
  }
}

/// Whether a join that claimed the join phase is still running,
/// so orphan recovery must leave it alone: it belongs to the current session
/// ([claimGen] == [currentGen]) and claimed less than [maxAge] ago. While it
/// fetches its token and prepares the room, the room is not connecting yet,
/// which otherwise looks like an abandoned join. Older than [maxAge] it is
/// treated as stuck.
bool isLiveJoinClaim({
  required bool joining,
  required int? claimGen,
  required int currentGen,
  required DateTime? claimedAt,
  required DateTime now,
  Duration maxAge = const Duration(seconds: 30),
}) {
  if (!joining || claimGen != currentGen || claimedAt == null) {
    return false;
  }
  return now.difference(claimedAt) < maxAge;
}
