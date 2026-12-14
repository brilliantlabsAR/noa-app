import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';

/// A note line waiting for GLiNEREL.
///
/// With a [messageId] the line itself is already on its way (sent at once
/// with `client_message_id` + `nlp_expected`); only its tags wait, and they go
/// in a `user_nlp` batch. Without one (written by an older build) the line
/// itself waits and goes out, tagged or not, when its turn comes.
@immutable
class LaterNoteLine {
  const LaterNoteLine({
    required this.text,
    required this.captureTimestamp,
    required this.queuedAt,
    required this.device,
    this.speaker,
    this.owner,
    this.messageId,
  });

  final String text;
  final DateTime captureTimestamp;

  /// When the line entered the queue (its wait and age limits count from it).
  final DateTime queuedAt;
  final String device;
  final String? speaker;

  /// The signed-in user the line was captured for. A line whose owner is not
  /// the current user is never sent (logout, account switch).
  final String? owner;

  /// The `client_message_id` the line was sent with; its tags name it.
  final String? messageId;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'text': text,
    'capture_ms': captureTimestamp.millisecondsSinceEpoch,
    'queued_ms': queuedAt.millisecondsSinceEpoch,
    'device': device,
    'speaker': ?speaker,
    'owner': ?owner,
    'message_id': ?messageId,
  };

  /// Null for a malformed entry (skipped, never fatal).
  static LaterNoteLine? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final text = raw['text'];
    final capture = raw['capture_ms'];
    final queued = raw['queued_ms'];
    final device = raw['device'];
    final speaker = raw['speaker'];
    final owner = raw['owner'];
    final messageId = raw['message_id'];
    if (text is! String ||
        text.isEmpty ||
        capture is! int ||
        queued is! int ||
        device is! String) {
      return null;
    }
    return LaterNoteLine(
      text: text,
      captureTimestamp: DateTime.fromMillisecondsSinceEpoch(capture),
      queuedAt: DateTime.fromMillisecondsSinceEpoch(queued),
      device: device,
      speaker: speaker is String ? speaker : null,
      owner: owner is String ? owner : null,
      messageId: messageId is String ? messageId : null,
    );
  }
}

/// Note lines waiting for Later-mode GLiNEREL, kept on disk so an app kill
/// loses none of them: a line is written before it is held and removed only
/// after LiveKit took it. A kill between those two steps sends that line
/// once more on the next start (the server keeps every line, so a rare
/// duplicate beats a lost one).
///
/// Past [maxLines] (~100 KB of JSON) the oldest lines are [overdue]: the
/// sender sends them at once without tags. Nothing is removed until LiveKit
/// took it, so words survive a room outage; only past [hardCap] (hours
/// offline) are the oldest dropped, so memory and the file stay bounded. Writes
/// go to a temp file then a rename, one at a time, so a kill mid-write leaves
/// the previous file whole.
class NoteNlpLaterQueue {
  NoteNlpLaterQueue({
    Future<Directory> Function()? directory,
    this.maxLines = 500,
    this.hardCap = 2000,
  }) : _directory = directory ?? getApplicationSupportDirectory;

  static const String fileName = 'glinerel_later_note_lines.json';

  static final _log = Logger('NoteNlpLaterQueue');

  final Future<Directory> Function() _directory;
  final int maxLines;

  /// Most lines ever held (~400 KB of JSON); the oldest past it are dropped.
  final int hardCap;

  /// Bumped by [clearAll] (logout): every live queue drops its lines, and a
  /// write still in flight for the old user is skipped.
  static int _generation = 0;

  /// Every queue's writes, in order: [clearAll] waits for the one in flight
  /// so a rename cannot bring the old user's file back after the delete.
  static Future<void> _writes = Future<void>.value();

  final List<LaterNoteLine> _lines = [];
  int _seenGeneration = _generation;
  Future<void>? _loading;

  /// Logout: deletes the held lines so the next user never sends them.
  static Future<void> clearAll({
    Future<Directory> Function()? directory,
  }) async {
    _generation += 1;
    await _writes;
    try {
      final dir = await (directory ?? getApplicationSupportDirectory)();
      for (final name in [fileName, '$fileName.tmp']) {
        final file = File('${dir.path}/$name');
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (e) {
      _log.warning('[NLP_LATER] clear failed: $e');
    }
  }

  void _sync() {
    if (_seenGeneration != _generation) {
      _seenGeneration = _generation;
      _lines.clear();
    }
  }

  int get length {
    _sync();
    return _lines.length;
  }

  bool get isEmpty => length == 0;

  /// More lines are held than [maxLines]: the oldest go without tags.
  bool get overdue => length > maxLines;

  /// The first [count] lines, oldest first.
  List<LaterNoteLine> peek(int count) {
    _sync();
    return List.unmodifiable(_lines.take(count));
  }

  /// Reads the file once (later calls wait for the same read).
  Future<void> load() => _loading ??= _read();

  Future<File> _file() async => File('${(await _directory()).path}/$fileName');

  Future<void> _read() async {
    final generation = _generation;
    try {
      final file = await _file();
      if (!await file.exists()) {
        return;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) {
        _log.warning('[NLP_LATER] queue file is not a list — starting empty');
        return;
      }
      if (generation != _generation) {
        return;
      }
      var skipped = 0;
      for (final raw in decoded) {
        final line = LaterNoteLine.fromJson(raw);
        if (line == null) {
          skipped += 1;
          continue;
        }
        _lines.add(line);
      }
      _log.info(
        '[NLP_LATER] loaded ${_lines.length} held note lines'
        '${skipped > 0 ? ' ($skipped malformed skipped)' : ''}',
      );
    } catch (e) {
      _log.warning('[NLP_LATER] queue read failed — starting empty: $e');
    }
  }

  /// Adds [line] and saves. False when the file could not be written: the
  /// line is taken back, so the caller sends it the normal way.
  Future<bool> add(LaterNoteLine line) async {
    await load();
    _sync();
    _lines.add(line);
    if (_lines.length > hardCap) {
      final dropped = _lines.length - hardCap;
      _lines.removeRange(0, dropped);
      _log.warning('[NLP_LATER] over $hardCap held lines — $dropped dropped');
    }
    if (await _save()) {
      return true;
    }
    // Still held → never sent: hand it back. Already sent → nothing to do.
    return !_lines.remove(line);
  }

  /// Removes [line] if it is still the oldest (it was sent) and saves. A
  /// queue cleared in between (logout) is left as it is.
  Future<void> removeSent(LaterNoteLine line) async {
    await load();
    _sync();
    if (_lines.isEmpty || !identical(_lines.first, line)) {
      return;
    }
    _lines.removeAt(0);
    await _save();
  }

  /// Removes the oldest [count] lines and saves.
  Future<void> removeFirst(int count) async {
    await load();
    _sync();
    if (count <= 0 || _lines.isEmpty) {
      return;
    }
    _lines.removeRange(0, count.clamp(0, _lines.length));
    await _save();
  }

  Future<bool> _save() {
    final generation = _generation;
    final snapshot = jsonEncode([for (final l in _lines) l.toJson()]);
    final next = _writes.then((_) => _write(snapshot, generation));
    _writes = next.then((_) {}, onError: (Object _) {});
    return next;
  }

  /// False only when the file could not be written.
  Future<bool> _write(String json, int generation) async {
    if (generation != _generation) {
      return true;
    }
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(json, flush: true);
      await temp.rename(file.path);
      return true;
    } catch (e) {
      _log.warning('[NLP_LATER] queue write failed: $e');
      return false;
    }
  }
}
