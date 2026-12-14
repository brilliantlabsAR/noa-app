import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Soft latency-mask label for chat thinking row + voice status.
///
/// Sources (priority: tool label > awaiting-reply thinking):
/// - `noa.event` `tool_activity` (e.g. Searching… / Checking memory…)
/// - `lk.agent.state=thinking` via [reportAwaitingReply]
///
/// Cleared when agent reply text / speaking starts, or on conversation end.
final agentToolActivityProvider = NotifierProvider<AgentToolActivity, String?>(
  AgentToolActivity.new,
);

class AgentToolActivity extends Notifier<String?> {
  Timer? _clearTimer;
  bool _awaitingReply = false;
  String? _toolLabel;

  /// Fallback only — agents usually emit tool_activity at start, not end.
  static const _safetyClearDelay = Duration(seconds: 12);

  static const awaitingReplyLabel = 'Noa is thinking…';

  @override
  String? build() {
    ref.onDispose(() {
      _clearTimer?.cancel();
    });
    return null;
  }

  /// Soft thinking row while waiting on the agent (before tools / text).
  void reportAwaitingReply() {
    _awaitingReply = true;
    _publish();
  }

  /// Updates the soft status from a `tool_activity` payload.
  void reportFromEvent(Map<dynamic, dynamic> decoded) {
    final status = _stringField(decoded, const [
      'status',
      'state',
      'phase',
    ])?.toLowerCase();
    final tool = _stringField(decoded, const [
      'tool',
      'name',
      'activity',
      'tool_name',
    ]);

    final ended =
        status == 'completed' ||
        status == 'complete' ||
        status == 'done' ||
        status == 'end' ||
        status == 'ended' ||
        status == 'finished' ||
        status == 'success';

    if (ended) {
      // Drop tool label only — keep awaiting-reply thinking if still waiting.
      _toolLabel = null;
      _clearTimer?.cancel();
      _clearTimer = null;
      _publish();
      return;
    }

    final label = _labelForTool(tool);
    if (label == null) {
      return;
    }
    // Always assign so Riverpod notifies even if the label string is unchanged
    // (coalesced "Searching…" while another search starts).
    _toolLabel = label;
    _scheduleClear(_safetyClearDelay);
    _publish();
  }

  /// Drop the latency mask immediately (agent reply / speaking started).
  void clear() {
    _clearTimer?.cancel();
    _clearTimer = null;
    _awaitingReply = false;
    _toolLabel = null;
    if (state != null) {
      state = null;
    }
  }

  void _publish() {
    final next = _toolLabel ?? (_awaitingReply ? awaitingReplyLabel : null);
    if (state != next) {
      state = next;
    }
  }

  void _scheduleClear(Duration delay) {
    _clearTimer?.cancel();
    _clearTimer = Timer(delay, () {
      // Tool label timed out — fall back to thinking if still awaiting.
      _toolLabel = null;
      _publish();
    });
  }

  static String? _stringField(Map<dynamic, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
  }

  static String? _labelForTool(String? tool) {
    if (tool == null || tool.isEmpty) {
      return 'Working…';
    }
    final normalized = tool.toLowerCase().replaceAll('_', ' ').trim();
    // Memory before search so search_memory → Checking memory…
    if (normalized.contains('memory') || normalized.contains('recall')) {
      return 'Checking memory…';
    }
    if (normalized.contains('search') || normalized.contains('graph')) {
      return 'Searching…';
    }
    if (normalized.contains('photo') || normalized.contains('image')) {
      return 'Looking…';
    }
    if (normalized.contains('web')) {
      return 'Searching…';
    }
    final pretty = normalized[0].toUpperCase() + normalized.substring(1);
    return '$pretty…';
  }
}
