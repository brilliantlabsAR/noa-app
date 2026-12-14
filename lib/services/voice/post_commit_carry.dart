import 'dart:math' as math;
import 'dart:typed_data';

/// Mic audio heard after a full on-device turn is sealed, while Whisper is
/// still decoding it — STT accumulation is stopped for that window.
///
/// Ported from TheStage AppleSDK voice_assistant `AudioPipeline` carry-over
/// (2026-09-14): without it, whatever the user says during the decode is lost
/// and the next transcript starts mid-sentence. Noa's own pre-roll is the 2 s
/// VAS `_recentAudio` ring, which a long decode outlasts.
///
/// Fed from the same chunk stream as that ring, so both end at the newest
/// sample. [takeOlderThan] returns only the part the ring does not already
/// hold, starting at the first voiced frame minus [preRollSamples] — silence
/// is never prepended (Whisper hallucinates on it) and nothing is duplicated.
///
/// Storage is a fixed ring: once full, each chunk overwrites the oldest audio
/// in O(chunk) instead of shifting the whole buffer.
class PostCommitCarry {
  PostCommitCarry({
    this.maxSamples = 80000,
    this.maxAgeSamples = 160000,
    this.maxAge = const Duration(seconds: 10),
    this.preRollSamples = 8000,
    this.maxFrozenAgeSamples = 96000,
    this.maxFrozenAge = const Duration(seconds: 6),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       assert(maxSamples > 0);

  /// 5 s ceiling at 16 kHz; the oldest audio is overwritten first.
  final int maxSamples;

  /// Voice older than this many fed samples (10 s) is too stale to join the
  /// next turn.
  final int maxAgeSamples;

  /// Wall-clock twin of [maxAgeSamples]: samples stop flowing while VAS is
  /// inactive, so sample counting alone cannot see a session gap.
  final Duration maxAge;

  /// A frozen carry older than this many fed samples (6 s) is not joined to a
  /// barge-in: the user has moved on from the sealed thought.
  final int maxFrozenAgeSamples;

  /// Wall-clock twin of [maxFrozenAgeSamples].
  final Duration maxFrozenAge;

  final DateTime Function() _now;
  DateTime? _lastVoiceAt;

  /// Set by [freeze]: collection stopped when agent audio took the mic.
  DateTime? _frozenAt;

  /// Samples fed since [freeze]; aligns frozen audio with the caller's seed.
  int _samplesSinceFreeze = 0;

  /// Kept before the first voiced frame; also absorbs VAD queue lag.
  final int preRollSamples;

  /// Allocated on the first [start] and reused for every later window.
  Float64List? _ring;

  /// Ring index of the oldest held sample.
  int _start = 0;
  int _length = 0;

  bool _active = false;

  /// Logical index (0 = oldest held sample) where kept audio begins.
  int? _firstVoicedIndex;
  int _samplesSinceVoice = 0;

  bool get isActive => _active;

  /// Holding voiced audio from before agent audio started (see [freeze]).
  bool get isFrozen => _frozenAt != null;

  int get length => _length;

  /// Begin collecting: the turn is sealed and Whisper is about to decode.
  void start() {
    _ring ??= Float64List(maxSamples);
    _reset();
    _active = true;
  }

  /// Stop and drop everything (agent audio owns the mic, or consumed).
  void clear() {
    _reset();
    _active = false;
  }

  void _reset() {
    _start = 0;
    _length = 0;
    _firstVoicedIndex = null;
    _samplesSinceVoice = 0;
    _lastVoiceAt = null;
    _frozenAt = null;
    _samplesSinceFreeze = 0;
  }

  /// Agent audio owns the mic: stop collecting (bleed) but keep the voiced
  /// audio heard so far for a barge-in right after COMMIT
  /// ([takeFrozenVoiced]). Nothing voiced → dropped. No-op unless collecting.
  void freeze() {
    if (!_active) {
      return;
    }
    _active = false;
    if (_firstVoicedIndex == null) {
      _reset();
      return;
    }
    _frozenAt = _now();
    _samplesSinceFreeze = 0;
  }

  /// Feed every mic chunk. Stored while collecting; while frozen only counted
  /// so ages and seed alignment stay exact.
  void add(List<double> samples) {
    if (samples.isEmpty) {
      return;
    }
    if (_frozenAt != null) {
      _samplesSinceFreeze += samples.length;
      _samplesSinceVoice += samples.length;
      return;
    }
    final ring = _ring;
    if (!_active || ring == null) {
      return;
    }
    if (_firstVoicedIndex != null) {
      _samplesSinceVoice += samples.length;
    }
    var dropped = 0;
    for (final sample in samples) {
      if (_length < maxSamples) {
        ring[(_start + _length) % maxSamples] = sample;
        _length++;
      } else {
        ring[_start] = sample;
        _start = (_start + 1) % maxSamples;
        dropped++;
      }
    }
    final first = _firstVoicedIndex;
    if (dropped > 0 && first != null) {
      _firstVoicedIndex = math.max(0, first - dropped);
    }
  }

  /// A voiced VAD frame was processed while collecting.
  void markVoiced() {
    if (!_active) {
      return;
    }
    _firstVoicedIndex ??= math.max(0, _length - preRollSamples);
    _samplesSinceVoice = 0;
    _lastVoiceAt = _now();
  }

  /// Carry audio older than the newest [recentSamples] (the caller's own
  /// pre-roll), from first voice. Empty when nothing was said, the voice is
  /// stale, or the pre-roll already covers it. Always clears.
  List<double> takeOlderThan(int recentSamples) {
    final ring = _ring;
    final first = _firstVoicedIndex;
    final lastVoiceAt = _lastVoiceAt;
    final end = _length - recentSamples;
    final usable =
        _active &&
        ring != null &&
        first != null &&
        lastVoiceAt != null &&
        _samplesSinceVoice <= maxAgeSamples &&
        _now().difference(lastVoiceAt) <= maxAge &&
        end > first;
    final out = usable ? _copyRange(ring, first, end) : const <double>[];
    clear();
    return out;
  }

  /// Frozen voiced audio (first voice minus pre-roll → agent audio start),
  /// minus any tail the caller's seed — the newest [recentSamples] fed —
  /// already covers. Empty unless frozen, fresh ([maxFrozenAge]) and voice
  /// not stale ([maxAge]). Always clears.
  List<double> takeFrozenVoiced(int recentSamples) {
    final ring = _ring;
    final first = _firstVoicedIndex;
    final lastVoiceAt = _lastVoiceAt;
    final frozenAt = _frozenAt;
    final now = _now();
    final overlap = math.max(0, recentSamples - _samplesSinceFreeze);
    final end = _length - overlap;
    final usable =
        frozenAt != null &&
        ring != null &&
        first != null &&
        lastVoiceAt != null &&
        _samplesSinceVoice <= maxAgeSamples &&
        now.difference(lastVoiceAt) <= maxAge &&
        _samplesSinceFreeze <= maxFrozenAgeSamples &&
        now.difference(frozenAt) <= maxFrozenAge &&
        end > first;
    final out = usable ? _copyRange(ring, first, end) : const <double>[];
    clear();
    return out;
  }

  List<double> _copyRange(Float64List ring, int first, int end) {
    final copy = Float64List(end - first);
    for (var i = 0; i < copy.length; i++) {
      copy[i] = ring[(_start + first + i) % maxSamples];
    }
    return copy;
  }
}
