import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/notes/note_nlp_later_queue.dart';
import 'package:noa/services/voice/notes/note_nlp_later_sender.dart';

LaterNoteLine _line(String text, DateTime queuedAt) => LaterNoteLine(
  text: text,
  captureTimestamp: queuedAt,
  queuedAt: queuedAt,
  device: 'halo',
  speaker: 'user',
  owner: 'user-a',
);

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nlp_later_test');
  });

  tearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  NoteNlpLaterQueue queue({int maxLines = 500}) =>
      NoteNlpLaterQueue(directory: () async => dir, maxLines: maxLines);

  group('NoteNlpLaterQueue', () {
    test('lines survive a new instance (app killed and restarted)', () async {
      final t = DateTime(2026, 12, 1, 10);
      final first = queue();
      await first.add(_line('one', t));
      await first.add(_line('two', t));
      final second = queue();
      await second.load();
      expect(second.length, 2);
      expect(second.peek(1).single.text, 'one');
      expect(second.peek(2).last.speaker, 'user');
    });

    test('removeFirst persists; empty file reloads empty', () async {
      final t = DateTime(2026, 12, 1, 10);
      final q = queue();
      await q.add(_line('one', t));
      await q.add(_line('two', t));
      await q.removeFirst(1);
      final reloaded = queue();
      await reloaded.load();
      expect(reloaded.peek(5).map((l) => l.text), ['two']);
      await reloaded.removeFirst(5);
      final empty = queue();
      await empty.load();
      expect(empty.isEmpty, isTrue);
    });

    test('corrupt or malformed file never throws', () async {
      await File('${dir.path}/${NoteNlpLaterQueue.fileName}')
          .writeAsString('{not json');
      final q = queue();
      await q.load();
      expect(q.isEmpty, isTrue);
      await File('${dir.path}/${NoteNlpLaterQueue.fileName}').writeAsString(
        '[{"text":""},{"text":"ok","capture_ms":1,"queued_ms":1,'
        '"device":"phone"},3]',
      );
      final mixed = queue();
      await mixed.load();
      expect(mixed.length, 1);
      expect(mixed.peek(1).single.speaker, isNull);
    });

    test('logout clearAll empties live queues and the file', () async {
      final t = DateTime(2026, 12, 1, 10);
      final live = queue();
      await live.add(_line('user A line', t));
      final held = live.peek(1).single;
      await NoteNlpLaterQueue.clearAll(directory: () async => dir);
      expect(live.isEmpty, isTrue);
      // A send that finishes after the clear removes nothing new.
      await live.removeSent(held);
      expect(live.isEmpty, isTrue);
      final fresh = queue();
      await fresh.load();
      expect(fresh.isEmpty, isTrue);
      await live.add(_line('user B line', t));
      expect(live.peek(1).single.text, 'user B line');
    });

    test('overdue past the cap, nothing removed', () async {
      final t = DateTime(2026, 12, 1, 10);
      final q = queue(maxLines: 2);
      await q.add(_line('a', t));
      await q.add(_line('b', t));
      expect(q.overdue, isFalse);
      await q.add(_line('c', t));
      expect(q.overdue, isTrue);
      expect(q.length, 3);
    });

    test('past the hard cap the oldest are dropped', () async {
      final t = DateTime(2026, 12, 1, 10);
      final q = NoteNlpLaterQueue(directory: () async => dir, hardCap: 2);
      await q.add(_line('a', t));
      await q.add(_line('b', t));
      await q.add(_line('c', t));
      expect(q.peek(5).map((l) => l.text), ['b', 'c']);
    });

    test('a failed write hands the line back to the caller', () async {
      final t = DateTime(2026, 12, 1, 10);
      final blocker = File('${dir.path}/blocker');
      await blocker.writeAsString('not a folder');
      final q = NoteNlpLaterQueue(
        directory: () async => Directory(blocker.path),
      );
      expect(await q.add(_line('one', t)), isFalse);
      expect(q.isEmpty, isTrue);
    });
  });

  group('NoteNlpLaterSender', () {
    late DateTime now;
    late bool idle;
    late bool modelReady;
    late bool liveKitUp;
    late List<(String, Map<String, dynamic>?)> sent;
    late List<GlinerelRunRecord> records;
    late int depth;
    late bool modelBusy;
    late bool laterMode;
    late String? owner;
    late bool tagTimesOut;
    late int tagRuns;

    NoteNlpLaterSender sender(NoteNlpLaterQueue q, {int batchSize = 8}) {
      return NoteNlpLaterSender(
        queue: q,
        isIdle: () => idle,
        isModelReady: () => modelReady,
        isModelBusy: () => modelBusy,
        isLaterMode: () => laterMode,
        currentOwner: () => owner,
        tag: (line, waitedMs) async {
          tagRuns += 1;
          final record = GlinerelRunRecord(
            at: now,
            source: GlinerelSource.note,
            mode: CapturedSpeechNlpMode.later,
            chars: line.text.length,
            outcome: tagTimesOut ? 'over 5000 ms' : 'sent with tags',
            tagged: !tagTimesOut,
            queuedMs: waitedMs,
          );
          return (
            block: tagTimesOut
                ? null
                : <String, dynamic>{'labels_version': 'glinerel-v1'},
            record: record,
            retryable: tagTimesOut,
          );
        },
        transmit: (line, nlp) async {
          if (!liveKitUp) {
            return false;
          }
          sent.add((line.text, nlp));
          return true;
        },
        onRecord: records.add,
        onDepth: (d) => depth = d,
        batchSize: batchSize,
        now: () => now,
      );
    }

    setUp(() {
      now = DateTime(2026, 12, 1, 10);
      idle = true;
      modelReady = true;
      liveKitUp = true;
      sent = [];
      records = [];
      depth = -1;
      modelBusy = false;
      laterMode = true;
      owner = 'user-a';
      tagTimesOut = false;
      tagRuns = 0;
    });

    test('idle + ready: tagged and sent in order, removed from disk', () async {
      final q = queue();
      final s = sender(q);
      await s.hold(_line('one', now));
      await s.hold(_line('two', now));
      expect(depth, 2);
      await s.drainOnce();
      s.dispose();
      expect(sent.map((e) => e.$1), ['one', 'two']);
      expect(sent.every((e) => e.$2 != null), isTrue);
      expect(depth, 0);
      final reloaded = queue();
      await reloaded.load();
      expect(reloaded.isEmpty, isTrue);
    });

    test('not idle: waits; after maxHold goes without tags', () async {
      final q = queue();
      final s = sender(q);
      await s.hold(_line('one', now));
      idle = false;
      await s.drainOnce();
      expect(sent, isEmpty);
      now = now.add(const Duration(minutes: 16));
      await s.drainOnce();
      s.dispose();
      expect(sent.single.$2, isNull);
      expect(records.single.tagged, isFalse);
      expect(records.single.outcome, contains('never idle'));
    });

    test('model not ready: waits; after maxHold goes without tags', () async {
      final q = queue();
      final s = sender(q);
      await s.hold(_line('one', now));
      modelReady = false;
      await s.drainOnce();
      expect(sent, isEmpty);
      now = now.add(const Duration(minutes: 15));
      await s.drainOnce();
      s.dispose();
      expect(sent.single.$2, isNull);
      expect(records.single.outcome, contains('model not ready'));
    });

    test('LiveKit down: line stays on disk for the next pass', () async {
      final q = queue();
      final s = sender(q);
      await s.hold(_line('one', now));
      liveKitUp = false;
      await s.drainOnce();
      expect(sent, isEmpty);
      expect(q.length, 1);
      liveKitUp = true;
      await s.drainOnce();
      s.dispose();
      expect(sent.single.$1, 'one');
      expect(q.isEmpty, isTrue);
    });

    test('over the cap: sent at once without tags, even when busy', () async {
      final q = queue(maxLines: 1);
      final s = sender(q, batchSize: 1);
      idle = false;
      await s.hold(_line('a', now));
      await s.hold(_line('b', now));
      await s.drainOnce();
      s.dispose();
      expect(sent.single, ('a', null));
      expect(records.single.outcome, contains('over 1 lines'));
      expect(q.length, 1);
    });

    test(
      'model busy or a retryable timeout: line waits, not sent bare',
      () async {
        final q = queue();
        final s = sender(q);
        await s.hold(_line('one', now));
        modelBusy = true;
        await s.drainOnce();
        expect(sent, isEmpty);
        modelBusy = false;
        tagTimesOut = true;
        await s.drainOnce();
        expect(sent, isEmpty);
        expect(records, isEmpty);
        tagTimesOut = false;
        await s.drainOnce();
        s.dispose();
        expect(sent.single.$2, isNotNull);
      },
    );

    test('LiveKit down: tags are reused, the model is not re-run', () async {
      final q = queue();
      final s = sender(q);
      await s.hold(_line('one', now));
      liveKitUp = false;
      await s.drainOnce();
      await s.drainOnce();
      expect(tagRuns, 1);
      expect(records, isEmpty);
      liveKitUp = true;
      await s.drainOnce();
      s.dispose();
      expect(tagRuns, 1);
      expect(sent.single.$2, isNotNull);
      expect(records.single.tagged, isTrue);
    });

    test(
      'mode switched away from Later: held lines go at once, bare',
      () async {
        final q = queue();
        final s = sender(q);
        await s.hold(_line('one', now));
        laterMode = false;
        idle = false;
        await s.drainOnce();
        s.dispose();
        expect(sent.single, ('one', null));
        expect(tagRuns, 0);
        expect(records.single.outcome, contains('not Later'));
      },
    );

    test("another account's line is dropped, never sent", () async {
      final q = queue();
      final s = sender(q);
      await s.hold(_line('user A note', now));
      owner = 'user-b';
      await s.drainOnce();
      s.dispose();
      expect(sent, isEmpty);
      expect(q.isEmpty, isTrue);
    });

    test('lines left by a killed app get a grace period from start', () async {
      final left = queue();
      await left.add(_line('old', now.subtract(const Duration(hours: 2))));
      modelReady = false;
      final s = sender(queue());
      await s.start();
      await s.drainOnce();
      expect(sent, isEmpty);
      modelReady = true;
      await s.drainOnce();
      s.dispose();
      expect(sent.single.$2, isNotNull);
    });

    test('start sends lines a killed app left behind', () async {
      final left = queue();
      await left.add(_line('left over', now));
      final s = sender(queue());
      await s.start();
      expect(depth, 1);
      await s.drainOnce();
      s.dispose();
      expect(sent.single.$1, 'left over');
    });

    test('logout: nothing sent and the waiting count goes to 0', () async {
      final s = sender(queue());
      await s.hold(_line('one', now));
      expect(depth, 1);
      await NoteNlpLaterQueue.clearAll(directory: () async => dir);
      await s.drainOnce();
      s.dispose();
      expect(sent, isEmpty);
      expect(depth, 0);
    });

    group('lines already sent (batch path)', () {
      late bool wanted;
      late bool mayTag;

      NoteNlpLaterSender idSender(NoteNlpLaterQueue q) => NoteNlpLaterSender(
        queue: q,
        isIdle: () => idle,
        isModelReady: () => modelReady,
        isModelBusy: () => modelBusy,
        isLaterMode: () => laterMode,
        isWanted: () => wanted,
        mayTagNow: () => mayTag,
        currentOwner: () => owner,
        tag: (line, waitedMs) async {
          tagRuns += 1;
          return (
            block: tagTimesOut
                ? null
                : <String, dynamic>{'labels_version': 'glinerel-v1'},
            record: GlinerelRunRecord(
              at: now,
              source: GlinerelSource.note,
              mode: CapturedSpeechNlpMode.later,
              chars: line.text.length,
              outcome: 'tagged',
              tagged: !tagTimesOut,
            ),
            retryable: tagTimesOut,
          );
        },
        transmit: (line, nlp) async {
          if (!liveKitUp) {
            return false;
          }
          sent.add(('${line.messageId}:${line.text}', nlp));
          return true;
        },
        onRecord: records.add,
        onDepth: (d) => depth = d,
        now: () => now,
      );

      LaterNoteLine idLine(String id, String text) => LaterNoteLine(
        text: text,
        captureTimestamp: now,
        queuedAt: now,
        device: 'halo',
        speaker: 'user',
        owner: 'user-a',
        messageId: id,
      );

      setUp(() {
        wanted = true;
        mayTag = true;
      });

      test('tags go with the line ID; the ID survives a restart', () async {
        final q = queue();
        final s = idSender(q);
        mayTag = false;
        await s.hold(idLine('p:1', 'Sara works at Google'));
        await Future<void>.delayed(Duration.zero);
        final reloaded = queue();
        await reloaded.load();
        expect(reloaded.peek(1).single.messageId, 'p:1');
        mayTag = true;
        await s.drainOnce();
        s.dispose();
        expect(sent.single.$1, 'p:1:Sara works at Google');
        expect(sent.single.$2, isNotNull);
        expect(depth, 0);
      });

      test('cannot tag now: waits, never sent bare at 15 min', () async {
        final q = queue();
        final s = idSender(q);
        mayTag = false;
        await s.hold(idLine('p:1', 'one'));
        await Future<void>.delayed(Duration.zero);
        now = now.add(const Duration(hours: 2));
        await s.drainOnce();
        expect(sent, isEmpty);
        expect(tagRuns, 0);
        now = now.add(const Duration(hours: 23));
        await s.drainOnce();
        s.dispose();
        // Past giveUpAfter: nlp:null so the server stops waiting.
        expect(sent.single.$1, 'p:1:one');
        expect(sent.single.$2, isNull);
      });

      test('tags off (mode or language): nlp:null at once', () async {
        final q = queue();
        final s = idSender(q);
        mayTag = false;
        await s.hold(idLine('p:1', 'one'));
        // Let the pass hold() started finish first.
        await Future<void>.delayed(Duration.zero);
        wanted = false;
        await s.drainOnce();
        s.dispose();
        expect(sent.single.$2, isNull);
        expect(tagRuns, 0);
      });

      test('a slow run is retried, not sent as null', () async {
        final q = queue();
        final s = idSender(q);
        mayTag = false;
        await s.hold(idLine('p:1', 'one'));
        await Future<void>.delayed(Duration.zero);
        mayTag = true;
        tagTimesOut = true;
        await s.drainOnce();
        expect(sent, isEmpty);
        tagTimesOut = false;
        await s.drainOnce();
        s.dispose();
        expect(sent.single.$2, isNotNull);
      });
    });

    test('a Later tag is not reused once the mode leaves Later', () async {
      final s = sender(queue());
      await s.hold(_line('one', now));
      liveKitUp = false;
      await s.drainOnce();
      expect(tagRuns, 1);
      laterMode = false;
      liveKitUp = true;
      await s.drainOnce();
      s.dispose();
      expect(sent.single, ('one', null));
    });
  });

  group('CapturedSpeechNlp.skipReason', () {
    test('order: language, model, voice, busy', () {
      expect(
        CapturedSpeechNlp.skipReason(
          english: false,
          modelReady: false,
          running: true,
          voiceBusy: true,
        ),
        contains('not English'),
      );
      expect(
        CapturedSpeechNlp.skipReason(
          english: true,
          modelReady: false,
          running: true,
          voiceBusy: true,
        ),
        contains('not ready'),
      );
      expect(
        CapturedSpeechNlp.skipReason(
          english: true,
          modelReady: true,
          running: true,
          voiceBusy: true,
        ),
        contains('Halo audio'),
      );
      expect(
        CapturedSpeechNlp.skipReason(
          english: true,
          modelReady: true,
          running: true,
        ),
        contains('busy'),
      );
      expect(
        CapturedSpeechNlp.skipReason(
          english: true,
          modelReady: true,
          running: false,
        ),
        isNull,
      );
    });
  });

  group('GlinerelLatencyTracker', () {
    test('counts note lines only, keeps newest first, capped', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(glinerelLatencyTrackerProvider.notifier);
      GlinerelRunRecord r(GlinerelSource source, {bool tagged = false}) =>
          GlinerelRunRecord(
            at: DateTime(2026),
            source: source,
            mode: CapturedSpeechNlpMode.immediate,
            chars: 3,
            outcome: 'x',
            tagged: tagged,
          );
      tracker.record(r(GlinerelSource.note, tagged: true));
      tracker.record(r(GlinerelSource.note));
      tracker.record(r(GlinerelSource.conversingUser, tagged: true));
      final state = container.read(glinerelLatencyTrackerProvider);
      expect(state.tagged, 1);
      expect(state.untagged, 1);
      expect(state.records.first.source, GlinerelSource.conversingUser);
      for (var i = 0; i < 40; i++) {
        tracker.record(r(GlinerelSource.note));
      }
      expect(
        container.read(glinerelLatencyTrackerProvider).records.length,
        GlinerelLatencyTracker.maxRecords,
      );
      expect(GlinerelLatencyTracker.maxRecords, 30);
    });

    test('keeps load numbers and the first measured run after a load', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(glinerelLatencyTrackerProvider.notifier);
      GlinerelRunRecord r({int? totalMs, int chars = 10}) => GlinerelRunRecord(
        at: DateTime(2026),
        source: GlinerelSource.note,
        mode: CapturedSpeechNlpMode.later,
        chars: chars,
        outcome: 'x',
        totalMs: totalMs,
      );
      tracker.record(r(totalMs: 50));
      expect(container.read(glinerelLatencyTrackerProvider).startup, isNull);

      tracker.recordLoad(
        device: 'iPhone 13 · iOS 27.3',
        startModelMs: 11800,
        warmupMs: 15000,
      );
      tracker.record(r());
      tracker.record(r(totalMs: 240, chars: 61));
      tracker.record(r(totalMs: 90));
      tracker.clear();
      final startup = container.read(glinerelLatencyTrackerProvider).startup!;
      expect(startup.device, 'iPhone 13 · iOS 27.3');
      expect(startup.startModelMs, 11800);
      expect(startup.warmupMs, 15000);
      expect(startup.firstRunMs, 240);
      expect(startup.firstRunChars, 61);

      tracker.recordLoad(device: 'd', startModelMs: 900);
      final reloaded = container.read(glinerelLatencyTrackerProvider).startup!;
      expect(reloaded.firstRunMs, isNull);
      expect(reloaded.warmupMs, isNull);
    });
  });
}
