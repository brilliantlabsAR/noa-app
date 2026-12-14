/// FIFO queue of captions awaiting Embedding Gemma at true idle.
///
/// When [holdsCaption] is true the caption has NOT been published yet — it
/// goes out once, together with its embedding, as a single
/// `user_image_caption` record (or without the embedding if embedding fails).
/// Each entry keeps the original `capture_timestamp_ms` and VLM timing.
class PendingCaptionEmbed {
  const PendingCaptionEmbed({
    required this.caption,
    required this.captureTimestamp,
    required this.deviceLabel,
    this.holdsCaption = false,
    this.totalMs,
    this.inferMs,
    this.ttftSeconds,
    this.tokensPerSecond,
  });

  final String caption;
  final bool holdsCaption;
  final DateTime captureTimestamp;
  final String deviceLabel;
  final int? totalMs;
  final int? inferMs;
  final double? ttftSeconds;
  final double? tokensPerSecond;
}

/// Once-only guard per `capture_timestamp_ms`: Narrative inserts a new row
/// per message (no dedupe), so a capture must never be published twice.
/// Claimed BEFORE the send, so a send that throws is never retried.
class CaptionPublishLedger {
  CaptionPublishLedger({this.maxEntries = 256});

  final int maxEntries;
  final Set<int> _claimed = <int>{};

  /// Returns true the first time [captureTimestamp] is claimed, false after.
  bool claim(DateTime captureTimestamp) {
    final added = _claimed.add(captureTimestamp.millisecondsSinceEpoch);
    if (added && _claimed.length > maxEntries) {
      _claimed.remove(_claimed.first);
    }
    return added;
  }
}

/// Bounded FIFO — oldest entries drop first when the cap is exceeded.
class PendingCaptionEmbedQueue {
  PendingCaptionEmbedQueue({this.maxEntries = 32});

  final int maxEntries;
  final List<PendingCaptionEmbed> _entries = [];

  int get length => _entries.length;
  bool get isEmpty => _entries.isEmpty;
  bool get isNotEmpty => _entries.isNotEmpty;

  /// Adds [entry]; returns the oldest entries evicted to stay within
  /// [maxEntries] (callers must publish any held captions among them).
  List<PendingCaptionEmbed> add(PendingCaptionEmbed entry) {
    _entries.add(entry);
    final dropped = <PendingCaptionEmbed>[];
    while (_entries.length > maxEntries) {
      dropped.add(_entries.removeAt(0));
    }
    return dropped;
  }

  /// Removes and returns every entry, oldest first.
  List<PendingCaptionEmbed> takeAll() {
    final all = List<PendingCaptionEmbed>.of(_entries);
    _entries.clear();
    return all;
  }

  /// Removes and returns the oldest entry, or null when empty.
  PendingCaptionEmbed? takeOldest() {
    if (_entries.isEmpty) {
      return null;
    }
    return _entries.removeAt(0);
  }

  /// Puts a taken entry back at the front (voice preempted the embed —
  /// retry it first at the next idle window). No cap check needed: this only
  /// restores the slot freed by the matching [takeOldest].
  void requeueFront(PendingCaptionEmbed entry) {
    _entries.insert(0, entry);
  }

  void clear() => _entries.clear();
}
