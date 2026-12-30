/// Port of web-client UtteranceAssembler (CLIENT_INTEGRATION.md §4).
/// Replace per `lk.segment_id` (full text), join segments while agent listening,
/// freeze on leave-listening or agent reply. UI only — hybrid EOT is `commit_turn`.
final class UtteranceAssembler {
  UtteranceAssembler({required this.onUpdate});

  final void Function(UtteranceSnapshot update) onUpdate;

  int _nextId = 1;
  _OpenUtterance? _current;
  _OpenUtterance? _lastCommitted;
  bool _agentListening = false;

  /// Last text of recently committed segments. Outlives [reset]: a provider
  /// may send a finished segment again when the agent's reply ends, after the
  /// UI has moved on to the next turn.
  final Map<String, String> _committedSegments = {};
  static const int _committedSegmentsMax = 16;

  /// Route a segment reader's text by [segId] only — no timers.
  void onUserSegment(String segId, String text, {bool isFinal = false}) {
    _OpenUtterance target;
    final last = _lastCommitted;
    if (last != null && last.segs.containsKey(segId)) {
      target = last;
    } else if (_committedSegments[segId] == text) {
      return;
    } else if (_current != null) {
      target = _current!;
    } else {
      target = _current = _newUtterance();
    }
    if (!target.segs.containsKey(segId)) {
      final prior = _text(target);
      if (prior.isNotEmpty && text.trim().isNotEmpty) {
        if (!_segmentContinuesUtterance(prior, text.trim())) {
          target.order.clear();
          target.segs.clear();
        }
      }
      target.order.add(segId);
    }
    target.segs[segId] = (text: text, isFinal: isFinal);
    if (identical(target, last)) {
      _rememberCommitted(target);
    }
    _emit(target, committed: !identical(target, _current));
  }

  /// Rule 3(a): leaving `listening` freezes the open utterance.
  void onAgentStateChanged(String? state) {
    final wasListening = _agentListening;
    _agentListening = state == 'listening';
    if (wasListening && !_agentListening) {
      _commitCurrent();
    }
  }

  /// Rule 3(b): agent reply stream / text-mode `lk.chat` opening.
  void onAgentTurnStarted() {
    _commitCurrent();
  }

  void reset() {
    _current = null;
    _lastCommitted = null;
    _agentListening = false;
  }

  /// Drop open utterance; keep lastCommitted for late segment readers.
  void clearCurrent() {
    _current = null;
  }

  /// Hybrid `commit_turn` seal (agent may stay listening/unknown).
  void onUserTurnCommitted() {
    final cur = _current;
    if (cur != null) {
      _rememberCommitted(cur);
      _lastCommitted = cur;
      _current = null;
      _emit(_lastCommitted!, committed: true);
    }
    _lastCommitted = null;
  }

  _OpenUtterance _newUtterance() => _OpenUtterance(id: _nextId++);

  String _text(_OpenUtterance u) {
    if (u.order.isEmpty) {
      return '';
    }
    return u.order
        .map((id) => u.segs[id]?.text ?? '')
        .where((t) => t.trim().isNotEmpty)
        .join(' ')
        .trim();
  }

  void _emit(_OpenUtterance u, {required bool committed}) {
    onUpdate(UtteranceSnapshot(id: u.id, text: _text(u), committed: committed));
  }

  void _commitCurrent() {
    final cur = _current;
    if (cur == null) {
      return;
    }
    _rememberCommitted(cur);
    _lastCommitted = cur;
    _current = null;
    _emit(_lastCommitted!, committed: true);
  }

  void _rememberCommitted(_OpenUtterance u) {
    u.segs.forEach((id, seg) {
      _committedSegments.remove(id);
      _committedSegments[id] = seg.text;
    });
    while (_committedSegments.length > _committedSegmentsMax) {
      _committedSegments.remove(_committedSegments.keys.first);
    }
  }

  bool _segmentContinuesUtterance(String prior, String next) {
    final a = prior.trim();
    final b = next.trim();
    if (b.isEmpty) {
      return true;
    }
    if (a.isEmpty) {
      return true;
    }
    final aLower = a.toLowerCase();
    final bLower = b.toLowerCase();
    if (bLower.startsWith(aLower) || aLower.startsWith(bLower)) {
      return true;
    }
    if (_leadingWordOverlap(a, b) >= 2) {
      return false;
    }
    if (_trailingLeadingWordOverlap(a, b) > 0) {
      return true;
    }
    final priorWords = a
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final nextWords = b
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (priorWords.length >= 2 &&
        nextWords.length >= 2 &&
        _leadingWordOverlap(a, b) == 0) {
      return false;
    }
    return true;
  }

  int _leadingWordOverlap(String a, String b) {
    final aWords = a.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final bWords = b.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (aWords.isEmpty || bWords.isEmpty) {
      return 0;
    }
    final max = aWords.length < bWords.length ? aWords.length : bWords.length;
    var n = 0;
    for (; n < max; n++) {
      if (aWords[n].toLowerCase() != bWords[n].toLowerCase()) {
        break;
      }
    }
    return n;
  }

  int _trailingLeadingWordOverlap(String a, String b) {
    final aWords = a.split(RegExp(r'\s+'));
    final bWords = b.split(RegExp(r'\s+'));
    if (aWords.isEmpty || bWords.isEmpty) {
      return 0;
    }
    final max = aWords.length < bWords.length ? aWords.length : bWords.length;
    for (var n = max; n >= 1; n--) {
      if (n == 1 && bWords.first.length < 5) {
        continue;
      }
      final aTail = aWords.sublist(aWords.length - n).join(' ').toLowerCase();
      final bHead = bWords.sublist(0, n).join(' ').toLowerCase();
      if (aTail == bHead) {
        return n;
      }
    }
    return 0;
  }
}

/// One assembled user utterance for UI (live or frozen).
final class UtteranceSnapshot {
  const UtteranceSnapshot({
    required this.id,
    required this.text,
    required this.committed,
  });

  final int id;
  final String text;
  final bool committed;
}

final class _OpenUtterance {
  _OpenUtterance({required this.id});

  final int id;
  final List<String> order = [];
  final Map<String, ({String text, bool isFinal})> segs = {};
}
