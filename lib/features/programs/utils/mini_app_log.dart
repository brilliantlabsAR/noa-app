import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/log_payload_sanitize.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';

/// Concise, filterable logs for mini-app lifecycle.
///
/// Filter console output with logger name **`MiniApp`**.
abstract final class MiniAppLog {
  static final Logger _log = Logger('MiniApp');
  static _RunStats? _activeRun;

  // ── Fetch / sync ───────────────────────────────────────────────────────────

  static void get(String programId, {int? nodes, String? source}) {
    _info(
      'GET prog=${_short(programId)}'
      '${nodes != null ? ' nodes=$nodes' : ''}'
      '${source != null ? ' src=$source' : ''}',
    );
  }

  static void getFail(String programId, Object error) {
    _warn('GET fail prog=${_short(programId)} err=${_clip(error)}');
  }

  // ── Execution ──────────────────────────────────────────────────────────────

  static void runStart(
    String programId, {
    required int nodes,
    String mode = 'full',
    String? targetNode,
  }) {
    _activeRun = _RunStats(total: nodes);
    _info(
      'RUN prog=${_short(programId)} nodes=$nodes mode=$mode'
      '${targetNode != null ? ' target=${_short(targetNode)}' : ''}',
    );
  }

  /// Node order when user taps Run (after auto-wire + validation).
  static void runPlan({
    required String programId,
    required List<String> steps,
  }) {
    if (steps.isEmpty) {
      return;
    }
    _info(
      'PLAN prog=${_short(programId)} '
      '${steps.length} steps: ${steps.join(' → ')}',
    );
  }

  static void runStop(String programId, {String reason = 'user'}) {
    _info('STOP prog=${_short(programId)} reason=$reason');
  }

  /// End-of-run tally: total nodes vs how many succeeded / failed / skipped.
  static void runSummary(
    String programId, {
    int? ms,
    String reason = 'complete',
  }) {
    final stats = _activeRun;
    _activeRun = null;
    if (stats == null) {
      _info(
        'SUMMARY prog=${_short(programId)}'
        '${ms != null ? ' ${ms}ms' : ''} $reason',
      );
      return;
    }

    final ran = stats.ok + stats.warn + stats.fail;
    final pending = stats.total - ran;
    final worked = stats.ok + stats.warn;

    _info(
      'SUMMARY prog=${_short(programId)} '
      'total=${stats.total} worked=$worked ok=${stats.ok}'
      '${stats.warn > 0 ? ' warn=${stats.warn}' : ''}'
      '${stats.fail > 0 ? ' fail=${stats.fail}' : ''}'
      '${pending > 0 ? ' pending=$pending' : ''}'
      '${ms != null ? ' ${ms}ms' : ''} $reason',
    );
  }

  static void runFail(String programId, {String? nodeId, Object? error}) {
    _warn(
      'FAIL prog=${_short(programId)}'
      '${nodeId != null ? ' node=${_short(nodeId)}' : ''}'
      '${error != null ? ' err=${_clip(error)}' : ''}',
    );
  }

  // ── Nodes ──────────────────────────────────────────────────────────────────

  static void nodeStart({
    required int index,
    required int total,
    required String type,
    required String nodeId,
  }) {
    _info('NODE ${index + 1}/$total $type id=${_short(nodeId)} start');
  }

  /// Resolved upstream slots before a node executes (no payloads).
  static void nodeInputs({
    required int index,
    required int total,
    required String type,
    required String nodeId,
    required Map<String, String> slots,
  }) {
    if (slots.isEmpty) {
      _info('IN ${index + 1}/$total $type id=${_short(nodeId)} slots=none');
      return;
    }
    final parts = slots.entries.map((e) => '${e.key}=${e.value}').join(' ');
    _info('IN ${index + 1}/$total $type id=${_short(nodeId)} $parts');
  }

  static void nodeResult({
    required int index,
    required int total,
    required String type,
    required String nodeId,
    required dynamic result,
    int? ms,
  }) {
    _recordResult(result);
    _info(
      'NODE ${index + 1}/$total $type id=${_short(nodeId)} '
      '${summarizeResult(result)}'
      '${ms != null ? ' ${ms}ms' : ''}',
    );
    dump('NODE ${index + 1}/$total $type id=${_short(nodeId)} output', result);
  }

  static void nodeFail({
    required int index,
    required int total,
    required String type,
    required String nodeId,
    required Object error,
  }) {
    _activeRun?.fail++;
    _warn(
      'NODE ${index + 1}/$total $type id=${_short(nodeId)} '
      'err=${_clip(error)}',
    );
  }

  static void nodeSkipped({
    required int index,
    required int total,
    required String nodeId,
    String reason = 'missing',
  }) {
    _activeRun?.fail++;
    _warn('NODE ${index + 1}/$total skip id=${_short(nodeId)} reason=$reason');
  }

  // ── Media resolution ────────────────────────────────────────────────────────

  /// Whether a node resolved its image / audio inputs (and why not).
  static void resolve({
    required String nodeId,
    required String type,
    bool? image,
    bool? audio,
    String? note,
  }) {
    final parts = <String>[
      if (image != null) 'img=$image',
      if (audio != null) 'audio=$audio',
      if (note != null && note.isNotEmpty) note,
    ];
    _info('RESOLVE $type id=${_short(nodeId)} ${parts.join(' ')}'.trim());
  }

  /// Generic info line emitted under the `MiniApp` logger (filterable).
  static void note(String message) => _info(message);

  /// Generic warning line emitted under the `MiniApp` logger (filterable).
  static void warn(String message) => _warn(message);

  /// Full structural dump of a value (every key + value) under `MiniApp`.
  ///
  /// Binary payloads and very long strings are clipped so the console stays
  /// readable, but **all keys and short values are shown verbatim** so you can
  /// confirm exactly what a node / backend produced.
  ///
  /// Debug-only: this is verbose and runs per node output, so it is suppressed
  /// in release builds. The concise lifecycle lines (NODE/IN/RESOLVE/SUMMARY)
  /// remain in all builds.
  static void dump(String tag, dynamic value) {
    if (!kDebugMode) {
      return;
    }
    String body;
    try {
      body = const JsonEncoder.withIndent('  ')
          .convert(LogPayloadSanitizer.sanitize(value));
    } on Object {
      body = LogPayloadSanitizer.sanitize(value).toString();
    }
    _info('DUMP $tag\n$body');
  }

  static void _info(String message) => _log.info(message);

  static void _warn(String message) => _log.warning(message);

  static void buildQueued({required String jobId, String? programId}) {
    _info(
      'BUILD queued job=$jobId'
      '${programId != null ? ' prog=${_short(programId)}' : ''}',
    );
  }

  static void buildStatus({
    required String jobId,
    required String status,
    String? programId,
  }) {
    _info(
      'BUILD job=$jobId status=$status'
      '${programId != null ? ' prog=${_short(programId)}' : ''}',
    );
  }

  static void fcm({
    required String source,
    String? jobId,
    String? status,
    String? programId,
  }) {
    _info(
      'FCM src=$source'
      '${jobId != null ? ' job=$jobId' : ''}'
      '${status != null ? ' status=$status' : ''}'
      '${programId != null ? ' prog=${_short(programId)}' : ''}',
    );
  }

  static void reviewStatus({
    required String programId,
    required String status,
  }) {
    _info('REVIEW prog=${_short(programId)} status=$status');
  }

  // ── LiveKit tools ──────────────────────────────────────────────────────────

  static void tool(String name, {String? detail}) {
    _info('TOOL $name${detail != null ? ' $detail' : ''}');
  }

  static void toolFail(String name, Object error) {
    _warn('TOOL $name err=${_clip(error)}');
  }

  // ── Result summary ─────────────────────────────────────────────────────────

  /// One-line summary of a resolved slot / template value (no payloads).
  static String summarizeSlot(dynamic value) {
    if (value == null) {
      return 'null';
    }
    if (value is Uint8List) {
      return 'bytes=${_bytes(value)}';
    }
    if (value is List && value.isNotEmpty && value.first is int) {
      return 'bytes=${value.length}';
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        return 'empty';
      }
      if (trimmed.startsWith('__wired_') || trimmed.startsWith('__implicit_')) {
        return 'wire=${_short(trimmed)}';
      }
      if (trimmed.startsWith('{{')) {
        return 'tpl=${_clip(trimmed, max: 32)}';
      }
      return 'text=${trimmed.length}c';
    }
    if (value is Map) {
      final image = NodeResultMedia.extractImageBytes(value);
      if (image != null) {
        return 'image=${_bytes(image)}';
      }
      final audio = NodeResultMedia.extractAudioBytes(value);
      if (audio != null) {
        return 'audio=${_bytes(audio)}';
      }
      final text = NodeResultMedia.extractDisplayText(value);
      if (text.isNotEmpty) {
        return 'text=${text.length}c';
      }
      final keys = value.keys
          .map((k) => k.toString())
          .where((k) => !k.startsWith('_'))
          .take(3)
          .join(',');
      return keys.isEmpty ? 'map' : 'map:$keys';
    }
    return value.runtimeType.toString();
  }

  /// One-line summary of a node execution result (no payloads).
  static String summarizeResult(dynamic result) {
    if (result == null) {
      return 'ok empty';
    }
    if (result is Map) {
      final map = result;
      if (map['success'] == false ||
          map.containsKey('error') && map['error'] != null) {
        return 'err=${_clip(map['error'] ?? map['message'] ?? 'failed')}';
      }
      final text = NodeResultMedia.extractDisplayText(map);
      if (text.isNotEmpty) {
        return 'ok text=${text.length}c';
      }
      final image = NodeResultMedia.extractImageBytes(map);
      if (image != null) {
        return 'ok image=${_bytes(image)}';
      }
      final audio = NodeResultMedia.extractAudioBytes(map);
      if (audio != null) {
        return 'ok audio=${_bytes(audio)}';
      }
      final keys = map.keys
          .map((k) => k.toString())
          .where((k) => !k.startsWith('_') && k != 'raw')
          .take(3)
          .join(',');
      return keys.isEmpty ? 'ok' : 'ok keys=$keys';
    }
    if (result is String) {
      return result.isEmpty ? 'ok empty' : 'ok text=${result.length}c';
    }
    if (result is List) {
      return 'ok list=${result.length}';
    }
    if (result is Uint8List) {
      return 'ok bytes=${_bytes(result)}';
    }
    return 'ok ${result.runtimeType}';
  }

  static void _recordResult(dynamic result) {
    switch (_classifyResult(result)) {
      case _NodeOutcome.ok:
        _activeRun?.ok++;
      case _NodeOutcome.warn:
        _activeRun?.warn++;
      case _NodeOutcome.fail:
        _activeRun?.fail++;
    }
  }

  static _NodeOutcome _classifyResult(dynamic result) {
    if (result is Map) {
      final status = result['status']?.toString().toLowerCase();
      if (status == 'warning' || status == 'skipped' || status == 'skip') {
        return _NodeOutcome.warn;
      }
      if (result['success'] == false ||
          (result.containsKey('error') && result['error'] != null)) {
        return _NodeOutcome.fail;
      }
    }
    if (summarizeResult(result).startsWith('err=')) {
      return _NodeOutcome.fail;
    }
    return _NodeOutcome.ok;
  }

  static String _short(String id) {
    final trimmed = id.trim();
    if (trimmed.length <= 8) {
      return trimmed;
    }
    return trimmed.substring(trimmed.length - 8);
  }

  static String _clip(Object? value, {int max = 48}) {
    final text = (value ?? '').toString().replaceAll('\n', ' ').trim();
    if (text.length <= max) {
      return text;
    }
    return '${text.substring(0, max)}…';
  }

  static String _bytes(Uint8List bytes) {
    final n = bytes.length;
    if (n >= 1024 * 1024) {
      return '${(n / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
    if (n >= 1024) {
      return '${(n / 1024).toStringAsFixed(1)}KB';
    }
    return '${n}B';
  }
}

enum _NodeOutcome { ok, warn, fail }

final class _RunStats {
  _RunStats({required this.total});

  final int total;
  int ok = 0;
  int warn = 0;
  int fail = 0;
}
