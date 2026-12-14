/// Categories of a local `update.users.list` reply that turned out stale.
class LocalStaleCategories {
  const LocalStaleCategories({required this.npcs, required this.humans});

  static const none = LocalStaleCategories(npcs: false, humans: false);

  final bool npcs;
  final bool humans;

  bool get any => npcs || humans;
}

/// Tracks which categories (NPCs / nearby humans) one local list request has
/// delivered so far.
///
/// The server answers a request with separate NPC and human frames (order not
/// guaranteed) and an empty frame carries no category marker, so a category
/// the request never delivered can only be declared stale once the reply is
/// complete — after [expectedFrames] frames. A reply cut short by the response
/// window proves nothing: a frame can be lost (e.g. sent before the socket
/// authenticated), so a timeout never marks anything stale.
class LocalPlacementsFrameTracker {
  static const int expectedFrames = 2;

  String? _requestId;
  int _frames = 0;
  bool _seenNpcs = false;
  bool _seenHumans = false;
  bool _finalized = false;

  bool get isComplete => _finalized;

  void begin(String requestId) {
    _requestId = requestId;
    _frames = 0;
    _seenNpcs = false;
    _seenHumans = false;
    _finalized = false;
  }

  /// Records one frame. Returns the categories now known stale, or
  /// [LocalStaleCategories.none] while the reply is incomplete or the frame
  /// belongs to another request (location-push echoes carry no id).
  LocalStaleCategories record(
    String? requestId, {
    required int npcCount,
    required int humanCount,
  }) {
    if (!_tracks(requestId)) {
      return LocalStaleCategories.none;
    }
    _frames += 1;
    if (npcCount > 0) {
      _seenNpcs = true;
    }
    if (humanCount > 0) {
      _seenHumans = true;
    }
    if (_frames < expectedFrames) {
      return LocalStaleCategories.none;
    }
    return _finalize();
  }

  /// Closes the reply window (response timeout) so late frames are ignored.
  /// Returns true when the reply was incomplete — the caller should ask again
  /// rather than drop rows. Never marks a category stale.
  bool finalize(String requestId) {
    if (!_tracks(requestId)) {
      return false;
    }
    _finalized = true;
    return true;
  }

  bool _tracks(String? requestId) {
    return requestId != null &&
        requestId.isNotEmpty &&
        requestId == _requestId &&
        !_finalized;
  }

  LocalStaleCategories _finalize() {
    _finalized = true;
    return LocalStaleCategories(npcs: !_seenNpcs, humans: !_seenHumans);
  }
}
